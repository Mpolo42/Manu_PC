#Requires -Version 5.1
<#
.SYNOPSIS
    Validação do pacote — BLOQUEIA o empacotamento quando algo não confere.

.DESCRIPTION
    Verificações (todas precisam passar):
      PARSER      nenhum .ps1 com erro de sintaxe (Windows PowerShell 5.1 E a
                  edição atual);
      ENCODING    .ps1 em UTF-8 COM BOM e CRLF; .bat em ASCII puro e CRLF;
      VERSAO      fonte única $Script:Versao igual a .NOTES, cabeçalho e ajuda
                  do .bat, _esquema do config.json, título do README e nome do
                  CHANGELOG-v<versão>.md;
      IMPORTACAO  o script tem a guarda de importação controlada e nada antes
                  dela executa comandos com efeito (mesmo critério do harness);
                  7.6: ou é entrada + módulo cujos arquivos só DEFINEM;
      MODULO      (7.6) manifesto coerente (versão, edições, exportações
                  explícitas = Export-ModuleMember, FileList), módulo raiz com
                  todos os arquivos de Privado uma vez (7.7: ou EMPACOTADO, uma
                  região íntegra por arquivo de origem, sem Privado), entrada fina
                  que só importa o módulo, API pública = entrada + funções PURAS;
      CONFIG      config.json válido pelo próprio Import-AppConfig do script,
                  sem chave desconhecida, com valores = padrões internos;
      BASELINE    nenhuma função de primeiro nível das baselines sumiu (prova
                  necessária, NÃO suficiente, de compatibilidade);
      MUTACAO     o inventário de pontos de mutação (comando com efeito por
                  função) é idêntico ao inventário REVISADO em
                  Tools\pontos-de-mutacao.json — ponto novo exige revisão;
      PUREZA      (rc2) modelo e renderização da tela ($Script:FuncoesPurasTela)
                  não chamam Windows, $Host nem estado global, e as funções
                  de redesenho não chamam coletores (rc3: detector único
                  Get-ImpurezasFuncao — auxílio de revisão, não prova);
      RESULTADOS  (rc4, com -VerificarResultados) validação SEMÂNTICA dos JSON de
                  Tests\Resultados por Tools\Test-RelatorioSuite.ps1: esquema e
                  tipos (contadores inteiros >= 0; nulo, ausente, texto ou
                  fracionário são rejeitados), Total = nº de casos = Passou +
                  Falhou, contagem por resultado, resultados desconhecidos e SKIP
                  rejeitados, identidade (suíte, edição, objeto testado), SHA-256
                  do script/launcher ATUAL e zero falhas nos relatórios do gate;
                  arquivo fora das categorias conhecidas é rejeitado. (Substitui o
                  grupo JSON da rc3, que aceitava contadores contraditórios.)
      LAUNCHER    o .bat não resolve PowerShell pelo PATH;
      CODIGO      o script principal não usa Invoke-Expression;
      MANIFESTO   (-VerificarManifesto) SHA256SUMS.txt confere com os arquivos
                  (só integridade; independe de -VerificarResultados).

.PARAMETER Raiz
    Pasta do pacote (padrão: a pasta pai de Tools).
.PARAMETER GerarInventario
    Só imprime o inventário atual de pontos de mutação (para revisão humana).
#>
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [switch]$VerificarManifesto,
    [switch]$VerificarResultados,
    [switch]$GerarInventario,
    [string]$ArquivoResultado
)

$Script:Checks = New-Object System.Collections.ArrayList
function Add-Check { param([string]$Grupo, [string]$Nome, [bool]$Ok, [string]$Detalhe = '')
    [void]$Script:Checks.Add([pscustomobject]@{ Grupo = $Grupo; Nome = $Nome; Resultado = $(if ($Ok) { 'PASS' } else { 'FAIL' }); Detalhe = $Detalhe })
    if (-not $Ok) { Write-Host ("FAIL  [{0}] {1} — {2}" -f $Grupo, $Nome, $Detalhe) -ForegroundColor Red }
}

$Raiz = (Resolve-Path -LiteralPath $Raiz).Path
$principal = Join-Path $Raiz 'Manutencao-Windows.ps1'
$bat       = Join-Path $Raiz 'Manutencao-Windows.bat'
$cfgArq    = Join-Path $Raiz 'Config\config.json'
$readme    = Join-Path $Raiz 'README.md'
# 7.6 — código = entrada + módulo (Modulo\ManutencaoWindows); visão única em Tools\CodigoFonte.ps1 (da PRÓPRIA ferramenta)
. (Join-Path $PSScriptRoot 'CodigoFonte.ps1')
Write-Host ("Pacote: {0}" -f $Raiz) -ForegroundColor DarkGray

$MutantesConhecidos = @('Remove-Item', 'Set-Content', 'Add-Content', 'New-Item', 'Move-Item', 'Copy-Item', 'Rename-Item', 'Out-File',
    'Set-ItemProperty', 'New-ItemProperty', 'Remove-ItemProperty', 'Remove-LocalUser', 'Remove-CimInstance', 'Invoke-CimMethod',
    'Start-ScheduledTask', 'Stop-Process', 'Start-Process', 'Start-Service', 'Restart-Service', 'Stop-Service', 'Set-Service',
    'Set-Acl', 'Remove-VinculoSeguro', 'Invoke-NativeCommand', 'Invoke-OperacaoLonga', 'Restart-Computer', 'Stop-Computer',
    # 7.6 — envio de dados para FORA também é ponto revisado
    'Invoke-RestMethod', 'Invoke-WebRequest',
    # 7.3.7 — os cmdlets com efeito da 7.3.6 (opções 15 e 16) que o inventário não via
    'Remove-PrintJob', 'Clear-DnsClientCache')

