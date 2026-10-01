#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da rc7: tela principal refeita conforme a proposta visual
    (Proposta-painel-principal.svg) e correções da revalidação dos pedidos
    anteriores. Portátil: somente funções puras, mocks e dados FICTÍCIOS.

.DESCRIPTION
    Grupos:
      Y1  tela conforme a proposta: título e "v<versão> • Interface técnica" na
          1ª linha; "Windows | computador | privilégio" na 2ª; separadores
          discretos; "Segurança do sistema" com a consulta à direita; itens
          "TPM 2.0 / Pronto para uso"; dica da opção 7; rótulos do menu; cores
          (ciano só em títulos e na ação de consulta 7; notas inteiras na cor do
          estado); "0 Sair" alinhado com o 9; rodapé do log; prompt em ciano;
          privilégio nunca omitido (compacto, mínimo); rótulo crítico
          "próximo início" inteiro em janela estreita;
      Y2  revalidação: msDS-isRODC (atributo construído) pedido explicitamente;
          modo silencioso sem cabeçalho nem separadores; telas secundárias com o
          mesmo cabeçalho.
    Tipos: Reproducao (falha na 7.4.0-rc6), Regressao (contrato novo da rc7),
    Positivo (guarda), Contrato (estrutura verificada pelo parser).

.EXAMPLE
    .\Invoke-TestesRevisaoRc7.ps1
    .\Invoke-TestesRevisaoRc7.ps1 -ScriptPath <rc6>\Manutencao-Windows.ps1
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('Y1', 'Y2'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'RevisaoRc7'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('Y1', 'Y2') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwrc7'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }

$Script:Fx = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:Fx[$f.Nome] = $f }
function Reset-Cenario { Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear() }
function Get-Tela { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm, [switch]$SomenteMenu, [string]$Mensagem)
    Set-EstadoFixtura -Fixtura $Script:Fx[$Nome]
    if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    $menu = Get-ModeloMenuTecnico -Administrador ([bool]$Script:Ambiente.Administrador) -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao ([bool]$Script:Estado.Simulacao) `
                                  -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') `
                                  -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $L -Altura $A -Mensagem $Mensagem -SomenteMenu:$SomenteMenu }
function Get-Txt { param($Tela) @(@($Tela.Linhas) | ForEach-Object { Get-TextoLinhaTela $_ }) }
function Get-Junto { param([string[]]$Txt) (($Txt | ForEach-Object { $_.Trim() }) -join ' ') -replace '\s+', ' ' }
function Get-Segmento { param($Tela, [string]$Regex) foreach ($l in @($Tela.Linhas)) { foreach ($s in @($l)) { if ($s -and "$($s.T)" -match $Regex) { return $s } } }; return $null }
$SEP = [string][char]0x2500

