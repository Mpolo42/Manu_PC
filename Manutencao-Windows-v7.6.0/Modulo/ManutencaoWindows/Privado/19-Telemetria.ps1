# Manutenção Windows Unificada — módulo ManutencaoWindows (7.6.0)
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
      PURA (7.6): mascara o TEXTO (JSON) antes do envio — SIDs de domínio/máquina
      (a parte do domínio vira pseudônimo; o RID fica: 500 = administrador
      continua reconhecível), IPv4, e cada identidade conhecida (computador,
      usuário, perfis, domínio; 3+ caracteres, palavra inteira), inclusive
      dentro de caminhos. Melhor esforço: nomes curtos (1–2 caracteres) só são
      mascarados dentro de C:\Users\.
    #>
    param([string]$Texto, [string[]]$Identidades = @())
    $t = "$Texto"
    $t = [regex]::Replace($t, 'S-1-5-21-(\d+-\d+-\d+)-(\d+)', { param($m) 'S-1-5-21-{0}-{1}' -f (Get-PseudonimoTelemetria $m.Groups[1].Value), $m.Groups[2].Value })
    $oct = '(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)'
    $t = [regex]::Replace($t, "(?<![\d.])$oct\.$oct\.$oct\.$oct(?![\d.])", 'x.x.x.x')
    foreach ($id in @($Identidades | Where-Object { $_ -and "$_".Trim().Length -ge 3 } | ForEach-Object { "$_".Trim() } | Sort-Object Length -Descending | Select-Object -Unique)) {
        $t = [regex]::Replace($t, ('(?<![A-Za-z0-9_\-]){0}(?![A-Za-z0-9_\-])' -f [regex]::Escape($id)), (Get-PseudonimoTelemetria $id), [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    }
    $t = [regex]::Replace($t, '(?i)(Users\\\\)([^\\"]+)', { param($m) $m.Groups[1].Value + (Get-PseudonimoTelemetria $m.Groups[2].Value) })
    return $t
}

function Get-IdentidadesTelemetria {
    <# 7.6 — identidades conhecidas desta execução (só leitura do estado): computador, usuário, domínio/grupo de trabalho e perfis avaliados. #>
    $l = New-Object System.Collections.ArrayList
    if ($Script:Ambiente) { foreach ($k in 'Computador', 'Usuario', 'DominioDNS', 'Workgroup') { if ($Script:Ambiente.PSObject.Properties[$k] -and $Script:Ambiente.$k) { [void]$l.Add("$($Script:Ambiente.$k)") } } }
    try { foreach ($i in @($Script:Estado.PoliticasPerfis.Itens)) { if ($i.Nome) { [void]$l.Add("$($i.Nome)") } } } catch { }
    return @($l)
}

function Get-PacoteTelemetria {
    <# 7.6 — corpo JSON do envio (só leitura: estado + relatório JSON publicado). Mascarado se TelemetriaMascararIdentidade. #>
    $rel = $null
    if ($Script:Estado.JsonFile -and (Test-Path -LiteralPath $Script:Estado.JsonFile)) { try { $rel = Get-Content -LiteralPath $Script:Estado.JsonFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    $obj = [ordered]@{
        Origem = 'ManutencaoWindows'; Esquema = 1; Versao = $Script:Versao; RunId = $Script:Estado.RunId; DataUtc = [DateTime]::UtcNow.ToString('o')
        Computador = $(if ($Script:Ambiente) { $Script:Ambiente.Computador } else { $null }); Modo = $Script:Estado.ModoEfetivo
        StatusFinal = $Script:Estado.StatusFinal; CodigoSaida = $Script:Estado.ExitCodeFinal
        Modulos = $Script:Modulos; PreVoo = $Script:Estado.PreVoo; Relatorio = $rel
    }
    $json = [pscustomobject]$obj | ConvertTo-Json -Depth 12 -Compress
    if ($Script:Config.TelemetriaMascararIdentidade -ne $false) { $json = ConvertTo-TextoMascarado -Texto $json -Identidades (Get-IdentidadesTelemetria) }
    return $json
}

function Invoke-EnvioTelemetria {
    <# EFEITO (REDE; 7.6): o único ponto que envia dados para fora (Invoke-RestMethod, POST JSON). #>
    param([string]$Url, [string]$Corpo, [hashtable]$Cabecalhos = @{}, [int]$TimeoutSeg = 5)
    if ($PSVersionTable.PSEdition -ne 'Core') { try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { } }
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
        $msg = $_.Exception.Message
        Write-Log ('Telemetria NÃO enviada (a manutenção não é afetada): {0}' -f $msg) 'AVISO'
        return (& $fim $false $msg)
    }
}