function Get-InventarioMutacao {
    param($Ast)
    $inv = @{}
    foreach ($cmd in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $nome = $cmd.GetCommandName()
        if (-not $nome -or ($MutantesConhecidos -notcontains $nome)) { continue }
        # função que contém DIRETAMENTE a chamada (a mais interna)
        $p = $cmd.Parent
        while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }
        $dono = if ($p) { $p.Name } else { '(nível superior)' }
        $k = "$dono|$nome"
        if ($inv.ContainsKey($k)) { $inv[$k]++ } else { $inv[$k] = 1 }
    }
    return $inv
}

# ---------------------------------------------------------------------------
# PARSER (edição atual + Windows PowerShell 5.1 quando disponível)
# ---------------------------------------------------------------------------
$ps1s = @(Get-ChildItem -LiteralPath $Raiz -Recurse -File -Force | Where-Object { $_.Extension -in @('.ps1', '.psm1', '.psd1') })   # rc5 — -Force: oculto também é analisado; 7.6 — .psm1 e .psd1 do módulo
foreach ($f in $ps1s) {
    $tk = $null; $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tk, [ref]$e)
    Add-Check 'PARSER' ("{0} ({1})" -f $f.FullName.Substring($Raiz.Length + 1), $PSVersionTable.PSVersion) ($e.Count -eq 0) (($e | Select-Object -First 3 | ForEach-Object { "L$($_.Extent.StartLineNumber): $($_.Message)" }) -join ' | ')
}
$ps51 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
if ($PSVersionTable.PSEdition -eq 'Core' -and (Test-Path -LiteralPath $ps51)) {
    $lista = ($ps1s | ForEach-Object { $_.FullName }) -join '|'
    $cmd = "`$r=@(); foreach (`$p in ('$($lista.Replace("'", "''"))' -split '\|')) { `$t=`$null;`$e=`$null; [void][System.Management.Automation.Language.Parser]::ParseFile(`$p,[ref]`$t,[ref]`$e); `$r += ('{0}|{1}' -f `$p, `$e.Count) }; `$r"
    $n51 = 0
    foreach ($l in @(& $ps51 -NoProfile -Command $cmd)) {
        $partes = "$l" -split '\|'
        if ($partes.Count -eq 2) { $n51++; Add-Check 'PARSER' ("{0} (5.1)" -f $partes[0].Substring($Raiz.Length + 1)) ($partes[1] -eq '0') "erros: $($partes[1])" }
    }
    # rc5 — se o processo 5.1 falhasse (ou devolvesse menos linhas), nenhum
    # check era criado e o grupo passava em silêncio.
    Add-Check 'PARSER' 'Windows PowerShell 5.1 analisou todos os .ps1' ($n51 -eq $ps1s.Count) ("{0} de {1}" -f $n51, $ps1s.Count)
}

# ---------------------------------------------------------------------------
# ENCODING
# ---------------------------------------------------------------------------
foreach ($f in $ps1s) {
    $b = [IO.File]::ReadAllBytes($f.FullName)
    $bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)
    $txt = [Text.Encoding]::UTF8.GetString($b)
    $lf = ([regex]::Matches($txt, "(?<!`r)`n")).Count
    Add-Check 'ENCODING' ("{0}: UTF-8 com BOM e CRLF" -f $f.Name) ($bom -and $lf -eq 0) ("BOM={0}; LF soltos={1}" -f $bom, $lf)
}
if (Test-Path -LiteralPath $bat) {
    $bb = [IO.File]::ReadAllBytes($bat)
    $naoAscii = @($bb | Where-Object { $_ -gt 127 }).Count
    $lfb = ([regex]::Matches([Text.Encoding]::ASCII.GetString($bb), "(?<!`r)`n")).Count
    Add-Check 'ENCODING' 'Manutencao-Windows.bat: ASCII puro e CRLF' (($naoAscii -eq 0) -and ($lfb -eq 0)) ("não-ASCII={0}; LF soltos={1}" -f $naoAscii, $lfb)
} else { Add-Check 'ENCODING' 'Manutencao-Windows.bat existe' $false 'ausente' }

# ---------------------------------------------------------------------------
# VERSÃO (fonte única)
# ---------------------------------------------------------------------------
$tk = $null; $e = $null
# 7.6 — AST do CÓDIGO (entrada + módulo); erro de sintaxe já reprova no grupo PARSER
try { $ast = Get-AstCodigo -Caminho $principal } catch { $ast = [System.Management.Automation.Language.Parser]::ParseFile($principal, [ref]$tk, [ref]$e) }
$atrib = $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:Versao' } | Select-Object -First 1
$versao = if ($atrib) { $atrib.Right.Extent.Text.Trim("'", '"', ' ') } else { $null }
Add-Check 'VERSAO' 'Fonte única $Script:Versao encontrada' ([bool]$versao) "$versao"
if ([IO.File]::Exists((Join-Path $Raiz 'Tools\linhagem-release.json')) -or ($versao -eq '7.3.0' -and [IO.File]::Exists((Join-Path $Raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')))) {
    $linhagem = Get-ManifestoLinhagem -Raiz $Raiz
    Add-Check 'LINHAGEM' 'Identidade explicita confere com o manifesto do modulo e a versao publica' ([bool]($linhagem -and $linhagem.Atual.Versao -ceq $versao)) ''
    Add-Check 'LINHAGEM' 'Nova 7.3.0 deriva da 7.12.0; historica nao recebe o alias do release novo' ([bool]($linhagem -and (Test-AncestralidadeRelease $linhagem $linhagem.Atual.Id '7.12.0' -Estrita) -and -not (Test-AncestralidadeRelease $linhagem '7.3.0-historica' '7.12.0'))) ''
}
if ($versao) {
    $esc = [regex]::Escape($versao)
    $txtPs1 = [IO.File]::ReadAllText($principal)
    Add-Check 'VERSAO' '.NOTES "Versão" = $Script:Versao' ($txtPs1 -match "Versão \.+:\s*$esc(\s|$)") ''
    $txtBat = if (Test-Path -LiteralPath $bat) { [IO.File]::ReadAllText($bat) } else { '' }
    Add-Check 'VERSAO' 'Cabeçalho do .bat = $Script:Versao' ($txtBat -match "LAUNCHER\s+v$esc(\s|$)") ''
    Add-Check 'VERSAO' 'Ajuda do .bat = $Script:Versao' ($txtBat -match "Unificada v$esc - launcher") ''
    $txtCfg = if (Test-Path -LiteralPath $cfgArq) { [IO.File]::ReadAllText($cfgArq) } else { '' }
    Add-Check 'VERSAO' 'config.json _esquema = $Script:Versao' ($txtCfg -match "Unificada v$esc ") ''
    $l1 = if (Test-Path -LiteralPath $readme) { (Get-Content -LiteralPath $readme -TotalCount 1 -Encoding UTF8) } else { '' }
    Add-Check 'VERSAO' 'Título do README = $Script:Versao' ("$l1" -match "v$esc(\s|$)") "$l1"
    Add-Check 'VERSAO' "CHANGELOG-v$versao.md existe" (Test-Path -LiteralPath (Join-Path $Raiz "CHANGELOG-v$versao.md")) ''
    # nenhum CHANGELOG é de uma versão POSTERIOR à atual. 8.0.0 — a regra compara com a versão atual (antes: "nenhum
    # 8.x ou 9.x", escrita na linha 7.x, que reprovaria a própria 8.0.0); continua recusando 8.x e 9.x enquanto a atual
    # for 7.x e passa a recusar também uma 7.x mais nova que a atual. Nome fora do padrão vX.Y.Z também reprova.
    $versaoNum = $null; try { $versaoNum = [version](($versao -split '-')[0]) } catch { $versaoNum = $null }
    foreach ($ln in @(Get-ChildItem -LiteralPath $Raiz -Filter 'CHANGELOG-v*.md' | ForEach-Object { $_.Name })) {
        $mCh = [regex]::Match($ln, '^CHANGELOG-v(\d+\.\d+\.\d+)(-[^.]+)?\.md$')
        $okCh = $mCh.Success -and $versaoNum -and ([version]$mCh.Groups[1].Value -le $versaoNum)
        Add-Check 'VERSAO' "CHANGELOG não é de versão futura: $ln" ([bool]$okCh) ''
    }
}

# ---------------------------------------------------------------------------
# IMPORTAÇÃO CONTROLADA e CÓDIGO
# ---------------------------------------------------------------------------
# Harness da PRÓPRIA ferramenta (permite validar pastas de versões antigas).
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tests\Harness.ps1')
$plano = $null; $erroPlano = $null
try { $plano = Get-PlanoImportacao -Caminho $principal } catch { $erroPlano = $_.Exception.Message }
Add-Check 'IMPORTACAO' 'Importação controlada: guarda (arquivo único) ou módulo só com definições, sem efeitos na carga' ($plano -and $plano.Modo -in @('DotSource', 'Modulo')) $(if ($erroPlano) { $erroPlano } elseif ($plano) { $plano.Modo } else { '' })
$iex = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and ($n.GetCommandName() -in @('Invoke-Expression', 'iex')) }, $true))
Add-Check 'CODIGO' 'Código (entrada + módulo) sem Invoke-Expression' ($iex.Count -eq 0) ("ocorrências: {0}" -f $iex.Count)

# ---------------------------------------------------------------------------
# LAUNCHER
# ---------------------------------------------------------------------------
if (Test-Path -LiteralPath $bat) {
    $semRem = (([IO.File]::ReadAllLines($bat)) | Where-Object { $_ -notmatch '^\s*REM\b' -and $_ -notmatch '^\s*echo\b' }) -join "`n"
    Add-Check 'LAUNCHER' 'Não usa "where" para localizar o PowerShell' ($semRem -notmatch '(?im)^\s*where\s') ''
    Add-Check 'LAUNCHER' 'Executável do PowerShell por caminho absoluto' (($semRem -match '%SystemRoot%\\System32\\WindowsPowerShell\\v1\.0\\powershell\.exe') -and ($semRem -notmatch 'set "PSEXE=(pwsh|powershell)\.exe"')) ''
}