# =============================================================================
if (Test-Grupo 'Y1') {
Write-Host ''; Write-Host '=== Y1 — TELA CONFORME A PROPOSTA VISUAL ===' -ForegroundColor Cyan

Test-Caso -Id 'Y1.1' -Tipo Reproducao 'Linha 1: título (ciano) à esquerda e "v<versão> • Interface técnica" alinhado à margem direita' {
    Reset-Cenario
    $ok = $true
    foreach ($L in 80, 100, 120) {
        $t = Get-Tela 'TodosConformes' $L 40; $l1 = (Get-Txt $t)[0]
        # 7.5 — título pedido: "Manutenção Windows 7.5" (versão curta); a completa continua à direita
        $esp = 'v{0} • Interface técnica' -f $Script:Versao
        $curta = if ($Script:Versao -match '^(\d+)\.(\d+)') { '{0}.{1}' -f $Matches[1], $Matches[2] } else { $Script:Versao }
        if (-not ($l1 -match ('^ Manutenção Windows ' + [regex]::Escape($curta) + '\s{2,}' + [regex]::Escape($esp) + '$')) -or $l1.Length -ne ($L - 1)) { $ok = $false; Write-Host "      $L : [$l1]" -ForegroundColor Yellow }
        $s = Get-Segmento $t ('^Manutenção Windows ' + [regex]::Escape($curta) + '$')
        if (-not $s -or $s.C -ne 'Cyan') { $ok = $false }
    }
    $ok }
Test-Caso -Id 'Y1.2' -Tipo Reproducao 'Linha 2: "Windows 11 | PC-EXEMPLO | Administrador"; sem elevação => "Sem elevação" em amarelo; identidade SEM repetir o privilégio' {
    Reset-Cenario
    $a = Get-Tela 'ExecucaoOutraConta' 120 40; $ta = Get-Txt $a
    $b = Get-Tela 'AcessoNegado' 120 40; $tb = Get-Txt $b
    $sb = Get-Segmento $b '^Sem elevação$'
    # rc8 (pedido do solicitante): IP da máquina entre o computador e o privilégio
    ($ta[1] -eq ' Windows 11 | PC-EXEMPLO | IP 192.168.0.10 | Administrador') -and ($ta[2] -eq ' Usuário da sessão: EMPRESA\maria') -and ($ta[3] -eq ' Executando como: EMPRESA\suporte.admin') -and
    ($tb[1] -eq ' Windows 11 | PC-EXEMPLO | IP 192.168.0.10 | Sem elevação') -and ($sb -and $sb.C -eq 'Yellow') }
Test-Caso -Id 'Y1.3' -Tipo Reproducao 'Separadores discretos: 3 linhas "─" (cabeçalho | segurança | menu | rodapé), cor apagada, largura útil; nenhuma na tela compacta' {
    Reset-Cenario
    $t = Get-Tela 'ExecucaoOutraConta' 120 40; $x = Get-Txt $t
    $seps = @(for ($k = 0; $k -lt $x.Count; $k++) { if ($x[$k] -match ('^ ' + $SEP + '+$')) { $k } })
    $segSep = Get-Segmento $t ('^' + $SEP + '+$')
    $iSeg = [Array]::FindIndex([string[]]$x, [Predicate[string]]{ param($s) $s -match '^ Segurança do sistema' })
    $iMenu = [Array]::FindIndex([string[]]$x, [Predicate[string]]{ param($s) $s -match '^ Manutenção e diagnóstico' })
    $iLog = [Array]::FindIndex([string[]]$x, [Predicate[string]]{ param($s) $s -match '^ Log: ' })
    $c = Get-Txt (Get-Tela 'ExecucaoOutraConta' 80 25)
    ($seps.Count -eq 3) -and ($seps[0] -eq $iSeg - 1) -and ($seps[1] -eq $iMenu - 1) -and ($seps[2] -eq $iLog - 1) -and ($x[$seps[0]].Length -eq 119) -and
    ($segSep.C -eq 'DarkGray') -and (@($c | Where-Object { $_ -match $SEP }).Count -eq 0) }
Test-Caso -Id 'Y1.4' -Tipo Reproducao 'Painel: "Segurança do sistema" à esquerda e "Última consulta: HH:mm • há N min; válida até HH:mm" terminando na margem direita' {
    Reset-Cenario
    $ok = $true
    foreach ($larg in 80, 100, 120) {   # (nomes distintos: $l e $L seriam a mesma variável)
        $x = Get-Txt (Get-Tela 'TodosConformes' $larg 40)
        $linha = @($x | Where-Object { $_ -match '^ Segurança do sistema' })[0]
        if (-not ($linha -match '^ Segurança do sistema\s{2,}Última consulta: \d\d:\d\d • há 3 min; válida até \d\d:\d\d$') -or $linha.Length -ne ($larg - 1)) { $ok = $false; Write-Host "      $larg : [$linha]" -ForegroundColor Yellow }
    }
    $ant = Get-Junto (Get-Txt (Get-Tela 'CacheAntigo' 120 40))
    $ok -and ($ant -match 'Consulta ANTIGA: \d\d/\d\d \d\d:\d\d') }
Test-Caso -Id 'Y1.5' -Tipo Reproducao 'Itens do painel como na proposta: "[OK] TPM 2.0 Pronto para uso", "Secure Boot Ativado", "[PENDENTE] Certificados UEFI Aguardando reinício"; dica "7: nova consulta e detalhes..."' {
    Reset-Cenario
    $x = Get-Txt (Get-Tela 'UefiAguardandoReinicio' 120 40)
    (@($x | Where-Object { $_ -match '^ \[OK\]\s+TPM 2\.0\s{2,}Pronto para uso$' }).Count -eq 1) -and (@($x | Where-Object { $_ -match '^ \[OK\]\s+Secure Boot\s{2,}Ativado$' }).Count -eq 1) -and
    (@($x | Where-Object { $_ -match '^ \[PENDENTE\]\s+Certificados UEFI\s{2,}Aguardando reinício$' }).Count -eq 1) -and
    (@($x | Where-Object { $_ -eq ' 7: nova consulta e detalhes. Nenhuma atualização é iniciada pelo painel.' }).Count -eq 1) }
Test-Caso -Id 'Y1.6' -Tipo Reproducao 'Rótulos do menu da proposta (0–14), com a 13 descrevendo a política AD da rc6' {
    Reset-Cenario
    $m = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false -AutorizacaoManual ([pscustomobject]@{ Autorizado = $false }) -AutorizacaoAD ([pscustomobject]@{ Autorizado = $false; Motivos = @('[TRAVA] trava global ativa (ExcluirContasLocais=false) — nenhuma exclusão em nenhuma política') })
    $r = @{}; foreach ($g in $m.Grupos) { foreach ($i in $g.Itens) { $r["$($i.Numero)"] = "$($i.Texto)" } }
    # 7.5 — 5 = submenu das políticas de perfis; 13 = atalho legado da regra AD >9 meses
    $esp = [ordered]@{ '1' = 'Manutenção rápida'; '2' = 'Manutenção completa — sem exclusão'; '3' = 'Limpar temporários'; '4' = 'Limpar navegadores'; '5' = 'Perfis inativos — políticas'
                       '6' = 'Auditoria do sistema'; '7' = 'Atualizar diagnóstico / detalhes'; '8' = 'Sincronizar data e hora'; '9' = 'Simular operação'; '10' = 'Configurações'
                       '11' = 'Verificar e reparar o Windows'; '12' = 'Atualizar certificados UEFI'; '13' = 'AD >9 meses — avaliar/remover'; '14' = 'Agendar reparo no próximo início'; '0' = 'Sair' }
    $dif = @($esp.Keys | Where-Object { $r[$_] -cne $esp[$_] })
    if ($dif.Count) { Write-Host ("      diferentes: {0}" -f (($dif | ForEach-Object { "$_='$($r[$_])'" }) -join '; ')) -ForegroundColor Yellow }
    ($dif.Count -eq 0) -and (@($m.Grupos | ForEach-Object Titulo) -join '|') -ceq 'Manutenção e diagnóstico|Configuração e operações avançadas' }
Test-Caso -Id 'Y1.7' -Tipo Reproducao 'Cores do menu: números e rótulos na cor de leitura; só a 7 (consulta) em ciano; notas INTEIRAS na cor do estado, sob o item, com inicial maiúscula' {
    Reset-Cenario
    $t = Get-Tela 'TodosConformes' 120 40; $x = Get-Txt $t
    $n7 = Get-Segmento $t '^ 7$'; $l7 = Get-Segmento $t '^Atualizar diagnóstico / detalhes$'; $n1 = Get-Segmento $t '^ 1$'; $l1 = Get-Segmento $t '^Manutenção rápida$'
    $i12 = [Array]::FindIndex([string[]]$x, [Predicate[string]]{ param($s) $s -match '12  Atualizar certificados UEFI$' })
    $i13 = [Array]::FindIndex([string[]]$x, [Predicate[string]]{ param($s) $s -match '13  AD >9 meses — avaliar/remover$' })   # 7.5: rótulo do atalho
    $col = $x[$i12].IndexOf('Atualizar certificados UEFI')
    $nota12 = $x[$i12 + 1]; $nota13 = $x[$i13 + 1]
    $segNota = Get-Segmento $t '^ ?Desativado na configuração$'
    ($n7.C -eq 'Cyan') -and ($l7.C -eq 'Cyan') -and ($n1.C -eq 'Padrao') -and ($l1.C -eq 'Padrao') -and
    ($nota12.IndexOf('[BLOQUEADO] Desativado na configuração') -eq $col) -and ($nota13.IndexOf('[BLOQUEADO] Só avalia') -eq $col) -and ($segNota.C -eq 'Yellow') }   # 7.5: "Só avalia" primeiro
Test-Caso -Id 'Y1.8' -Tipo Reproducao 'Duas colunas: "0 Sair" na mesma linha da última opção da coluna esquerda (9), como na proposta' {
    Reset-Cenario
    $ok = $true
    foreach ($d in @(@(100, 30), @(120, 40))) {
        $x = Get-Txt (Get-Tela 'ExecucaoOutraConta' $d[0] $d[1])
        if (@($x | Where-Object { $_ -match '^\s+9  Simular operação\s+0  Sair$' }).Count -ne 1) { $ok = $false; Write-Host ("      {0}x{1}" -f $d[0], $d[1]) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'Y1.9' -Tipo Reproducao 'Rodapé: "Log: <nome> • caminho completo nos detalhes" (sem o caminho completo)' {
    Reset-Cenario
    $x = Get-Txt (Get-Tela 'TodosConformes' 120 40)
    (@($x | Where-Object { $_ -eq (' Log: {0} • caminho completo nos detalhes' -f [IO.Path]::GetFileName($Script:FixturaLog)) }).Count -eq 1) -and
    (@($x | Where-Object { $_ -match [regex]::Escape($Script:FixturaLog) }).Count -eq 0) }
Test-Caso -Id 'Y1.10' -Tipo Reproducao 'Prompt do menu em ciano, na margem das demais linhas: " Escolha uma opção: "' {
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:Fx['TodosConformes']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ("Read-Host:{0}" -f $Prompt); '0' }
    # NO_COLOR (no-color.org) remove TODA cor por projeto; o caso verifica a cor, então a isola
    $noColor = $env:NO_COLOR; $env:NO_COLOR = $null
    $Script:Silencioso = $false
    $reg = @()
    try { $reg = @(& { Show-MenuTecnico } 6>&1) } finally { $Script:Silencioso = $true; $env:NO_COLOR = $noColor }
    $p = @($reg | Where-Object { $_ -is [System.Management.Automation.InformationRecord] -and $_.MessageData -is [System.Management.Automation.HostInformationMessage] -and "$($_.MessageData.Message)" -eq ' Escolha uma opção: ' })
    $ok = ($p.Count -eq 1) -and ("$($p[0].MessageData.ForegroundColor)" -eq 'Cyan') -and ($p[0].MessageData.NoNewLine -eq $true) -and ((Get-Chamadas 'Read-Host:') -eq 1)
    if (-not $ok) { Write-Host ("      registros: {0} | prompt: {1} | cor: {2} | nonl: {3} | read: {4} | ultimos: {5}" -f $reg.Count, $p.Count, $(if ($p.Count) { $p[0].MessageData.ForegroundColor }), $(if ($p.Count) { $p[0].MessageData.NoNewLine }), (Get-Chamadas 'Read-Host*'), (($reg | Select-Object -Last 3 | ForEach-Object { "[$_]" }) -join ' ')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'Y1.11' -Tipo Regressao 'Privilégio nunca omitido: nível compacto máximo (título/computador numa linha) e layout mínimo (30 colunas) mostram "Administrador"/"Sem elevação"' {
    Reset-Cenario
    $a = Get-Tela 'ModoSimulacao' 80 12 -SemAdm; $ja = Get-Junto (Get-Txt $a)
    $b = Get-Tela 'TodosConformes' 30 40; $jb = Get-Junto (Get-Txt $b)
    ($a.Nivel -eq 7) -and ($ja -match 'Sem elevação') -and ($b.Layout -eq 'Minima') -and ($jb -match 'Administrador') }
Test-Caso -Id 'Y1.12' -Tipo Regressao 'Janela estreita (25 colunas, sem elevação): "próximo início" inteiro na mesma linha, com [ADM] em linha própria' {
    Reset-Cenario
    $x = Get-Txt (Get-Tela 'TodosConformes' 25 40 -SemAdm)
    (@($x | Where-Object { $_ -match 'próximo início' }).Count -eq 1) -and (@($x | Where-Object { (Get-LarguraExibicao $_) -gt 24 }).Count -eq 0) }
Test-Caso -Id 'Y1.13' -Tipo Positivo 'Tela da proposta a 120x40 (dados fictícios): mesma ordem de blocos, sem passar da largura e com todas as opções' {
    Reset-Cenario
    $x = Get-Txt (Get-Tela 'UefiAguardandoReinicio' 120 40)
    $ordem = @('^ Manutenção Windows \d+\.\d+ .*Interface técnica$',   # 7.5: título "Manutenção Windows 7.5" '^ Windows 11 \| PC-EXEMPLO \| IP 192\.168\.0\.10 \| Administrador$', ('^ ' + $SEP), '^ Segurança do sistema .*Última consulta:', '^ \[OK\]\s+TPM 2\.0', '^ \[OK\]\s+Secure Boot',
               '^ \[PENDENTE\]\s+Certificados UEFI', '^ 7: nova consulta', ('^ ' + $SEP), '^ Manutenção e diagnóstico\s+Configuração e operações avançadas$', '^\s+1  Manutenção rápida\s+10  Configurações$',
               '^\s+9  Simular operação\s+0  Sair$', ('^ ' + $SEP), '^ Log: ')
    $pos = -1; $ok = $true
    foreach ($re in $ordem) { $k = -1; for ($i = $pos + 1; $i -lt $x.Count; $i++) { if ($x[$i] -match $re) { $k = $i; break } }; if ($k -lt 0) { $ok = $false; Write-Host "      fora de ordem/ausente: $re" -ForegroundColor Yellow; break }; $pos = $k }
    $ok -and (@($x | Where-Object { (Get-LarguraExibicao $_) -gt 119 }).Count -eq 0) -and (@(0..14 | Where-Object { ([regex]::Matches(($x -join "`n"), ('(?<!\d){0}  \S' -f $_))).Count -ne 1 }).Count -eq 0) }
}

# =============================================================================
if (Test-Grupo 'Y2') {
Write-Host ''; Write-Host '=== Y2 — REVALIDAÇÃO DOS PEDIDOS ANTERIORES ===' -ForegroundColor Cyan
Test-Caso -Id 'Y2.1' -Tipo Reproducao 'Parser: msDS-isRODC (atributo CONSTRUÍDO) é pedido com RefreshCache antes da leitura — sem isso a marcação de RODC do relatório vinha sempre vazia' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $f = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-TopologiaDominioAD' }, $true)
    $txt = if ($f) { $f.Extent.Text } else { '' }
    ($txt -match "RefreshCache\(\[string\[\]\]@\('msDS-isRODC'\)\)") -and ($txt.IndexOf('RefreshCache') -lt $txt.IndexOf("Properties['msDS-isRODC']")) }
Test-Caso -Id 'Y2.2' -Tipo Positivo 'Modo silencioso inalterado: só o menu (sem cabeçalho, painel, separadores nem rodapé do log)' {
    Reset-Cenario
    $x = Get-Txt (Get-Tela 'ExecucaoOutraConta' 100 40 -SomenteMenu); $j = $x -join ' '
    ($j -notmatch 'Manutenção Windows|Usuário|Executando|Segurança|Log:') -and ($j -notmatch $SEP) -and ($j -match '13\s+AD >9 meses') -and ($j -match '0  Sair') }   # 7.5: título e rótulo 13 novos
Test-Caso -Id 'Y2.3' -Tipo Regressao 'Telas secundárias (configurações, menu doméstico) usam o mesmo cabeçalho: "Interface técnica/doméstica" e o privilégio na 2ª linha' {
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:Fx['TodosConformes']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } }
    $Script:Silencioso = $false
    $o = @()
    try { $o = @(& { Show-Cabecalho } 6>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.InformationRecord]) { "$($_.MessageData)" } else { "$_" } }) } finally { $Script:Silencioso = $true }
    $j = ($o -join '') -replace '\s+', ' '
    $Interface = 'Domestico'
    $d = Get-Junto (@(& { $l = New-Object System.Collections.ArrayList; Add-LinhasCabecalho -Destino $l -Modelo (Get-ModeloCabecalhoAtual) -Largura 100; $l } | ForEach-Object { Get-TextoLinhaTela $_ }))
    $Interface = 'Tecnico'
    ($j -match 'Interface técnica') -and ($j -match 'Windows 11 \| PC-EXEMPLO \| IP 192\.168\.0\.10 \| Administrador') -and ($d -match 'Interface doméstica') }
