param([Parameter(Mandatory = $true)][string]$Raiz, [string]$Saida, [string[]]$Extras = @())
# Análise estática SÓ DE LEITURA (parser do PowerShell): nada é executado do código analisado.
$ErrorActionPreference = 'Stop'
$arquivos = @(Get-ChildItem -LiteralPath (Join-Path $Raiz 'Modulo\ManutencaoWindows\Privado') -Filter '*.ps1' | Sort-Object Name) + @(Get-Item -LiteralPath (Join-Path $Raiz 'Manutencao-Windows.ps1')) + @(foreach ($x in $Extras) { Get-Item -LiteralPath $x })
$asts = @{}
foreach ($f in $arquivos) {
    $tok = $null; $err = $null
    $a = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tok, [ref]$err)
    if ($err.Count) { foreach ($e in $err) { "PARSE $($f.Name):$($e.Extent.StartLineNumber) $($e.Message)" } }
    $asts[$f.Name] = $a
}
# funções definidas (todas, inclusive aninhadas)
$funcs = @{}
foreach ($k in $asts.Keys) {
    foreach ($fd in $asts[$k].FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
        $params = @()
        if ($fd.Body.ParamBlock) { $params += @($fd.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath }) }
        if ($fd.Parameters) { $params += @($fd.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath }) }
        $adv = $false
        if ($fd.Body.ParamBlock) { foreach ($at in $fd.Body.ParamBlock.Attributes) { if ($at.TypeName.Name -in @('CmdletBinding')) { $adv = $true } } ; foreach ($p in $fd.Body.ParamBlock.Parameters) { foreach ($at in $p.Attributes) { if ($at -is [System.Management.Automation.Language.AttributeAst] -and $at.TypeName.Name -eq 'Parameter') { $adv = $true } } } }
        $funcs[$fd.Name] = [pscustomobject]@{ Nome = $fd.Name; Params = $params; Avancada = $adv; Arquivo = $k; Linha = $fd.Extent.StartLineNumber }
    }
}
$comuns = @('Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable', 'WhatIf', 'Confirm', 'ProgressAction')
$cacheCmd = @{}
$res = New-Object System.Collections.ArrayList
foreach ($k in ($asts.Keys | Sort-Object)) {
    foreach ($c in $asts[$k].FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $nome = $c.GetCommandName()
        if (-not $nome) { continue }
        $nomeP = $nome
        if ($nome -match '^[A-Za-z.]+\\(.+)$') { $nomeP = $Matches[1] }
        $nomados = @($c.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] } | ForEach-Object { $_.ParameterName })
        if ($funcs.ContainsKey($nomeP)) {
            $f = $funcs[$nomeP]
            foreach ($pn in $nomados) {
                $hits = @($f.Params | Where-Object { $_ -like "$pn*" })
                $exato = @($f.Params | Where-Object { $_ -ieq $pn })
                if ($exato.Count) { continue }
                if ($f.Avancada -and @($comuns | Where-Object { $_ -like "$pn*" }).Count) { continue }
                if ($hits.Count -eq 1) { continue }
                [void]$res.Add(('PARAM {0}:{1} {2} -{3} ({4})' -f $k, $c.Extent.StartLineNumber, $nomeP, $pn, $(if ($hits.Count -gt 1) { 'AMBIGUO ' + ($hits -join ',') } else { 'INEXISTENTE; params: ' + ($f.Params -join ',') })))
            }
            continue
        }
        if (-not $cacheCmd.ContainsKey($nome)) { $cacheCmd[$nome] = @(Get-Command -Name $nome -ErrorAction SilentlyContinue) | Select-Object -First 1 }
        $cmd = $cacheCmd[$nome]
        if (-not $cmd) { [void]$res.Add(('CMD {0}:{1} {2} (não encontrado)' -f $k, $c.Extent.StartLineNumber, $nome)); continue }
        if ($cmd.CommandType -in @('Cmdlet', 'Function') -and $cmd.Parameters) {
            $pnames = @($cmd.Parameters.Keys) + @($cmd.Parameters.Values | ForEach-Object { $_.Aliases })
            foreach ($pn in $nomados) {
                if (@($pnames | Where-Object { $_ -ieq $pn }).Count) { continue }
                $hits = @($cmd.Parameters.Keys | Where-Object { $_ -like "$pn*" })
                if ($hits.Count -eq 1) { continue }
                [void]$res.Add(('CPARAM {0}:{1} {2} -{3} ({4})' -f $k, $c.Extent.StartLineNumber, $nome, $pn, $(if ($hits.Count -gt 1) { 'AMBIGUO ' + ($hits -join ',') } else { 'INEXISTENTE' })))
            }
        }
    }
}
# variáveis lidas sem atribuição na função (aproximação: atribuição em QUALQUER ponto da função ou dos escopos léxicos externos)
$auto = @('_', 'PSItem', 'args', 'input', 'Matches', 'true', 'false', 'null', 'PSScriptRoot', 'PSCommandPath', 'Error', 'LASTEXITCODE', 'PSVersionTable', 'Host', 'PSCmdlet', 'MyInvocation',
          'ExecutionContext', 'PSBoundParameters', 'this', 'foreach', 'switch', 'ErrorActionPreference', 'ProgressPreference', 'ConfirmPreference', 'WhatIfPreference', 'VerbosePreference',
          'OFS', 'pwd', 'HOME', 'PID', 'IsWindows', 'IsCoreCLR', 'PSEdition', 'PSHOME', 'ShellId', 'StackTrace', 'sender', 'EventArgs', 'Event', 'PSDefaultParameterValues', 'PSUICulture', 'PSCulture',
          'InformationPreference', 'WarningPreference', 'DebugPreference', 'NestedPromptLevel', 'PSStyle', 'OutputEncoding', 'FormatEnumerationLimit', 'MaximumHistoryCount', 'PSSessionOption', 'PSEmailServer', '?', '^', '$')