# ---------------------------------------------------------------------------
# CONFIG (pelo próprio Import-AppConfig do script)
# ---------------------------------------------------------------------------
if ($plano -and $plano.Modo -in @('DotSource', 'Modulo')) {
    if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }   # 7.6 — módulo: arquivos na ordem do módulo raiz
    $Script:Estado.ModoEfetivo = 'Corporativo'   # chave desconhecida = ERRO
    $rc = Import-AppConfig -Caminho $cfgArq
    Add-Check 'CONFIG' 'config.json válido, sem chave desconhecida (critério Corporativo)' (@($rc.Erros).Count -eq 0) ((@($rc.Erros) | Select-Object -First 3) -join ' | ')
    $def = Get-DefaultConfig
    $dif = @($Script:Schema.Keys | Where-Object { "$(@($rc.Config[$_] | ForEach-Object { "$_" } | Sort-Object) -join '|')" -ne "$(@($def[$_] | ForEach-Object { "$_" } | Sort-Object) -join '|')" })
    Add-Check 'CONFIG' 'config.json = padrões internos em todas as chaves' ($dif.Count -eq 0) ($dif -join ', ')
    # rc8 — ÚNICA exceção documentada (decisão do solicitante): a política AD de 9 meses é
    # SEM backup por padrão (PerfisInativosADSemBackup=true). 7.5: a chave virou LEGADA — não
    # arma nada; false explícito só BLOQUEIA a AD >9 meses ([MIGRACAO]) até a revisão.
    $excecoesDestrutivas = @('PerfisInativosADSemBackup')
    $destrutivasLigadas = @($Script:Schema.Keys | Where-Object { $Script:Schema[$_].Destrutiva -and $Script:Schema[$_].Tipo -eq 'bool' -and $def[$_] -ne $false -and $excecoesDestrutivas -notcontains $_ })
    Add-Check 'CONFIG' 'Nenhuma chave destrutiva ligada por padrão (exceção documentada: PerfisInativosADSemBackup, legada)' ($destrutivasLigadas.Count -eq 0) ($destrutivasLigadas -join ', ')
    # 7.5 — chaves que ARMAVAM exclusão: trava global, a chave de CADA regra, conta local e tipo domínio.
    # 7.3.4 — sem travas (decisão do usuário): continuam no esquema como LEGADAS (aceitas, sem efeito) e com padrão false
    $armam = @('ExcluirContasLocais', 'PermitirPoliticaLocal180', 'PermitirPoliticaAD9Meses', 'PermitirPoliticaLocal365', 'PermitirRemoverContaLocal', 'PermitirRemoverPerfilDominio')
    $armadas = @($armam | Where-Object { -not $Script:Schema.Contains($_) -or $def[$_] -ne $false -or -not $Script:Schema[$_].Contains('Legada') })
    Add-Check 'CONFIG' 'Antigas travas de exclusão (trava global, 3 regras, conta local, domínio) no esquema como LEGADAS, padrão false' ($armadas.Count -eq 0) ($armadas -join ', ')
    Add-Check 'CONFIG' 'VersaoConfig padrão = versão máxima do esquema (config nova não passa por migração)' ($Script:Schema.Contains('VersaoConfig') -and $def['VersaoConfig'] -eq $Script:Schema['VersaoConfig'].Max) ("padrão {0}" -f $def['VersaoConfig'])
    $j = [IO.File]::ReadAllText($cfgArq) | ConvertFrom-Json
    $legadas = @($Script:Schema.Keys | Where-Object { $Script:Schema[$_].Contains('Legada') })
    $semChave = @($Script:Schema.Keys | Where-Object { -not $Script:Schema[$_].Contains('Alias') -and $legadas -notcontains $_ -and -not ($j.PSObject.Properties.Name -contains $_) })
    Add-Check 'CONFIG' 'config.json declara todas as chaves do esquema (exceto alias e chaves legadas)' ($semChave.Count -eq 0) ($semChave -join ', ')
    # 7.5 — configuração antiga não é consentimento: o arquivo entregue NÃO traz chave legada
    $legadasNoArquivo = @($legadas | Where-Object { $j.PSObject.Properties.Name -contains $_ })
    Add-Check 'CONFIG' 'config.json entregue sem chaves LEGADAS' ($legadasNoArquivo.Count -eq 0) ($legadasNoArquivo -join ', ')
    # 7.5 — Config\config.schema.json (JSON Schema) gerado do esquema do script: a função vem
    # da PRÓPRIA ferramenta (como o harness), extraída pelo parser (sem executar o arquivo)
    $arqEsq = Join-Path $Raiz 'Config\config.schema.json'
    $okEsq = $false; $detEsq = 'ausente (gere com Tools\Export-EsquemaConfig.ps1)'
    $tkE = $null; $erE = $null
    $astE = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'Export-EsquemaConfig.ps1'), [ref]$tkE, [ref]$erE)
    $fnE = $astE.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'ConvertTo-EsquemaConfigJson' }, $true)
    if (-not $fnE) { $detEsq = 'Tools\Export-EsquemaConfig.ps1 sem ConvertTo-EsquemaConfigJson' }
    elseif (Test-Path -LiteralPath $arqEsq) {
        . ([scriptblock]::Create($fnE.Extent.Text))
        $jaE = [IO.File]::ReadAllText($arqEsq) | ConvertFrom-Json | ConvertTo-Json -Depth 12 -Compress
        $jbE = ConvertTo-EsquemaConfigJson -Esquema $Script:Schema -Versao $versao | ConvertTo-Json -Depth 12 | ConvertFrom-Json | ConvertTo-Json -Depth 12 -Compress
        $okEsq = ($jaE -ceq $jbE); $detEsq = if ($okEsq) { '' } else { 'diverge do esquema do script: regere com Tools\Export-EsquemaConfig.ps1' }
    }
    Add-Check 'CONFIG' 'Config\config.schema.json corresponde ao esquema do script' $okEsq $detEsq
}

