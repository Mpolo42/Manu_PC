#Requires -Version 5.1
<#
.SYNOPSIS
    Validação SEMÂNTICA dos relatórios JSON de Tests\Resultados (rc4; rc6).

.DESCRIPTION
    Independe do manifesto (Tools\Test-Pacote.ps1 -VerificarManifesto confere
    só integridade). Carregado com dot-source, apenas define as funções (usadas
    por Test-Pacote.ps1 -VerificarResultados, New-Pacote.ps1,
    Update-ContratoSuites.ps1 e pelos testes); executado diretamente, valida
    uma pasta e sai com código 1 se houver problema, explicando cada um.

    Categorias de arquivo (qualquer outro JSON na pasta é REJEITADO):
      gate        <Suíte>-(ps51|ps7).json de uma suíte do gate: esquema estrito,
                  identidade (suíte, edição, script) e SHA-256 do objeto
                  testado ATUAL, Total > 0, ZERO falhas e (rc6) execução
                  COMPLETA reconciliada com o contrato versionado;
      evidência   (reproducao|controle-negativo)-...-(ps51|ps7).json de suíte:
                  mesmo esquema e reconciliação, SHA-256 de 64 hex; falhas
                  permitidas (testam outra versão de propósito);
      pacote      reproducao-...-Test-Pacote.json: Pacote, Versao, lista de
                  verificações e Falhas igual à contagem de FAIL;
      sonda       (reproducao|sonda)-...-Invoke-SondaCenariosQA-(ps51|ps7).json.

    Esquema de relatório de suíte (Tests\Harness.ps1, Write-ResumoSuite):
      Suite, Script, ScriptSha256, SO, Importacao, PowerShell, Edicao (textos
      não vazios); DataUtc (rc6: instante ISO 8601 em UTC, "AAAA-MM-DDThh:mm:ss
      [.fffffff]Z" — no PowerShell 7 o ConvertFrom-Json já o entrega como
      DateTime, que precisa ter Kind=Utc); Passou, Falhou, Total (INTEIROS >= 0:
      nulo, ausente, texto, booleano ou fracionário são rejeitados — nunca viram
      zero); Casos (rc6: LISTA JSON — objeto único é rejeitado; um caso só vem
      como [ {...} ]) de {Suite, Id, Tipo, Nome, Resultado, Detalhe}; Execucao
      {Completa, GruposDisponiveis, GruposSolicitados} (exigida no gate).
      Reconciliação: Total = nº de casos = Passou + Falhou; Passou = nº de PASS;
      Falhou = nº de FAIL; caso (Id, ou o nome quando não há Id) não se repete;
      Suite de cada caso = Suite. Resultado aceito: PASS ou FAIL. Política de
      SKIP: o harness não pula casos; SKIP (ou qualquer outro valor) é
      REJEITADO, nunca contado como PASS.

    rc6 — CONTRATO VERSIONADO (Tests\contrato-suites.json): para cada suíte do
    gate, os casos obrigatórios (chave = Id, ou "nome:<Nome>" sem Id), os
    grupos que precisam ter sido executados, parâmetros fixos (Extras) e o
    SHA-256 do arquivo da suíte. O gate NÃO confia no "Completa=true" do
    próprio JSON: reconcilia os casos com o contrato — ausente, extra ou
    duplicado reprova. Contadores coerentes de uma execução reduzida (ex.: 1
    PASS de 27) deixam de passar. O contrato só muda por
    Tools\Update-ContratoSuites.ps1 (revisão explícita, remoção exige
    justificativa); Test-Pacote confere o SHA-256 das suítes e os IDs literais
    do código contra ele.

.EXAMPLE
    .\Test-RelatorioSuite.ps1 -Diretorio ..\Tests\Resultados
#>
param(
    [string]$Diretorio,
    [string]$ScriptPrincipal,
    [string]$Launcher,
    [string]$Contrato
)

