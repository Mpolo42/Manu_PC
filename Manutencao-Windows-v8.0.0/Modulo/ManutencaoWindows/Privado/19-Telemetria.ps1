# Manutenção Windows Unificada — módulo ManutencaoWindows
# 19-Telemetria
# Novo na 7.6; carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 19 — TELEMETRIA ESTRUTURADA (7.6, opt-in)
#  Envia o resultado da execução (resumo, relatório JSON publicado e pré-voo)
#  no JSON PRÓPRIO da ferramenta, por HTTPS. O Elasticsearch (/<índice>/_doc)
#  o aceita direto; Loki e Zabbix exigem formatos próprios: usar um coletor
#  intermediário que converta (Vector, Fluent Bit, Grafana Alloy, Logstash, n8n).
#  DESLIGADA por padrão (TelemetriaHabilitada=false). O token NUNCA fica no
#  config.json: a configuração guarda só o NOME da variável de ambiente que o
#  contém. Identidades (computador, usuário, perfis, domínio, SIDs, IPv4) saem
#  MASCARADAS por padrão (pseudônimos estáveis). HTTP só para o próprio
#  computador (localhost). Simulação: nada é enviado. Falha no envio vira aviso
#  no log e NUNCA altera o resultado nem o código de saída.
# =============================================================================

function Test-UrlTelemetria {
    <# PURA (7.6): URL do coletor aceitável? https absoluta; http só para localhost/127.0.0.1/::1; sem credenciais na URL. #>
    param([string]$Url)
    $u = $null
    if (-not $Url -or -not [Uri]::TryCreate($Url, [UriKind]::Absolute, [ref]$u)) { return [pscustomobject]@{ Valida = $false; Motivo = 'URL ausente ou não absoluta' } }
    if ($u.UserInfo) { return [pscustomobject]@{ Valida = $false; Motivo = 'credenciais na URL não são aceitas (use a variável de ambiente do token)' } }
    if ($u.Scheme -eq 'https') { return [pscustomobject]@{ Valida = $true; Motivo = 'https' } }
    if ($u.Scheme -eq 'http' -and ($u.IsLoopback -or $u.Host -ieq 'localhost')) { return [pscustomobject]@{ Valida = $true; Motivo = 'http local (loopback)' } }
    return [pscustomobject]@{ Valida = $false; Motivo = ('esquema {0} para {1}: só https (http apenas para o próprio computador)' -f $u.Scheme, $u.Host) }
}