# ---------------------------------------------------------------------------
# BASELINE de nomes de função (necessária, não suficiente)
# ---------------------------------------------------------------------------
$nomesAtuais = @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object { $_.Name })
foreach ($bl in @(Get-ChildItem -LiteralPath (Join-Path $Raiz 'Tests') -Filter 'baseline-funcoes-v*.txt')) {
    $esperadas = @(Get-Content -LiteralPath $bl.FullName -Encoding UTF8 | Where-Object { $_ -and -not $_.StartsWith('#') } | ForEach-Object { $_.Trim() })
    # nomes que existiam como função ANINHADA também contam se existirem em qualquer nível
    $todas = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
    $faltam = @($esperadas | Where-Object { $todas -notcontains $_ })
    Add-Check 'BASELINE' ("Nenhuma função de {0} desapareceu" -f $bl.Name) ($faltam.Count -eq 0) ($faltam -join ', ')
}

# ---------------------------------------------------------------------------
# PUREZA (rc2) — modelo e renderização da tela principal não consultam o
# Windows; redesenhar a tela não chama coletores. Lista vinda do próprio
# script ($Script:FuncoesPurasTela), lida pelo parser (nada é executado).
# ---------------------------------------------------------------------------
$atribPuras = $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:FuncoesPurasTela' } | Select-Object -First 1
if ($atribPuras) {
    $puras = @($atribPuras.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value })
    Add-Check 'PUREZA' 'Lista de funções puras da tela declarada ($Script:FuncoesPurasTela)' ($puras.Count -ge 10) ("{0} função(ões)" -f $puras.Count)
    $permitidos = @($puras) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')
    foreach ($n in $puras) {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { Add-Check 'PUREZA' "$n existe" $false 'ausente'; continue }
        # rc3 — detector único (Tests\Harness.ps1): comandos, invocação dinâmica,
        # comandos qualificados por módulo, .NET estático e métodos fora das
        # listas revisadas, $Host/$ExecutionContext/estado global, tipos de
        # Registro/WMI/processo/serviço. Auxílio de revisão, não prova formal.
        $ruim = @(Get-ImpurezasFuncao -Funcao $f -Permitidos $permitidos)
        Add-Check 'PUREZA' "$n é pura (sem Windows, `$Host ou estado global)" ($ruim.Count -eq 0) (($ruim | Select-Object -First 3) -join ' | ')
    }
    $coletores = @('Start-SystemDiagnostics', 'Test-TPM', 'Test-SecureBoot', 'Get-InventarioCertificadosUEFI', 'Get-EstadoDisco', 'Get-CimInstance', 'Get-ItemProperty',
                   'Get-Tpm', 'Confirm-SecureBootUEFI', 'Get-SecureBootUEFI', 'Get-ScheduledTask', 'Get-WinEvent', 'Get-Service', 'Invoke-NativeCommand', 'Sync-SystemTime', 'Get-PreCondicoesUEFI',
                   'Get-AvaliacaoPerfis', 'Get-PrivilegioContaAD', 'Get-EvidenciaAtividadeAD', 'Read-GruposTokenAD', 'Read-PaletaConsole', 'Update-SessoesAmbiente')   # 7.5
    foreach ($n in @('Show-TelaPrincipal', 'Get-ModeloPainelAtual', 'Get-ModeloCabecalhoAtual', 'Show-DetalhesDiagnostico', 'Show-Cabecalho', 'Show-ExplicacaoOpcao')) {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { Add-Check 'PUREZA' "$n existe" $false 'ausente'; continue }
        $usa = @($f.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $coletores -contains $_ } | Select-Object -Unique)
        Add-Check 'PUREZA' "$n (redesenho) não chama coletores" ($usa.Count -eq 0) ($usa -join ', ')
    }
} else { Add-Check 'PUREZA' 'Lista de funções puras da tela declarada ($Script:FuncoesPurasTela)' $false 'ausente' }