Test-Caso -Id 'Y2.4' -Tipo Contrato 'Parser: o separador é função PURA declarada (Add-LinhaSeparadora em $Script:FuncoesPurasTela) e não usa ANSI' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $f = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Add-LinhaSeparadora' }, $true)
    $ok = [bool]$f -and (@($Script:FuncoesPurasTela) -contains 'Add-LinhaSeparadora')
    if ($ok) { $ok = (@(Get-ImpurezasFuncao -Funcao $f -Permitidos (@($Script:FuncoesPurasTela) + @('ForEach-Object', 'Where-Object'))).Count -eq 0) -and ($f.Extent.Text -notmatch '\[char\]27|\\e\[|`e') }
    $ok }
Test-Caso -Id 'Y2.5' -Tipo Reproducao 'Sonda do QA da rc5 ("suíte reduzida"): relatório com 1 PASS e contadores coerentes, validado em modo gate SEM contrato => reprovado; com dispensa explícita (-SemContrato) só o esquema é checado' {
    $val = Join-Path (Split-Path -Parent $ScriptPath) 'Tools\Test-RelatorioSuite.ps1'
    if (-not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $val)) { return $false }
    . $val
    $o = [ordered]@{ Suite = 'RevisaoRc5'; Script = 'Manutencao-Windows.ps1'; ScriptSha256 = ('A' * 64); DataUtc = '2026-09-27T12:00:00.0000000Z'; SO = 'Microsoft Windows NT 10.0.26100.0'
                     Importacao = 'DotSource'; PowerShell = '7.6.6'; Edicao = 'Core'; Passou = 1; Falhou = 0; Total = 1
                     Execucao = [ordered]@{ Completa = $true; GruposDisponiveis = @(); GruposSolicitados = @() }
                     Casos = @([ordered]@{ Suite = 'RevisaoRc5'; Id = 'V1.1'; Tipo = 'Reproducao'; Nome = 'caso'; Resultado = 'PASS'; Detalhe = '' }) }
    $rel = (ConvertTo-Json -InputObject $o -Depth 6) | ConvertFrom-Json
    $args1 = @{ Relatorio = $rel; SuiteEsperada = 'RevisaoRc5'; EdicaoEsperada = 'ps7'; ScriptEsperado = 'Manutencao-Windows.ps1'; HashEsperado = ('A' * 64); ExigirSemFalhas = $true }
    $semContr = @(Test-RelatorioSuite @args1)
    $temDispensa = (Get-Command Test-RelatorioSuite).Parameters.ContainsKey('SemContrato')
    $dispensa = if ($temDispensa) { $args1.SemContrato = $true; @(Test-RelatorioSuite @args1) } else { @('sem dispensa') }
    (($semContr -join ' ') -match 'sem contrato de casos') -and ($dispensa.Count -eq 0) }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