$Script:SuitesGateRelatorio = [ordered]@{
    'Invoke-TestesRevisao760' = 'Revisao760'
    'Invoke-TestesRevisao750' = 'Revisao750'
    'Invoke-TestesRevisaoRc8' = 'RevisaoRc8'
    'Invoke-TestesRevisaoRc7' = 'RevisaoRc7'
    'Invoke-TestesRevisaoRc6' = 'RevisaoRc6'
    'Invoke-TestesRevisaoRc5' = 'RevisaoRc5'
    'Invoke-TestesQA' = 'QA'; 'Invoke-TestesAnaliseRc3' = 'AnaliseRc3'; 'Invoke-TestesPainel' = 'Painel'; 'Invoke-TestesTelaAleatoria' = 'TelaAleatoria'
    'Invoke-TestesRegressao' = 'Regressao'; 'Invoke-TestesLogica' = 'Logica'; 'Invoke-Tests' = 'Windows'; 'Test-Launcher' = 'Launcher'
}
$Script:TiposCasoRelatorio = @('Unitario', 'Reproducao', 'Positivo', 'Regressao', 'Contrato')

function Get-SuitesGate {
    <# Lista única das suítes do gate (arquivo -> nome registrado no relatório). #>
    return $Script:SuitesGateRelatorio
}

function Get-ChaveCasoRelatorio {
    <# rc6 — chave estável de um caso: o Id; sem Id, "nome:<Nome>". #>
    param($Caso)
    if ("$($Caso.Id)") { return "$($Caso.Id)" }
    return ('nome:{0}' -f $Caso.Nome)
}

function Read-ContratoSuites {
    <# rc6 — lê o contrato versionado (lança se ausente ou ilegível). #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    if (-not (Test-Path -LiteralPath $Caminho)) { throw "contrato de casos ausente: $Caminho" }
    $o = [IO.File]::ReadAllText($Caminho) | ConvertFrom-Json -ErrorAction Stop
    if (-not $o.PSObject.Properties['Suites'] -or $o.Suites -isnot [array]) { throw 'contrato de casos sem a lista Suites' }
    return $o
}

function Get-CategoriaRelatorio {
    <# Classifica o arquivo pelo nome: gate | evidencia | pacote | sonda | desconhecido. #>
    param([Parameter(Mandatory = $true)][string]$Nome)
    $suites = ($Script:SuitesGateRelatorio.Keys | ForEach-Object { [regex]::Escape($_) }) -join '|'
    if ($Nome -match "^($suites)-(ps51|ps7)\.json$") { return [pscustomobject]@{ Categoria = 'gate'; Arquivo = $Matches[1]; Edicao = $Matches[2] } }
    if ($Nome -match '^(reproducao|sonda)-.+-Invoke-SondaCenariosQA-(ps51|ps7)\.json$') { return [pscustomobject]@{ Categoria = 'sonda'; Arquivo = 'Invoke-SondaCenariosQA'; Edicao = $Matches[2] } }
    if ($Nome -match '^reproducao-.+-Test-Pacote\.json$') { return [pscustomobject]@{ Categoria = 'pacote'; Arquivo = 'Test-Pacote'; Edicao = $null } }
    if ($Nome -match "^(reproducao|controle-negativo)-.*?(($suites)-)?(ps51|ps7)\.json$") {
        return [pscustomobject]@{ Categoria = 'evidencia'; Arquivo = $(if ($Matches[3]) { $Matches[3] } else { $null }); Edicao = $Matches[4] }
    }
    return [pscustomobject]@{ Categoria = 'desconhecido'; Arquivo = $null; Edicao = $null }
}

function Test-InteiroRelatorio {
    <# $null quando é inteiro >= 0; senão a explicação. Nunca converte. #>
    param($Objeto, [string]$Campo)
    $nomes = @($Objeto.PSObject.Properties.Name)
    if ($nomes -notcontains $Campo) { return "campo '$Campo' ausente" }
    $v = $Objeto.$Campo
    if ($null -eq $v) { return "campo '$Campo' nulo" }
    if (-not (($v -is [int]) -or ($v -is [long]))) {
        $tipo = $v.GetType().Name
        if ($v -is [string]) { return ("campo '{0}' é texto ('{1}'), não número inteiro" -f $Campo, $v) }
        if ($v -is [bool]) { return ("campo '{0}' é booleano, não número inteiro" -f $Campo) }
        return ("campo '{0}' não é inteiro ({1} {2})" -f $Campo, $tipo, $v)
    }
    if ($v -lt 0) { return ("campo '{0}' negativo ({1})" -f $Campo, $v) }
    return $null
}