# ---------------------------------------------------------------------------
# MÓDULO (7.6) — manifesto, módulo raiz e entrada fina coerentes; API pública
# restrita à entrada e a funções PURAS (executores destrutivos não exportados).
# ---------------------------------------------------------------------------
$modInfo = $null; try { $modInfo = Get-ModuloCodigo -Caminho $principal } catch { Add-Check 'MODULO' 'Módulo raiz legível pelo parser' $false $_.Exception.Message }
if ($modInfo) {
    $man = $null; try { $man = Import-PowerShellDataFile -LiteralPath $modInfo.Manifesto } catch { }
    Add-Check 'MODULO' 'Manifesto .psd1 legível' ($null -ne $man) $modInfo.Manifesto
    if ($man) {
        Add-Check 'MODULO' 'RootModule = ManutencaoWindows.psm1' ("$($man.RootModule)" -ceq 'ManutencaoWindows.psm1') "$($man.RootModule)"
        Add-Check 'MODULO' 'ModuleVersion = $Script:Versao' ("$($man.ModuleVersion)" -ceq "$versao") ("manifesto {0}, script {1}" -f $man.ModuleVersion, $versao)
        Add-Check 'MODULO' 'PowerShell 5.1+, edições Desktop e Core' (("$($man.PowerShellVersion)" -eq '5.1') -and (@($man.CompatiblePSEditions) -contains 'Desktop') -and (@($man.CompatiblePSEditions) -contains 'Core')) ("{0} | {1}" -f $man.PowerShellVersion, (@($man.CompatiblePSEditions) -join ','))
        $vazios = @(foreach ($k in 'CmdletsToExport', 'VariablesToExport', 'AliasesToExport') { if (@($man[$k] | Where-Object { $_ }).Count) { $k } })
        Add-Check 'MODULO' 'Nenhum cmdlet, variável ou alias exportado' ($vazios.Count -eq 0) ($vazios -join ', ')
        $expMan = @($man.FunctionsToExport | Where-Object { $_ } | Sort-Object); $expPsm = @($modInfo.Exportadas | Sort-Object)
        Add-Check 'MODULO' 'FunctionsToExport explícito (sem curinga) e igual ao Export-ModuleMember' ((@($expMan | Where-Object { $_ -match '[\*\?]' }).Count -eq 0) -and ($expMan.Count -gt 0) -and ((@($expMan) -join ',') -ceq (@($expPsm) -join ','))) ("manifesto: {0} | módulo raiz: {1}" -f ($expMan -join ','), ($expPsm -join ','))
        $defs = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
        $semDef = @($expMan | Where-Object { $defs -notcontains $_ })
        Add-Check 'MODULO' 'Toda função exportada existe no módulo; a entrada Invoke-ManutencaoWindows é exportada' (($semDef.Count -eq 0) -and ($expMan -contains 'Invoke-ManutencaoWindows')) ($semDef -join ', ')
        $purasMod = if ($atribPuras) { @($atribPuras.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value }) } else { @() }
        $naoPuras = @($expMan | Where-Object { $_ -ne 'Invoke-ManutencaoWindows' -and $purasMod -notcontains $_ })
        Add-Check 'MODULO' 'API pública = entrada + funções PURAS (executores e coletores não exportados)' ($naoPuras.Count -eq 0) ($naoPuras -join ', ')
        $naLista = @($modInfo.Nomes); $dupl = @($naLista | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
        $fl = @($man.FileList | ForEach-Object { "$_" -replace '/', '\' } | Sort-Object)
        if ($modInfo.Empacotado) {
            # 7.7 — pacote entregue: módulo EMPACOTADO (Tools\New-BundleModulo.ps1). Cada região é um arquivo de
            # origem e traz o SHA-256 dele; aqui se confere a coerência interna (a comparação com a FONTE é feita
            # pelo New-Pacote, que tem a fonte). Funções do gerador extraídas pelo parser, sem executá-lo.
            $tkB = $null; $erB = $null
            $astB = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'New-BundleModulo.ps1'), [ref]$tkB, [ref]$erB)
            foreach ($fnB in @($astB.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -in @('Get-TextoNormalizado', 'Get-Sha256Texto', 'Get-RegioesBundle') }, $true))) { . ([scriptblock]::Create($fnB.Extent.Text)) }
            $okB = $false; $detB = ''
            try {
                $reg = @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($modInfo.ModuloRaiz))))
                $hashRuim = @($reg | Where-Object { $_.Sha256Declarado -ne (Get-Sha256Texto $_.Texto) } | ForEach-Object Nome)
                $ordem = (@($reg | ForEach-Object Nome) -join '|') -eq ($naLista -join '|')
                $semPrivado = -not [IO.Directory]::Exists((Join-Path $modInfo.Diretorio 'Privado'))
                $okB = ($reg.Count -gt 0) -and ($dupl.Count -eq 0) -and ($hashRuim.Count -eq 0) -and $ordem -and $semPrivado
                $detB = "regiões: {0} | SHA-256 divergente: {1} | ordem = lista: {2} | sem pasta Privado: {3}" -f $reg.Count, ($hashRuim -join ','), $ordem, $semPrivado
            } catch { $detB = $_.Exception.Message }
            Add-Check 'MODULO' 'Módulo EMPACOTADO: uma região por arquivo de origem, na ordem declarada, cada uma com o SHA-256 que declara; sem pasta Privado' $okB $detB
            Add-Check 'MODULO' 'FileList = manifesto + módulo raiz (empacotado)' ((@($fl) -join '|') -eq 'ManutencaoWindows.psd1|ManutencaoWindows.psm1') ("FileList: {0}" -f (@($fl) -join ', '))
        } else {
            $noDisco = @(Get-ChildItem -LiteralPath (Join-Path $modInfo.Diretorio 'Privado') -File -Force | ForEach-Object { $_.Name } | Sort-Object)
            $faltaLista = @($noDisco | Where-Object { $naLista -notcontains $_ }); $faltaDisco = @($naLista | Where-Object { $noDisco -notcontains $_ })
            Add-Check 'MODULO' 'Módulo raiz carrega cada arquivo de Privado exatamente uma vez' (($dupl.Count + $faltaLista.Count + $faltaDisco.Count) -eq 0) ("duplicados: {0} | fora da lista: {1} | ausentes: {2}" -f ($dupl -join ','), ($faltaLista -join ','), ($faltaDisco -join ','))
            $esperadoFL = @(@('ManutencaoWindows.psd1', 'ManutencaoWindows.psm1') + @($naLista | ForEach-Object { "Privado\$_" }) | Sort-Object)
            Add-Check 'MODULO' 'FileList = manifesto + módulo raiz + arquivos de Privado' ((@($fl) -join '|') -eq (@($esperadoFL) -join '|')) ("FileList {0} item(ns), esperado {1}" -f $fl.Count, $esperadoFL.Count)
        }
        $tkE = $null; $erE = $null; $astEnt = [System.Management.Automation.Language.Parser]::ParseFile($principal, [ref]$tkE, [ref]$erE)
        $funcEnt = @($astEnt.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
        $importa = @($astEnt.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Import-Module' }, $true)).Count -gt 0
        Add-Check 'MODULO' 'Entrada fina: sem funções, importa o manifesto e chama Invoke-ManutencaoWindows' (($funcEnt.Count -eq 0) -and $importa -and ($astEnt.Extent.Text -match 'ManutencaoWindows\.psd1') -and ($astEnt.Extent.Text -match 'Invoke-ManutencaoWindows')) ("funções na entrada: {0}" -f $funcEnt.Count)
    }
}