function Get-PseudonimoTelemetria {
    <# PURA (7.6): pseudônimo estável e curto (h + 8 hex do SHA-256 do texto em minúsculas): correlaciona sem revelar. #>
    param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return 'h' + ((($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$Texto".ToLowerInvariant())) | Select-Object -First 4) | ForEach-Object { $_.ToString('x2') }) -join '') } finally { $sha.Dispose() }
}

function ConvertTo-TextoMascarado {
    <#
      PURA (7.6): mascara o TEXTO antes do envio — SIDs de domínio/máquina
      (a parte do domínio vira pseudônimo; o RID fica: 500 = administrador
      continua reconhecível), IPv4, e cada identidade conhecida (computador,
      usuário, perfis, domínio; 3+ caracteres, palavra inteira), inclusive
      dentro de caminhos. Melhor esforço: nomes curtos (1–2 caracteres) só são
      mascarados dentro de C:\Users\.
      7.8 (QA-02) — também o SID BASE do domínio (sem RID), componentes de DN
      (CN=/OU=/DC=), servidor de caminho UNC; fronteira de palavra Unicode
      (letra/dígito de qualquer alfabeto) e identidades de QUALQUER tamanho
      (as curtas vêm de campos de identidade, não de adivinhação). Aplicada a
      VALORES de texto (Get-PacoteTelemetria mascara o objeto, nunca o JSON
      serializado: chaves e códigos não são tocados).
    #>
    param([string]$Texto, [string[]]$Identidades = @())
    $t = "$Texto"
    if (-not $t) { return $t }
    $t = [regex]::Replace($t, 'S-1-5-21-(\d+-\d+-\d+)(-\d+)?(?![\d-])', { param($m) 'S-1-5-21-{0}{1}' -f (Get-PseudonimoTelemetria $m.Groups[1].Value), $m.Groups[2].Value })
    $oct = '(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)'
    $t = [regex]::Replace($t, "(?<![\d.])$oct\.$oct\.$oct\.$oct(?![\d.])", 'x.x.x.x')
    $t = [regex]::Replace($t, '(?i)\b(CN|OU|DC)=((?:\\,|[^,=+;"<>])+)', { param($m) '{0}={1}' -f $m.Groups[1].Value, (Get-PseudonimoTelemetria $m.Groups[2].Value.Trim()) })
    # servidor de caminho UNC (\\servidor\...): nunca depois de "X:" (barra escapada de C:\\Users num texto JSON)
    $t = [regex]::Replace($t, '(?<![\\\w:])\\\\([^\\/\s"]+)', { param($m) '\\' + (Get-PseudonimoTelemetria $m.Groups[1].Value) })
    foreach ($id in @($Identidades | Where-Object { $_ -and "$_".Trim() } | ForEach-Object { "$_".Trim() } | Sort-Object Length -Descending | Select-Object -Unique)) {
        if ($id -match '^h[0-9a-f]{8}$') { continue }   # já é pseudônimo
        $t = [regex]::Replace($t, ('(?<![\p{{L}}\p{{N}}_\-]){0}(?![\p{{L}}\p{{N}}_\-])' -f [regex]::Escape($id)), (Get-PseudonimoTelemetria $id), [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    }
    # Users\<nome>: 1 barra (valor de texto) ou 2 (texto JSON serializado)
    $t = [regex]::Replace($t, '(?i)(Users\\{1,2})([^\\"\s]+)', { param($m) $m.Groups[1].Value + $(if ($m.Groups[2].Value -match '^h[0-9a-f]{8}$') { $m.Groups[2].Value } else { Get-PseudonimoTelemetria $m.Groups[2].Value }) })
    return $t
}

# 7.8 (QA-02) — campos cujo VALOR é uma identidade (pseudônimo do valor inteiro) e campos de CÓDIGO (nunca mascarados)
$Script:CamposIdentidadeTelemetria = @('Computador', 'Usuario', 'Conta', 'Dominio', 'DominioDns', 'DominioDNS', 'DominioNetBIOS', 'Workgroup', 'Objeto', 'ObjetoDn', 'Dn', 'Sam',
                                       'Servidor', 'Pdc', 'DcMaiorLastLogon', 'DcsEsperados', 'DcsRespondentes', 'DcsSemResposta', 'Rodcs', 'RaizFlorestaDns', 'UsuarioPasta', 'Estacao', 'Assinante',
                                       'ContaSessao', 'ContaExecucao',
                                       # 7.3.7 — diagnósticos da opção 7: série, MAC, rede Wi-Fi, Entra ID/Intune e servidor WSUS
                                       'NumeroSerie', 'Mac', 'Ssid', 'TenantNomeEntra', 'TenantIdEntra', 'DeviceIdEntra', 'UpnMatriculaIntune', 'WUServer',
                                       # 8.0.0 — dados do atendimento (opção 19) e nome do dispositivo com erro (opção 17)
                                       'Tecnico', 'Chamado', 'Observacao', 'Dispositivo')
$Script:CamposSidTelemetria = @('SID', 'Sid', 'DominioSid', 'RaizFlorestaSid', 'UsuarioSID', 'SidObjeto', 'SidHistorico')
$Script:CamposCodigoTelemetria = @('Status', 'StatusFinal', 'Estado', 'EstadoAD', 'Regra', 'Acao', 'Codigo', 'CodigoSaida', 'ExitCode', 'Modo', 'ModoEfetivo', 'Interface', 'Escopo', 'Politica',
                                   'StatusConsultaAD', 'Backup', 'Tipo', 'Resultado', 'Nivel', 'Versao', 'Esquema', 'RunId', 'Origem', 'Natureza', 'Formato', 'Categoria')

function ConvertTo-PseudonimoSid {
    <# PURA (7.8): SID com a parte do domínio em pseudônimo e o RID preservado (S-1-5-18 etc. ficam como estão). #>
    param([string]$Sid)
    return (ConvertTo-TextoMascarado -Texto $Sid)
}

function Get-IdentidadesObjeto {
    <#
      PURA (7.8, QA-02): COLHE as identidades presentes nos campos de identidade de
      um objeto (relatório, estado): valores inteiros e as partes que também
      aparecem soltas em mensagens — DOMÍNIO e conta de "DOMÍNIO\conta", nome
      comum (CN) e rótulos DC de um DN, primeiro rótulo de um nome de servidor,
      domínio de um "conta@domínio". Só leitura; profundidade limitada.
    #>
    param($Objeto, [int]$Profundidade = 0)
    $l = New-Object System.Collections.ArrayList
    if ($null -eq $Objeto -or $Profundidade -gt 24) { return @() }
    $add = { param([string]$v)
        $v = "$v".Trim(); if (-not $v -or $v -match '^h[0-9a-f]{8}$') { return }
        [void]$l.Add($v)
        if ($v -match '^([^\\/]+)\\([^\\/]+)$') { [void]$l.Add($Matches[1]); [void]$l.Add($Matches[2]) }
        if ($v -match '^([^@\s]+)@([^@\s]+)$') { [void]$l.Add($Matches[1]); [void]$l.Add($Matches[2]) }
        foreach ($mm in [regex]::Matches($v, '(?i)\b(CN|OU|DC)=((?:\\,|[^,=+;"<>])+)')) { [void]$l.Add($mm.Groups[2].Value.Trim()) }
        if ($v -match '^[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)+$') { $rot = $v.Split('.'); [void]$l.Add($rot[0]); if ($rot.Count -gt 2) { [void]$l.Add((($rot | Select-Object -Skip 1) -join '.')) } }
    }
    if ($Objeto -is [string] -or $Objeto -is [ValueType]) { return @() }
    if ($Objeto -is [System.Collections.IDictionary]) { $props = @($Objeto.Keys | ForEach-Object { [pscustomobject]@{ Name = "$_"; Value = $Objeto[$_] } }) }
    elseif ($Objeto -is [System.Collections.IEnumerable]) { foreach ($x in $Objeto) { foreach ($y in @(Get-IdentidadesObjeto -Objeto $x -Profundidade ($Profundidade + 1))) { [void]$l.Add($y) } }; return @($l) }
    else { $props = @($Objeto.PSObject.Properties | Where-Object { $_.MemberType -in @('NoteProperty', 'Property') }) }
    $temSid = [bool](@($props | Where-Object { $_.Name -in @('SID', 'Sid') }).Count)
    foreach ($p in $props) {
        $v = $p.Value
        $eId = ($Script:CamposIdentidadeTelemetria -contains $p.Name) -or ($temSid -and $p.Name -eq 'Nome')
        if ($eId) { foreach ($x in @($v)) { if ($x -is [string]) { & $add $x } } }
        elseif ($temSid -and $p.Name -eq 'Caminho' -and $v -is [string]) { $leaf = Split-Path -Leaf $v; if ($leaf) { & $add $leaf } }
        if ($null -ne $v -and $v -isnot [string] -and $v -isnot [ValueType]) { foreach ($y in @(Get-IdentidadesObjeto -Objeto $v -Profundidade ($Profundidade + 1))) { [void]$l.Add($y) } }
    }
    return @($l | Where-Object { $_ } | Select-Object -Unique)
}

function ConvertTo-ObjetoMascarado {
    <#
      PURA (7.8, QA-02): cópia do objeto com identidades mascaradas CAMPO A CAMPO
      — a estrutura, as CHAVES, os tipos (número, booleano, nulo) e os campos de
      CÓDIGO ficam como estão; campo de identidade vira pseudônimo do valor
      inteiro (SID mantém o RID); texto livre e caminhos passam por
      ConvertTo-TextoMascarado com todas as identidades colhidas.
    #>
    param($Objeto, [string[]]$Identidades = @(), [string]$Campo = '', [bool]$PaiTemSid = $false, [int]$Profundidade = 0)
    if ($null -eq $Objeto) { return $null }
    if ($Profundidade -gt 24) { return $null }
    if ($Objeto -is [string]) {
        if ($Script:CamposCodigoTelemetria -contains $Campo) { return $Objeto }
        if ($Script:CamposSidTelemetria -contains $Campo) { return (ConvertTo-PseudonimoSid -Sid $Objeto) }
        if (($Script:CamposIdentidadeTelemetria -contains $Campo) -or ($PaiTemSid -and $Campo -eq 'Nome')) { if ("$Objeto".Trim()) { return (Get-PseudonimoTelemetria $Objeto) }; return $Objeto }
        return (ConvertTo-TextoMascarado -Texto $Objeto -Identidades $Identidades)
    }
    if ($Objeto -is [ValueType]) { return $Objeto }
    if ($Objeto -is [System.Collections.IDictionary]) {
        $temSid = [bool](@($Objeto.Keys | Where-Object { "$_" -in @('SID', 'Sid') }).Count)
        $n = [ordered]@{}; foreach ($k in @($Objeto.Keys)) { $n["$k"] = ConvertTo-ObjetoMascarado -Objeto $Objeto[$k] -Identidades $Identidades -Campo "$k" -PaiTemSid $temSid -Profundidade ($Profundidade + 1) }
        return [pscustomobject]$n
    }
    if ($Objeto -is [System.Collections.IEnumerable]) { return ,@(foreach ($x in $Objeto) { ConvertTo-ObjetoMascarado -Objeto $x -Identidades $Identidades -Campo $Campo -PaiTemSid $PaiTemSid -Profundidade ($Profundidade + 1) }) }
    $props = @($Objeto.PSObject.Properties | Where-Object { $_.MemberType -in @('NoteProperty', 'Property') })
    $temSid = [bool](@($props | Where-Object { $_.Name -in @('SID', 'Sid') }).Count)
    $n = [ordered]@{}
    foreach ($p in $props) { $n[$p.Name] = ConvertTo-ObjetoMascarado -Objeto $p.Value -Identidades $Identidades -Campo $p.Name -PaiTemSid $temSid -Profundidade ($Profundidade + 1) }
    return [pscustomobject]$n
}

function Get-IdentidadesTelemetria {
    <# 7.6 — identidades conhecidas desta execução (só leitura do estado): computador, usuário, domínio/grupo de trabalho e perfis avaliados. 7.8 — mais as colhidas dos planos (inclusive o histórico). #>
    $l = New-Object System.Collections.ArrayList
    if ($Script:Ambiente) { foreach ($k in 'Computador', 'Usuario', 'DominioDNS', 'Workgroup', 'DominioNetBIOS') { if ($Script:Ambiente.PSObject.Properties[$k] -and $Script:Ambiente.$k) { [void]$l.Add("$($Script:Ambiente.$k)") } } }
    try { foreach ($i in @($Script:Estado.PoliticasPerfis.Itens)) { if ($i.Nome) { [void]$l.Add("$($i.Nome)") } } } catch { <# estado sem as políticas: nada a mascarar desta fonte #> }
    try { foreach ($x in @(Get-IdentidadesObjeto -Objeto @($Script:Estado.PoliticasPerfis, $Script:Estado.PoliticaInativosAD))) { [void]$l.Add($x) } } catch { <# estado sem as políticas: nada a mascarar desta fonte #> }
    try { if ($Script:Estado.Contains('HistoricoPlanos')) { foreach ($x in @(Get-IdentidadesObjeto -Objeto @($Script:Estado.HistoricoPlanos))) { [void]$l.Add($x) } } } catch { <# sem histórico de planos: nada a mascarar desta fonte #> }
    return @($l | Where-Object { $_ } | Select-Object -Unique)
}

function Get-PacoteTelemetria {
    <#
      7.6 — corpo JSON do envio (só leitura: estado + relatório JSON publicado). Mascarado se TelemetriaMascararIdentidade.
      7.8 (QA-02) — o formato é o mesmo (Esquema 1, relatório completo), mas a máscara é feita no OBJETO, campo a
      campo (ConvertTo-ObjetoMascarado), com as identidades colhidas do próprio relatório: o JSON serializado é sempre
      válido e chaves/códigos nunca são trocados por pseudônimos.
    #>
    $rel = $null
    if ($Script:Estado.JsonFile -and (Test-Path -LiteralPath $Script:Estado.JsonFile)) {
        $pj = @{ ErrorAction = 'Stop' }; if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $pj.DateKind = 'String' }   # PS 7: datas continuam texto
        try { $rel = Get-Content -LiteralPath $Script:Estado.JsonFile -Raw -Encoding UTF8 | ConvertFrom-Json @pj } catch { <# relatório JSON ilegível: o pacote vai sem a seção Relatorio ($null) #> }
    }
    $obj = [ordered]@{
        Origem = 'ManutencaoWindows'; Esquema = 1; Versao = $Script:Versao; RunId = $Script:Estado.RunId; DataUtc = [DateTime]::UtcNow.ToString('o')
        Computador = $(if ($Script:Ambiente) { $Script:Ambiente.Computador } else { $null }); Modo = $Script:Estado.ModoEfetivo
        StatusFinal = $Script:Estado.StatusFinal; CodigoSaida = $Script:Estado.ExitCodeFinal
        Modulos = $Script:Modulos; PreVoo = $Script:Estado.PreVoo; Relatorio = $rel
    }
    $o = [pscustomobject]$obj
    if ($Script:Config.TelemetriaMascararIdentidade -ne $false) {
        $ids = @(@(Get-IdentidadesTelemetria) + @(Get-IdentidadesObjeto -Objeto $o) | Where-Object { $_ } | Select-Object -Unique)
        $o = ConvertTo-ObjetoMascarado -Objeto $o -Identidades $ids
    }
    return ($o | ConvertTo-Json -Depth 14 -Compress)
}

function Remove-SegredoTexto {
    <# PURA (7.8, QA-02): retira segredos conhecidos (e qualquer "Bearer <valor>") de um texto antes de ele ir para log, relatório ou motivo. #>
    param([string]$Texto, [string[]]$Segredos = @())
    $t = "$Texto"
    foreach ($s in @($Segredos | Where-Object { $_ -and "$_".Length -ge 4 })) { $t = $t.Replace("$s", '***') }
    return ([regex]::Replace($t, '(?i)\bBearer\s+[^\s,;)"]+', 'Bearer ***'))
}

function Invoke-EnvioTelemetria {
    <# EFEITO (REDE; 7.6): o único ponto que envia dados para fora (Invoke-RestMethod, POST JSON). #>
    param([string]$Url, [string]$Corpo, [hashtable]$Cabecalhos = @{}, [int]$TimeoutSeg = 5)
    if ($PSVersionTable.PSEdition -ne 'Core') { try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { <# protocolo não ajustável (política da máquina): o envio tenta com o padrão #> } }
    $null = Invoke-RestMethod -Uri $Url -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($Corpo)) -ContentType 'application/json; charset=utf-8' -Headers $Cabecalhos -TimeoutSec $TimeoutSeg -ErrorAction Stop
}

function Send-TelemetriaManutencao {
    <#
      EFEITO (rede, opt-in; 7.6): envia o pacote de telemetria. Nunca lança
      exceção nem muda resultado/código de saída: devolve [Enviado, Motivo,
      Bytes, DuracaoMs] e registra no log (sem o token).
    #>
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $fim = { param($Ok, $Motivo, $Bytes = 0) [pscustomobject]@{ Enviado = [bool]$Ok; Motivo = $Motivo; Bytes = $Bytes; DuracaoMs = [int]$sw.ElapsedMilliseconds } }
    $tok = $null
    try {
        if (-not $Script:Config -or -not $Script:Config.TelemetriaHabilitada) { return (& $fim $false 'telemetria desligada (TelemetriaHabilitada=false)') }
        $url = "$($Script:Config.TelemetriaUrl)"
        $v = Test-UrlTelemetria -Url $url
        if (-not $v.Valida) { Write-Log ('Telemetria NÃO enviada: {0}.' -f $v.Motivo) 'AVISO'; return (& $fim $false $v.Motivo) }
        $corpo = Get-PacoteTelemetria
        $bytes = [Text.Encoding]::UTF8.GetByteCount($corpo)
        $destino = ([Uri]$url).GetLeftPart([UriPartial]::Authority)
        if ($Script:Estado.Simulacao) { Write-Log ('[SIMULAÇÃO] Telemetria: {0} bytes seriam enviados a {1}.' -f $bytes, $destino) 'SIM'; return (& $fim $false 'simulação: nada enviado' $bytes) }
        $cab = @{}
        $nomeVar = "$($Script:Config.TelemetriaVariavelToken)"
        if ($nomeVar) { $tok = [Environment]::GetEnvironmentVariable($nomeVar); if ($tok) { $cab['Authorization'] = 'Bearer ' + $tok } }
        Invoke-EnvioTelemetria -Url $url -Corpo $corpo -Cabecalhos $cab -TimeoutSeg ([int]$Script:Config.TelemetriaTimeoutSegundos)
        Write-Log ('Telemetria enviada a {0}: {1} bytes{2}, {3} ms.' -f $destino, $bytes, $(if ($cab.ContainsKey('Authorization')) { ', com token' } else { '' }), $sw.ElapsedMilliseconds) 'OK'
        return (& $fim $true 'enviada' $bytes)
    } catch {
        # 7.8 (QA-02) — o coletor pode ecoar o cabeçalho no erro: o token nunca vai para o log nem para o motivo
        $msg = Remove-SegredoTexto -Texto $_.Exception.Message -Segredos @($tok)
        Write-Log ('Telemetria NÃO enviada (a manutenção não é afetada): {0}' -f $msg) 'AVISO'
        return (& $fim $false $msg)
    }
}