function Test-TextoRelatorio {
    param($Objeto, [string]$Campo, [switch]$PodeVazio)
    $nomes = @($Objeto.PSObject.Properties.Name)
    if ($nomes -notcontains $Campo) { return "campo '$Campo' ausente" }
    $v = $Objeto.$Campo
    if ($null -eq $v) { return "campo '$Campo' nulo" }
    if ($v -isnot [string]) { return ("campo '{0}' não é texto ({1})" -f $Campo, $v.GetType().Name) }
    if (-not $PodeVazio -and -not $v.Trim()) { return "campo '$Campo' vazio" }
    return $null
}

function Test-DataUtcRelatorio {
    <#
      rc6 — $null quando DataUtc é um instante ISO 8601 em UTC; senão a
      explicação. Tipos desserializados: no Windows PowerShell 5.1 o valor é
      TEXTO (formato e data real conferidos); no PowerShell 7 o ConvertFrom-Json
      entrega DateTime — aceito só com Kind=Utc (texto com sufixo Z). Idade do
      relatório não é julgada aqui (relógio de parede não prova validade).
    #>
    param($Objeto, [string]$Campo = 'DataUtc')
    $pr = $Objeto.PSObject.Properties[$Campo]
    if (-not $pr) { return "campo '$Campo' ausente" }
    $v = $pr.Value
    if ($null -eq $v) { return "campo '$Campo' nulo" }
    if ($v -is [datetime]) {
        if ($v.Kind -ne [DateTimeKind]::Utc) { return ("campo '{0}' não está em UTC (DateTime Kind={1}; exigido o sufixo Z)" -f $Campo, $v.Kind) }
        return $null
    }
    if ($v -isnot [string]) { return ("campo '{0}' não é data ISO 8601 ({1})" -f $Campo, $v.GetType().Name) }
    if ($v -notmatch '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,7})?Z$') {
        return ("campo '{0}' não é data ISO 8601 em UTC (AAAA-MM-DDThh:mm:ss[.fffffff]Z): '{1}'" -f $Campo, $v)
    }
    $d = [datetime]::MinValue
    $fmts = [string[]]@("yyyy-MM-dd'T'HH:mm:ss'Z'", "yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'")
    $ok = [datetime]::TryParseExact($v, $fmts, [Globalization.CultureInfo]::InvariantCulture,
                                   ([Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal), [ref]$d)
    if (-not $ok) { return ("campo '{0}' com data inexistente: '{1}'" -f $Campo, $v) }
    return $null
}

function Test-ExecucaoContrato {
    <# rc6 — marcação de execução completa + reconciliação dos casos com o contrato da suíte. #>
    param([Parameter(Mandatory = $true)]$Relatorio, [Parameter(Mandatory = $true)]$Contrato, [object[]]$Casos = @())
    $p = New-Object System.Collections.ArrayList
    $pe = $Relatorio.PSObject.Properties['Execucao']
    if (-not $pe -or $null -eq $pe.Value -or $pe.Value -isnot [System.Management.Automation.PSCustomObject]) {
        [void]$p.Add('campo Execucao ausente: sem marcação de execução completa, o relatório não aprova o release')
    } else {
        $e = $pe.Value
        $pc = $e.PSObject.Properties['Completa']
        if (-not $pc -or $pc.Value -isnot [bool]) { [void]$p.Add('Execucao.Completa ausente ou não booleano') }
        elseif (-not $pc.Value) { [void]$p.Add('execução PARCIAL/filtrada (Execucao.Completa=false) — não aprova o release') }
        $gruposC = @($Contrato.Grupos | Where-Object { $_ })
        if ($gruposC.Count) {
            $solic = @($e.GruposSolicitados | ForEach-Object { "$_" })
            $faltaG = @($gruposC | Where-Object { $solic -cnotcontains "$_" })
            if ($faltaG.Count) { [void]$p.Add(('grupo(s) do contrato não executado(s): {0}' -f ($faltaG -join ', '))) }
        }
    }
    # casos x contrato: a fonte de verdade é o contrato versionado, não o JSON
    $chaves = @($Casos | Where-Object { $_ -is [System.Management.Automation.PSCustomObject] } | ForEach-Object { Get-ChaveCasoRelatorio $_ })
    $esperadas = @($Contrato.Casos | ForEach-Object { "$_" })
    $dups = @($chaves | Group-Object -CaseSensitive | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    if ($dups.Count) { [void]$p.Add(('caso(s) duplicado(s): {0}' -f (($dups | Select-Object -First 5) -join ', '))) }
    $faltam = @($esperadas | Where-Object { $chaves -cnotcontains $_ })
    $sobram = @($chaves | Select-Object -Unique | Where-Object { $esperadas -cnotcontains $_ })
    if ($faltam.Count) { [void]$p.Add(('{0} de {1} caso(s) do contrato AUSENTE(S) — execução incompleta ou filtrada: {2}{3}' -f $faltam.Count, $esperadas.Count, (($faltam | Select-Object -First 5) -join ', '), $(if ($faltam.Count -gt 5) { ', ...' } else { '' }))) }
    if ($sobram.Count) { [void]$p.Add(('{0} caso(s) FORA do contrato (atualize-o com Tools\Update-ContratoSuites.ps1): {1}' -f $sobram.Count, (($sobram | Select-Object -First 5) -join ', '))) }
    # parâmetros fixos da execução (ex.: sementes da tela aleatória)
    $ex = $Contrato.PSObject.Properties['Extras']
    if ($ex -and $ex.Value) {
        foreach ($x in $ex.Value.PSObject.Properties) {
            $rp = $Relatorio.PSObject.Properties[$x.Name]
            $obtido = if ($rp) { (ConvertTo-Json -InputObject $rp.Value -Compress -Depth 4) } else { '<ausente>' }
            $esperado = (ConvertTo-Json -InputObject $x.Value -Compress -Depth 4)
            if ($obtido -cne $esperado) { [void]$p.Add(("parâmetro '{0}' da execução = {1}; o contrato exige {2}" -f $x.Name, $obtido, $esperado)) }
        }
    }
    return $p.ToArray()
}

function Test-RelatorioSuite {
    <#
      Valida UM relatório de suíte. Devolve a lista de problemas (vazia = ok).
      -SuiteEsperada/-EdicaoEsperada/-ScriptEsperado/-HashEsperado: identidade;
      -ExigirSemFalhas: gate (Total > 0 e zero FAIL);
      -Contrato: entrada da suíte no contrato versionado (gate de release).
      rc7 — em modo gate (-ExigirSemFalhas) SEM -Contrato o relatório é
      reprovado (contadores coerentes não provam execução completa: sonda
      "suíte reduzida" do QA da rc5); -SemContrato dispensa isso EXPLICITAMENTE
      (checagem só de esquema, ou geração do próprio contrato).
    #>
    param([Parameter(Mandatory = $true)]$Relatorio, [string]$SuiteEsperada, [string]$EdicaoEsperada, [string]$ScriptEsperado,
          [string]$HashEsperado, [switch]$ExigirSemFalhas, $Contrato = $null, [switch]$SemContrato)
    $p = New-Object System.Collections.ArrayList
    if ($null -eq $Relatorio -or $Relatorio -is [array] -or $Relatorio -isnot [System.Management.Automation.PSCustomObject]) { [void]$p.Add('raiz do JSON não é um objeto'); return $p.ToArray() }
    foreach ($c in 'Suite', 'Script', 'SO', 'Importacao', 'PowerShell', 'Edicao') { $e = Test-TextoRelatorio $Relatorio $c; if ($e) { [void]$p.Add($e) } }
    $e = Test-DataUtcRelatorio $Relatorio; if ($e) { [void]$p.Add($e) }
    $e = Test-TextoRelatorio $Relatorio 'ScriptSha256'
    if ($e) { [void]$p.Add($e) } elseif ("$($Relatorio.ScriptSha256)" -notmatch '^[0-9A-Fa-f]{64}$') { [void]$p.Add(("ScriptSha256 não é SHA-256 (64 hex): '{0}'" -f $Relatorio.ScriptSha256)) }
    $contOk = $true
    foreach ($c in 'Passou', 'Falhou', 'Total') { $e = Test-InteiroRelatorio $Relatorio $c; if ($e) { [void]$p.Add($e); $contOk = $false } }
    # rc6 — Casos precisa ser LISTA no documento: lê o valor bruto da
    # propriedade (sem o desembrulho do pipeline, que tornaria um objeto único
    # indistinguível de uma lista de um elemento).
    $casos = $null
    $pCasos = $Relatorio.PSObject.Properties['Casos']
    if (-not $pCasos) { [void]$p.Add("campo 'Casos' ausente") }
    elseif ($null -eq $pCasos.Value) { [void]$p.Add("campo 'Casos' nulo") }
    elseif ($pCasos.Value -isnot [array]) { [void]$p.Add(("campo 'Casos' não é lista JSON (recebido {0}); um caso só também vem como [ {{...}} ]" -f $pCasos.Value.GetType().Name)) }
    else { $casos = @($pCasos.Value) }
    if ($null -ne $casos) {
        $nPass = 0; $nFail = 0; $ids = @{}; $i = 0
        foreach ($k in $casos) {
            $i++
            if ($k -isnot [System.Management.Automation.PSCustomObject]) { [void]$p.Add(("caso {0}: não é objeto" -f $i)); continue }
            foreach ($c in 'Suite', 'Tipo', 'Nome', 'Resultado') { $e = Test-TextoRelatorio $k $c; if ($e) { [void]$p.Add(("caso {0}: {1}" -f $i, $e)) } }
            foreach ($c in 'Id', 'Detalhe') { $e = Test-TextoRelatorio $k $c -PodeVazio; if ($e) { [void]$p.Add(("caso {0}: {1}" -f $i, $e)) } }
            $rot = if ("$($k.Id)") { "$($k.Id)" } else { "#$i" }
            switch -CaseSensitive ("$($k.Resultado)") {
                'PASS' { $nPass++ }
                'FAIL' { $nFail++ }
                'SKIP' { [void]$p.Add(("caso {0}: resultado SKIP não é aceito (o harness não pula casos; SKIP nunca conta como PASS)" -f $rot)) }
                default { [void]$p.Add(("caso {0}: resultado desconhecido '{1}' (aceitos: PASS, FAIL)" -f $rot, $k.Resultado)) }
            }
            if ("$($k.Tipo)" -and $Script:TiposCasoRelatorio -cnotcontains "$($k.Tipo)") { [void]$p.Add(("caso {0}: tipo desconhecido '{1}'" -f $rot, $k.Tipo)) }
            if ("$($k.Suite)" -and "$($Relatorio.Suite)" -and "$($k.Suite)" -cne "$($Relatorio.Suite)") { [void]$p.Add(("caso {0}: pertence à suíte '{1}', relatório é da '{2}'" -f $rot, $k.Suite, $Relatorio.Suite)) }
            if ("$($k.Id)") { if ($ids.ContainsKey("$($k.Id)")) { [void]$p.Add(("Id de caso repetido: {0}" -f $k.Id)) } else { $ids["$($k.Id)"] = 1 } }
        }
        if ($contOk) {
            $t = [long]$Relatorio.Total; $ps = [long]$Relatorio.Passou; $fl = [long]$Relatorio.Falhou
            if ($t -ne $casos.Count) { [void]$p.Add(("Total={0}, mas a lista tem {1} caso(s) (lista truncada ou total divergente)" -f $t, $casos.Count)) }
            if ($t -ne ($ps + $fl)) { [void]$p.Add(("Total={0} diferente de Passou+Falhou={1}" -f $t, ($ps + $fl))) }
            if ($ps -ne $nPass) { [void]$p.Add(("Passou={0}, mas há {1} caso(s) PASS" -f $ps, $nPass)) }
            if ($fl -ne $nFail) { [void]$p.Add(("Falhou={0}, mas há {1} caso(s) FAIL (falha oculta?)" -f $fl, $nFail)) }
        }
        if ($ExigirSemFalhas) {
            if ($casos.Count -eq 0) { [void]$p.Add('relatório do gate sem casos') }
            if ($nFail -gt 0) { [void]$p.Add(("{0} caso(s) FAIL — o gate exige zero" -f $nFail)) }
            if ($contOk -and [long]$Relatorio.Falhou -gt 0) { [void]$p.Add(("Falhou={0} — o gate exige zero" -f $Relatorio.Falhou)) }
            if ($contOk -and [long]$Relatorio.Total -le 0) { [void]$p.Add('Total=0 — o gate exige casos executados') }
        }
    }
    if ($null -ne $Contrato) { foreach ($x in @(Test-ExecucaoContrato -Relatorio $Relatorio -Contrato $Contrato -Casos @($casos))) { [void]$p.Add($x) } }
    elseif ($ExigirSemFalhas -and -not $SemContrato) { [void]$p.Add('relatório do gate verificado sem contrato de casos: execução completa não comprovada (contadores coerentes não bastam)') }
    if ($SuiteEsperada -and "$($Relatorio.Suite)" -cne $SuiteEsperada) { [void]$p.Add(("suíte registrada '{0}', esperada '{1}'" -f $Relatorio.Suite, $SuiteEsperada)) }
    if ($ScriptEsperado -and "$($Relatorio.Script)" -ine $ScriptEsperado) { [void]$p.Add(("objeto testado '{0}', esperado '{1}'" -f $Relatorio.Script, $ScriptEsperado)) }
    if ($EdicaoEsperada) {
        $edOk = if ($EdicaoEsperada -eq 'ps51') { ("$($Relatorio.Edicao)" -ceq 'Desktop') -and ("$($Relatorio.PowerShell)" -like '5.1*') } else { ("$($Relatorio.Edicao)" -ceq 'Core') -and ("$($Relatorio.PowerShell)" -like '7.*') }
        if (-not $edOk) { [void]$p.Add(("edição registrada '{0}'/PowerShell {1} não corresponde ao arquivo ({2})" -f $Relatorio.Edicao, $Relatorio.PowerShell, $EdicaoEsperada)) }
    }
    if ($HashEsperado -and "$($Relatorio.ScriptSha256)" -ine $HashEsperado) { [void]$p.Add(("SHA-256 registrado {0} ≠ do objeto testado atual {1}" -f $Relatorio.ScriptSha256, $HashEsperado)) }
    return $p.ToArray()
}

function Test-RelatorioPacote {
    <# Evidência de validação de PACOTE (Test-Pacote contra outra versão). #>
    param([Parameter(Mandatory = $true)]$Relatorio)
    $p = New-Object System.Collections.ArrayList
    if ($Relatorio -isnot [System.Management.Automation.PSCustomObject]) { [void]$p.Add('raiz do JSON não é um objeto'); return $p.ToArray() }
    foreach ($c in 'Pacote', 'Versao', 'PowerShell') { $e = Test-TextoRelatorio $Relatorio $c; if ($e) { [void]$p.Add($e) } }
    $e = Test-InteiroRelatorio $Relatorio 'Falhas'; if ($e) { [void]$p.Add($e) }
    $v = @(); if (@($Relatorio.PSObject.Properties.Name) -notcontains 'Verificacoes' -or $null -eq $Relatorio.Verificacoes) { [void]$p.Add("campo 'Verificacoes' ausente ou nulo") } else { $v = @($Relatorio.Verificacoes) }
    $nFail = @($v | Where-Object { "$($_.Resultado)" -ceq 'FAIL' }).Count
    $outros = @($v | Where-Object { "$($_.Resultado)" -cnotin @('PASS', 'FAIL') }).Count
    if ($outros) { [void]$p.Add(("{0} verificação(ões) com resultado desconhecido" -f $outros)) }
    if (-not $e -and [long]$Relatorio.Falhas -ne $nFail) { [void]$p.Add(("Falhas={0}, mas há {1} verificação(ões) FAIL" -f $Relatorio.Falhas, $nFail)) }
    return $p.ToArray()
}

function Test-RelatorioSonda {
    param([Parameter(Mandatory = $true)]$Relatorio, [string]$EdicaoEsperada)
    $p = New-Object System.Collections.ArrayList
    if ($Relatorio -isnot [System.Management.Automation.PSCustomObject]) { [void]$p.Add('raiz do JSON não é um objeto'); return $p.ToArray() }
    foreach ($c in 'Suite', 'Script', 'Versao', 'PowerShell', 'Edicao') { $e = Test-TextoRelatorio $Relatorio $c; if ($e) { [void]$p.Add($e) } }
    if ("$($Relatorio.Suite)" -cne 'SondaQA') { [void]$p.Add(("suíte registrada '{0}', esperada 'SondaQA'" -f $Relatorio.Suite)) }
    if ("$($Relatorio.ScriptSha256)" -notmatch '^[0-9A-Fa-f]{64}$') { [void]$p.Add('ScriptSha256 não é SHA-256 (64 hex)') }
    foreach ($c in 'QA01', 'QA02', 'QA03') { if ($null -eq $Relatorio.$c) { [void]$p.Add("campo '$c' ausente") } }
    if ($EdicaoEsperada) {
        $edOk = if ($EdicaoEsperada -eq 'ps51') { "$($Relatorio.Edicao)" -ceq 'Desktop' } else { "$($Relatorio.Edicao)" -ceq 'Core' }
        if (-not $edOk) { [void]$p.Add(("edição registrada '{0}' não corresponde ao arquivo ({1})" -f $Relatorio.Edicao, $EdicaoEsperada)) }
    }
    return $p.ToArray()
}

function Test-PastaResultados {
    <#
      Valida TODOS os JSON da pasta. Devolve uma lista de
      {Arquivo, Categoria, Problemas}. Presença: cada suíte do gate precisa do
      relatório 5.1; se houver algum relatório 7 do gate, todas precisam do 7.
      rc6: -Contrato (objeto de Tests\contrato-suites.json) é obrigatório para
      aprovar relatórios do gate; sem ele, todo relatório do gate reprova.
    #>
    param([Parameter(Mandatory = $true)][string]$Diretorio, [Parameter(Mandatory = $true)][string]$HashScript, [Parameter(Mandatory = $true)][string]$HashLauncher,
          $Contrato = $null)
    $saida = New-Object System.Collections.ArrayList
    $arqs = @(Get-ChildItem -LiteralPath $Diretorio -Filter '*.json' -File -Force -ErrorAction SilentlyContinue | Sort-Object Name)
    $gatePs7 = @($arqs | Where-Object { (Get-CategoriaRelatorio $_.Name).Categoria -eq 'gate' -and $_.Name -like '*-ps7.json' }).Count -gt 0
    foreach ($s in $Script:SuitesGateRelatorio.Keys) {
        foreach ($ed in @('ps51') + @($(if ($gatePs7) { 'ps7' }))) {
            $n = '{0}-{1}.json' -f $s, $ed
            if (-not ($arqs | Where-Object Name -eq $n)) { [void]$saida.Add([pscustomobject]@{ Arquivo = $n; Categoria = 'gate'; Problemas = @('relatório da suíte do gate ausente') }) }
        }
    }
    foreach ($a in $arqs) {
        $cat = Get-CategoriaRelatorio $a.Name
        $obj = $null; $erro = $null
        try { $obj = [IO.File]::ReadAllText($a.FullName) | ConvertFrom-Json -ErrorAction Stop } catch { $erro = "JSON inválido: $($_.Exception.Message)" }
        $prob = @()
        if ($erro) { $prob = @($erro) }
        else {
            switch ($cat.Categoria) {
                'gate' {
                    $ehLauncher = ($cat.Arquivo -eq 'Test-Launcher')
                    $nomeSuite = $Script:SuitesGateRelatorio[$cat.Arquivo]
                    $ent = $null; $probContrato = @()
                    if ($null -eq $Contrato) { $probContrato = @('contrato de casos (Tests\contrato-suites.json) ausente ou ilegível: execução completa não verificável') }
                    else {
                        $ent = @($Contrato.Suites | Where-Object { "$($_.Suite)" -ceq $nomeSuite }) | Select-Object -First 1
                        if (-not $ent) { $probContrato = @("suíte '$nomeSuite' sem entrada no contrato de casos") }
                    }
                    $prob = @(Test-RelatorioSuite -Relatorio $obj -SuiteEsperada $nomeSuite -EdicaoEsperada $cat.Edicao `
                        -ScriptEsperado $(if ($ehLauncher) { 'Manutencao-Windows.bat' } else { 'Manutencao-Windows.ps1' }) `
                        -HashEsperado $(if ($ehLauncher) { $HashLauncher } else { $HashScript }) -ExigirSemFalhas -Contrato $ent -SemContrato:($null -eq $ent)) + @($probContrato)   # sem entrada: $probContrato já reprova
                }
                'evidencia' {
                    $esp = if ($cat.Arquivo) { $Script:SuitesGateRelatorio[$cat.Arquivo] } else { $null }
                    $prob = @(Test-RelatorioSuite -Relatorio $obj -SuiteEsperada $esp -EdicaoEsperada $cat.Edicao)
                    if (-not $esp -and "$($obj.Suite)" -and @($Script:SuitesGateRelatorio.Values) -cnotcontains "$($obj.Suite)") { $prob += ("suíte '{0}' desconhecida" -f $obj.Suite) }
                }
                'pacote' { $prob = @(Test-RelatorioPacote -Relatorio $obj) }
                'sonda' { $prob = @(Test-RelatorioSonda -Relatorio $obj -EdicaoEsperada $cat.Edicao) }
                default { $prob = @('arquivo de resultado não reconhecido (nome fora das categorias gate/evidência/pacote/sonda)') }
            }
        }
        [void]$saida.Add([pscustomobject]@{ Arquivo = $a.Name; Categoria = $cat.Categoria; Problemas = @($prob) })
    }
    return ,$saida
}

if ($MyInvocation.InvocationName -eq '.') { return }

# ---------------------------------------------------------------------------
# Uso direto (CLI)
$raizPacote = Split-Path -Parent $PSScriptRoot
if (-not $Diretorio) { $Diretorio = Join-Path $raizPacote 'Tests\Resultados' }
if (-not $ScriptPrincipal) { $ScriptPrincipal = Join-Path $raizPacote 'Manutencao-Windows.ps1' }
if (-not $Launcher) { $Launcher = Join-Path $raizPacote 'Manutencao-Windows.bat' }
if (-not $Contrato) { $Contrato = Join-Path $raizPacote 'Tests\contrato-suites.json' }
foreach ($x in @($Diretorio, $ScriptPrincipal, $Launcher)) { if (-not (Test-Path -LiteralPath $x)) { Write-Host "Não encontrado: $x" -ForegroundColor Red; exit 2 } }
. (Join-Path $PSScriptRoot 'CodigoFonte.ps1')
$hs = Get-HashCodigo -Caminho $ScriptPrincipal   # 7.6 — hash do CÓDIGO (entrada + módulo)
$hl = (Get-FileHash -LiteralPath $Launcher -Algorithm SHA256).Hash
$objContrato = $null
try { $objContrato = Read-ContratoSuites -Caminho $Contrato } catch { Write-Host ("Contrato de casos indisponível ({0}): relatórios do gate serão reprovados." -f $_.Exception.Message) -ForegroundColor Yellow }
$r = Test-PastaResultados -Diretorio $Diretorio -HashScript $hs -HashLauncher $hl -Contrato $objContrato
$falhas = 0
foreach ($x in $r) {
    if (@($x.Problemas).Count) { $falhas++; foreach ($m in $x.Problemas) { Write-Host ("FAIL  [RESULTADOS] {0} ({1}): {2}" -f $x.Arquivo, $x.Categoria, $m) -ForegroundColor Red } }
}
Write-Host ("RESULTADOS: {0} arquivo(s) verificado(s), {1} com problema(s)" -f @($r).Count, $falhas)
if ($falhas) { exit 1 }
exit 0