# ---------------------------------------------------------------------------
# ASSINATURA (7.6) — sem nenhuma assinatura: pacote declarado NÃO assinado.
# Com qualquer assinatura: TODO o código do produto assinado e VÁLIDO pelo
# mesmo certificado, e o catálogo do pacote assinado e conferido.
# ---------------------------------------------------------------------------
$arqsAss = @(); try { $arqsAss = @(Get-ArquivosCodigo -Caminho $principal) } catch { }
$sigs = @(foreach ($a in $arqsAss) { $s = $null; try { $s = Get-AuthenticodeSignature -FilePath $a } catch { }; [pscustomobject]@{ Arquivo = (Split-Path $a -Leaf); Status = $(if ($s) { "$($s.Status)" } else { 'Erro' }); Tp = $(if ($s -and $s.SignerCertificate) { $s.SignerCertificate.Thumbprint } else { $null }) } })
$assinados = @($sigs | Where-Object { $_.Status -ne 'NotSigned' })
$catArq = Join-Path $Raiz 'ManutencaoWindows.cat'
if ($assinados.Count -eq 0 -and -not (Test-Path -LiteralPath $catArq)) {
    Add-Check 'ASSINATURA' 'Código do produto NÃO assinado (o pacote declara "Assinatura digital: NÃO")' $true ('{0} arquivo(s) de código sem assinatura' -f $sigs.Count)
} else {
    $invalidos = @($sigs | Where-Object { $_.Status -ne 'Valid' })
    $tps = @($sigs | Where-Object { $_.Tp } | ForEach-Object { $_.Tp } | Select-Object -Unique)
    Add-Check 'ASSINATURA' 'Todo o código do produto assinado e VÁLIDO, pelo mesmo certificado' (($invalidos.Count -eq 0) -and ($tps.Count -eq 1)) ((@($invalidos | ForEach-Object { '{0}={1}' -f $_.Arquivo, $_.Status }) -join ', '))
    $okCat = $false; $detCat = 'catálogo ausente'
    if (Test-Path -LiteralPath $catArq) {
        try {
            $sc = Get-AuthenticodeSignature -FilePath $catArq
            $vc = Test-FileCatalog -Path $Raiz -CatalogFilePath $catArq -FilesToSkip @('ManutencaoWindows.cat')
            $okCat = ("$($sc.Status)" -eq 'Valid') -and ("$vc" -eq 'Valid'); $detCat = ('assinatura do catálogo {0}; conteúdo {1}' -f $sc.Status, $vc)
        } catch { $detCat = $_.Exception.Message }
    }
    Add-Check 'ASSINATURA' 'Catálogo ManutencaoWindows.cat assinado e conferido (pacote inteiro)' $okCat $detCat
}