$globais = @{}
foreach ($k in $asts.Keys) {
    foreach ($as in $asts[$k].FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
        $l = $as.Left; if ($l -is [System.Management.Automation.Language.ConvertExpressionAst]) { $l = $l.Child }
        if ($l -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $fd = $as.Parent; while ($fd -and -not ($fd -is [System.Management.Automation.Language.FunctionDefinitionAst])) { $fd = $fd.Parent }
            if (-not $fd) { $globais[$l.VariablePath.UserPath -replace '^(script|global):', ''] = $true }
        }
    }
    if ($asts[$k].ParamBlock) { foreach ($p in $asts[$k].ParamBlock.Parameters) { $globais[$p.Name.VariablePath.UserPath] = $true } }
}
foreach ($k in ($asts.Keys | Sort-Object)) {
    foreach ($fd in $asts[$k].FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
        $def = @{}
        # parâmetros desta função e das funções que a contêm
        $x = $fd
        while ($x) {
            if ($x -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                if ($x.Body.ParamBlock) { foreach ($p in $x.Body.ParamBlock.Parameters) { $def[$p.Name.VariablePath.UserPath] = $true } }
                if ($x.Parameters) { foreach ($p in $x.Parameters) { $def[$p.Name.VariablePath.UserPath] = $true } }
                foreach ($as in $x.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
                    foreach ($v in $as.Left.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) { $def[$v.VariablePath.UserPath] = $true }
                }
                foreach ($fe in $x.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.ForEachStatementAst] }, $true)) { $def[$fe.Variable.VariablePath.UserPath] = $true }
                foreach ($pb in $x.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.ParamBlockAst] }, $true)) { foreach ($p in $pb.Parameters) { $def[$p.Name.VariablePath.UserPath] = $true } }
                foreach ($c in $x.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                    # [ref]$v, -OutVariable/-ErrorVariable/-Variable nomes
                    $els = @($c.CommandElements)
                    for ($i = 0; $i -lt $els.Count; $i++) {
                        if ($els[$i] -is [System.Management.Automation.Language.CommandParameterAst] -and $els[$i].ParameterName -match '^(OutVariable|ErrorVariable|WarningVariable|Variable|ov|ev|PipelineVariable|pv)$' -and $i + 1 -lt $els.Count) { $def[("$($els[$i+1].Extent.Text)" -replace "^['""+]|['""]$", '')] = $true }
                    }
                }
            }
            $x = $x.Parent
        }
        foreach ($v in $fd.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) {
            $up = $v.VariablePath.UserPath
            if ($up -match '^(script|global|env|using|function|variable|private|local):') { continue }
            if ($v.VariablePath.DriveName) { continue }
            if ($def.ContainsKey($up) -or $auto -contains $up -or $globais.ContainsKey($up)) { continue }
            # dentro de uma função aninhada definida no corpo? essa é analisada à parte
            $p2 = $v.Parent; $outra = $false
            while ($p2 -and $p2 -ne $fd) { if ($p2 -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $outra = $true; break }; $p2 = $p2.Parent }
            if ($outra) { continue }
            [void]$res.Add(('VAR {0}:{1} {2} ${3}' -f $k, $v.Extent.StartLineNumber, $fd.Name, $up))
        }
    }
}
$out = @($res | Sort-Object -Unique)
if ($Saida) { $out | Set-Content -LiteralPath $Saida -Encoding UTF8 }
$out