# ---------------------------------------------------------------------------
# PONTOS DE MUTAÇÃO (inventário revisado)
# ---------------------------------------------------------------------------
$inv = Get-InventarioMutacao -Ast $ast
if ($GerarInventario) {
    $inv.GetEnumerator() | Sort-Object Name | ForEach-Object { '{0} x{1}' -f $_.Name, $_.Value }
    exit 0
}
$arqRev = Join-Path $Raiz 'Tools\pontos-de-mutacao.json'
if (Test-Path -LiteralPath $arqRev) {
    $rev = [IO.File]::ReadAllText($arqRev) | ConvertFrom-Json
    $revisados = @{}
    foreach ($p in @($rev.Pontos)) { $revisados["$($p.Funcao)|$($p.Comando)"] = $p }
    $novos = @($inv.Keys | Where-Object { -not $revisados.ContainsKey($_) } | Sort-Object)
    $sumidos = @($revisados.Keys | Where-Object { -not $inv.ContainsKey($_) } | Sort-Object)
    Add-Check 'MUTACAO' 'Nenhum ponto de mutação novo sem revisão' ($novos.Count -eq 0) ($novos -join '; ')
    Add-Check 'MUTACAO' 'Inventário revisado sem pontos obsoletos' ($sumidos.Count -eq 0) ($sumidos -join '; ')
} else { Add-Check 'MUTACAO' 'Tools\pontos-de-mutacao.json existe' $false 'ausente' }

# ---------------------------------------------------------------------------
# RESULTADOS (rc4) — validação semântica dos relatórios JSON, independente do
# manifesto. Regras e categorias em Tools\Test-RelatorioSuite.ps1 (fonte única,
# também usada pelo New-Pacote e pelos testes).
# ---------------------------------------------------------------------------
if ($VerificarResultados) {
    # rc5 — validador da PRÓPRIA ferramenta (como o harness acima): com -Raiz
    # apontando para outro pacote, a rc4 carregava o validador DO PACOTE
    # verificado, que poderia ser uma cópia permissiva.
    . (Join-Path $PSScriptRoot 'Test-RelatorioSuite.ps1')
    $dirRes = Join-Path $Raiz 'Tests\Resultados'
    $hashAtual = Get-HashCodigo -Caminho $principal   # 7.6 — hash do CÓDIGO (entrada + módulo)
    $hashBat = (Get-FileHash -LiteralPath $bat -Algorithm SHA256).Hash
    # rc6 — o contrato versionado DO PACOTE verificado (conferido abaixo, no
    # grupo CONTRATO, contra o SHA-256 das suítes e os IDs literais do código).
    $objContrato = $null
    try { $objContrato = Read-ContratoSuites -Caminho (Join-Path $Raiz 'Tests\contrato-suites.json') } catch { }
    foreach ($x in (Test-PastaResultados -Diretorio $dirRes -HashScript $hashAtual -HashLauncher $hashBat -Contrato $objContrato)) {
        Add-Check 'RESULTADOS' ('{0} ({1})' -f $x.Arquivo, $x.Categoria) (@($x.Problemas).Count -eq 0) (@($x.Problemas) -join ' | ')
    }

    # -----------------------------------------------------------------------
    # CONTRATO (rc6) — o contrato de casos precisa corresponder ao CÓDIGO das
    # suítes: SHA-256 de cada arquivo e todos os IDs/nomes LITERAIS de
    # Test-Caso presentes. Assim um contrato gerado a partir de uma execução
    # reduzida (ou uma suíte alterada sem atualizar o contrato) reprova, sem
    # depender do que os próprios JSON declaram.
    # -----------------------------------------------------------------------
    $arqC = Join-Path $Raiz 'Tests\contrato-suites.json'
    Add-Check 'CONTRATO' 'Tests\contrato-suites.json existe e é legível' ($null -ne $objContrato) $arqC
    if ($objContrato) {
        Add-Check 'CONTRATO' 'Versão do contrato = $Script:Versao' ("$($objContrato.Versao)" -ceq "$versao") ("contrato {0}, pacote {1}" -f $objContrato.Versao, $versao)
        $nomesGate = @((Get-SuitesGate).Values)
        $extra = @($objContrato.Suites | Where-Object { $nomesGate -cnotcontains "$($_.Suite)" } | ForEach-Object { "$($_.Suite)" })
        Add-Check 'CONTRATO' 'Contrato sem suítes fora do gate' ($extra.Count -eq 0) ($extra -join ', ')
        foreach ($arqS in (Get-SuitesGate).Keys) {
            $nomeS = (Get-SuitesGate)[$arqS]
            $ent = @($objContrato.Suites | Where-Object { "$($_.Suite)" -ceq $nomeS }) | Select-Object -First 1
            if (-not $ent) { Add-Check 'CONTRATO' "$nomeS tem entrada no contrato" $false 'ausente'; continue }
            # 7.7 — suíte em Pester: runner + .Tests.ps1 (Get-ArquivosSuite / Get-HashSuite, Tools\Test-RelatorioSuite.ps1)
            $hS = Get-HashSuite -Raiz $Raiz -Arquivo $arqS; if (-not $hS) { $hS = '' }
            Add-Check 'CONTRATO' "$nomeS : SHA-256 do arquivo da suíte = contrato" ($hS -and ($hS -eq "$($ent.ArquivoSha256)")) ("arquivo {0} | contrato {1}" -f $hS, $ent.ArquivoSha256)
            $casosC = @($ent.Casos | ForEach-Object { "$_" })
            $dupC = @($casosC | Group-Object -CaseSensitive | Where-Object Count -gt 1 | ForEach-Object Name)
            Add-Check 'CONTRATO' "$nomeS : contrato com casos e sem duplicatas" (($casosC.Count -gt 0) -and ($dupC.Count -eq 0)) ("{0} caso(s); duplicados: {1}" -f $casosC.Count, ($dupC -join ', '))
            if ($hS) {
                $literais = New-Object System.Collections.ArrayList
                foreach ($caminhoS in @(Get-ArquivosSuite -Raiz $Raiz -Arquivo $arqS)) {
                $tkS = $null; $erS = $null
                $astS = [System.Management.Automation.Language.Parser]::ParseFile($caminhoS, [ref]$tkS, [ref]$erS)
                foreach ($cmd in $astS.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Test-Caso' }, $true)) {
                    $el = @($cmd.CommandElements); $id = $null; $temId = $false; $nome = $null; $pular = $false
                    for ($i = 1; $i -lt $el.Count; $i++) {
                        $x = $el[$i]
                        if ($x -is [System.Management.Automation.Language.CommandParameterAst]) {
                            if ($x.ParameterName -in @('Id', 'Tipo', 'Nome', 'Bloco')) {
                                $v = if ($x.Argument) { $x.Argument } elseif ($i + 1 -lt $el.Count) { $i++; $el[$i] } else { $null }
                                if ($x.ParameterName -eq 'Id') { $temId = $true; if ($v -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $id = $v.Value } else { $pular = $true } }
                                if ($x.ParameterName -eq 'Nome') { if ($v -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $nome = $v.Value } else { $nome = '' } }
                            }
                            continue
                        }
                        if ($null -eq $nome) {
                            if ($x -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $nome = $x.Value }
                            elseif ($x -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -and $x.NestedExpressions.Count -eq 0) { $nome = $x.Value }
                            else { $nome = '' }
                        }
                    }
                    if ($pular) { continue }
                    if ($temId -and $id) { [void]$literais.Add($id) }
                    elseif (-not $temId -and $nome) { [void]$literais.Add('nome:' + $nome) }
                }
                }
                $faltamL = @($literais | Where-Object { $casosC -cnotcontains $_ } | Select-Object -Unique)
                Add-Check 'CONTRATO' ("{0} : {1} caso(s) literal(is) do código presentes no contrato" -f $nomeS, $literais.Count) ($faltamL.Count -eq 0) (($faltamL | Select-Object -First 5) -join ', ')
            }
        }
    }
}
# ---------------------------------------------------------------------------
# MANIFESTO
# ---------------------------------------------------------------------------
if ($VerificarManifesto) {
    $man = Join-Path $Raiz 'SHA256SUMS.txt'
    if (-not (Test-Path -LiteralPath $man)) { Add-Check 'MANIFESTO' 'SHA256SUMS.txt existe' $false 'ausente' }
    else {
        $linhas = @(Get-Content -LiteralPath $man -Encoding UTF8 | Where-Object { $_ -match '^[0-9A-F]{64}\s+\./' })
        $listados = @{}
        foreach ($l in $linhas) {
            $h = $l.Substring(0, 64); $rel = ($l.Substring(64).Trim()) -replace '^\./', ''
            $listados[$rel.ToLowerInvariant()] = $true
            $arq = Join-Path $Raiz ($rel -replace '/', '\')
            $ok = (Test-Path -LiteralPath $arq) -and ((Get-FileHash -LiteralPath $arq -Algorithm SHA256).Hash -eq $h)
            Add-Check 'MANIFESTO' "hash confere: $rel" $ok ''
        }
        foreach ($f in @(Get-ChildItem -LiteralPath $Raiz -Recurse -File -Force | Where-Object { $_.FullName -ne $man -and $_.Name -ne 'ManutencaoWindows.cat' })) {   # 7.6 — o catálogo é gerado depois do manifesto (grupo ASSINATURA)   # rc5 — -Force: arquivo OCULTO acrescentado ao pacote também reprova
            $rel = ($f.FullName.Substring($Raiz.Length + 1) -replace '\\', '/')
            Add-Check 'MANIFESTO' "arquivo listado no manifesto: $rel" ($listados.ContainsKey($rel.ToLowerInvariant())) ''
        }
    }
}

# ---------------------------------------------------------------------------
$falhas = @($Script:Checks | Where-Object { $_.Resultado -eq 'FAIL' })
$porGrupo = $Script:Checks | Group-Object Grupo | ForEach-Object { '{0}: {1}/{2}' -f $_.Name, @($_.Group | Where-Object Resultado -eq 'PASS').Count, $_.Count }
Write-Host ''
Write-Host ('VALIDAÇÃO DO PACOTE {0}: {1} verificação(ões), {2} falha(s) | {3}' -f $versao, $Script:Checks.Count, $falhas.Count, ($porGrupo -join ' | ')) -ForegroundColor $(if ($falhas.Count -eq 0) { 'Green' } else { 'Red' })
if ($ArquivoResultado) {
    [ordered]@{ Pacote = $Raiz; Versao = $versao; PowerShell = "$($PSVersionTable.PSVersion)"; Verificacoes = @($Script:Checks); Falhas = $falhas.Count } |
        ConvertTo-Json -Depth 4 | Microsoft.PowerShell.Management\Set-Content -LiteralPath $ArquivoResultado -Encoding UTF8
}
if ($falhas.Count -gt 0) { exit 1 }
exit 0
