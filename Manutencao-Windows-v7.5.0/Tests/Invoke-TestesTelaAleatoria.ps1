#Requires -Version 5.1
<#
.SYNOPSIS
    Testes ALEATÓRIOS reprodutíveis da tela principal (semente fixa): muitas
    combinações de largura, altura, cenário fictício e estado extremo.

.DESCRIPTION
    Complementa Invoke-TestesPainel.ps1 (casos fixos). Para cada combinação
    sorteada — cenário de Tests\Fixturas-Painel.ps1; largura 40–200; altura
    10–60; nome de computador com 15 caracteres; sessão com/sem elevação;
    configuração degradada; política 365 liberada; simulação; UEFI
    habilitada/desabilitada; mensagem de opção inválida — a tela principal e
    a tela de detalhes são renderizadas e os invariantes conferidos:
      T1 nenhuma linha passa de largura-1 (detalhes: exceto o caminho do log,
         que fica numa linha própria para poder ser copiado inteiro);
      T2 cada opção 0–14 aparece exatamente uma vez;
      T3 ">9 meses" (opção 13, rc6) e "próximo início" (opção 14, rc7) inteiros; "[BLOQUEADO]" com a política AD desligada
         desligada;
      T4 com largura >= 80 e altura >= 24, a tela cabe com o prompt;
      T5 mensagem de opção inválida, legenda [ADM], [SIMULADO] e aviso de
         configuração degradada nunca somem;
      T6 nenhuma exceção.
      T7 (rc3) aviso de janela baixa coerente: sem aviso, a tela cabe com o
         prompt; com aviso ("Janela com N linhas"), Excede = $true;
      T8 (rc3) abaixo de 40 colunas o layout é 'Minima' com aviso de janela
         estreita;
      T9 (rc4) a identidade (sessão/execução ou "não disponível"/"Não
         identificado") e o privilégio nunca somem, em nenhum nível de
         compactação nem no layout mínimo.
    Tudo sob a sandbox de Tests\Harness.ps1: nenhuma consulta ao Windows.
    As sementes usadas ficam no resultado (JSON); uma falha é reproduzível
    com elas. As COMBINAÇÕES não são testes unitários independentes: cada
    critério T1–T8 é UM caso por semente, avaliado sobre todas as combinações.

.EXAMPLE
    .\Invoke-TestesTelaAleatoria.ps1 -Sementes 7,11 -Quantidade 1000
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    # rc3: 26092027 (semente do relatório de QA da rc2) + uma semente nova.
    [int[]]$Sementes = @(26092027, 20261003),
    [int]$Quantidade = 800,
    [string]$ArquivoResultado,
    [switch]$Detalhado
)
$Sementes = @($Sementes | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ } | ForEach-Object { [int]$_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'TelaAleatoria'; $Script:H.Detalhado = [bool]$Detalhado
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwaleat'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
Write-Host ("Script: {0} | sementes {1} | {2} combinações por semente | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), ($Sementes -join ', '), $Quantidade, $PSVersionTable.PSVersion) -ForegroundColor Gray

$renderOk = [bool](Get-Command -Name 'Format-TelaPrincipal' -CommandType Function -ErrorAction SilentlyContinue)
$nomes = [ordered]@{ T1 = 'nenhuma linha passa da largura (tela principal e detalhes)'; T2 = 'opções 0–14 exatamente uma vez'
                     T3 = 'rótulos críticos inteiros (>9 meses, próximo início, [BLOQUEADO])'; T4 = 'tela + prompt cabem (>= 80x24)'
                     T5 = 'mensagem, legenda [ADM], [SIMULADO] e aviso de configuração nunca somem'; T6 = 'nenhuma exceção'
                     T7 = 'aviso de janela baixa coerente com o que cabe'; T8 = 'abaixo de 40 colunas: layout mínimo com aviso'
                     T9 = 'identidade e privilégio nunca somem' }
foreach ($Semente in $Sementes) {
$problemas = @{ T1 = @(); T2 = @(); T3 = @(); T4 = @(); T5 = @(); T6 = @(); T7 = @(); T8 = @(); T9 = @() }
if ($renderOk) {
    $rnd = New-Object System.Random($Semente)
    $cenarios = @(Get-FixturasPainel)
    $larguras = @(20, 25, 30, 39, 40, 41, 45, 59, 60, 79, 80, 81, 99, 100, 101, 119, 120, 121, 160, 200)
    $alturas = @(10, 15, 20, 23, 24, 25, 30, 40, 60)
    for ($k = 0; $k -lt $Quantidade; $k++) {
        $f = $cenarios[$rnd.Next($cenarios.Count)]
        Set-EstadoFixtura -Fixtura $f
        if ($rnd.Next(3) -eq 0) { $Script:Ambiente.Computador = 'PCCOMNOMEMAXIMO' }
        if ($rnd.Next(4) -eq 0) { $Script:Ambiente.Administrador = -not $Script:Ambiente.Administrador }
        if ($rnd.Next(5) -eq 0) { $Script:Estado.ConfigDegradada = $true; $Script:Estado.DestrutivoBloqueado = $true }
        if ($rnd.Next(4) -eq 0) { $Script:Config.ExcluirContasLocais = $true; $Script:Config.ExcluirInativos365SemBackup = $true; $Script:Config.PermitirPoliticaLocal365 = $true }   # 7.5: chave própria da regra
        if ($rnd.Next(4) -eq 0) { $Script:Estado.Simulacao = $true }
        if ($rnd.Next(4) -eq 0) { $Script:Config.PermitirAtualizacaoCertificadosUEFI = -not $Script:Config.PermitirAtualizacaoCertificadosUEFI }
        $larg = $larguras[$rnd.Next($larguras.Count)]; $alt = $alturas[$rnd.Next($alturas.Count)]
        $msg = if ($rnd.Next(3) -eq 0) { "Opção inválida: 'abcdefghijkl...'. Digite um número de 0 a 14." } else { $null }
        $id = '#{0} {1} {2}x{3} adm={4} degr={5} p365={6} sim={7}' -f $k, $f.Nome, $larg, $alt, $Script:Ambiente.Administrador, $Script:Estado.ConfigDegradada, $Script:Config.ExcluirInativos365SemBackup, $Script:Estado.Simulacao
        try {
            $menu = Get-ModeloMenuTecnico -Administrador ([bool]$Script:Ambiente.Administrador) -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao ([bool]$Script:Estado.Simulacao) `
                        -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
            $tela = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $larg -Altura $alt -Mensagem $msg
            $txt = @($tela.Linhas | ForEach-Object { Get-TextoLinhaTela $_ }); $j = $txt -join "`n"; $jn = ($txt -join ' ') -replace '\s+', ' '   # frases podem estar quebradas entre linhas
            $d = New-Object System.Collections.ArrayList
            Add-LinhasDetalhes -Destino $d -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $Script:Estado.DiagnosticoTentativa `
                               -SolicitacaoUEFI $Script:Estado.SolicitacaoUEFI -LogCompleto $Script:Estado.LogFile -Largura $larg
            $dt = @($d | ForEach-Object { Get-TextoLinhaTela $_ } | Where-Object { $_ -notmatch [regex]::Escape($Script:FixturaLog) })
            if (@($txt + $dt | Where-Object { $_.Length -gt ($larg - 1) }).Count) { $problemas.T1 += $id }
            foreach ($op in 0..14) { if ([regex]::Matches($j, ('(?<!\d){0}  \S' -f $op)).Count -ne 1) { $problemas.T2 += "$id opção $op"; break } }
            if (($jn -cnotmatch '>9 meses') -or ($jn -cnotmatch 'próximo início') -or (-not $Script:Config.ExcluirInativos365SemBackup -and $jn -cnotmatch '\[BLOQUEADO\]')) { $problemas.T3 += $id }   # rc7: "próximo início" (opção 14)
            if ($larg -ge 80 -and $alt -ge 24 -and ($txt.Count + 1) -gt $alt) { $problemas.T4 += "$id ($($txt.Count)+1 linhas)" }
            if (($msg -and $jn -notmatch 'Opção inválida') -or (-not $Script:Ambiente.Administrador -and $jn -notmatch 'requer administrador') -or
                ($Script:Estado.Simulacao -and $jn -notmatch '\[SIMULADO\]') -or ($Script:Estado.ConfigDegradada -and $jn -notmatch 'Configuração inválida')) { $problemas.T5 += $id }
            $temAviso = ($jn -match 'Janela com \d+ linhas')
            if (($tela.Excede -eq $true) -ne $temAviso -or (-not $temAviso -and ($txt.Count + 1) -gt $alt)) { $problemas.T7 += $id }
            if ($larg -lt 40 -and (($tela.Layout -ne 'Minima') -or ($jn -notmatch 'estreita'))) { $problemas.T8 += $id }
            if (($jn -notmatch 'Usuário|Sessão interativa') -or ($jn -notmatch 'Administrador|Sem elevação')) { $problemas.T9 += $id }
        } catch { $problemas.T6 += "$id :: $($_.Exception.Message)" }
    }
}
foreach ($c in $nomes.Keys) {
    $lista = @($problemas[$c])
    Test-Caso -Id ("{0}@{1}" -f $c, $Semente) -Tipo Contrato ("{0} ({1} combinações, semente {2})" -f $nomes[$c], $Quantidade, $Semente) {
        if ($lista.Count) { Write-Host ('      ' + (($lista | Select-Object -First 3) -join ' | ')) -ForegroundColor Yellow }
        $renderOk -and ($lista.Count -eq 0) }
}
}
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado -Extra @{ Sementes = @($Sementes); CombinacoesPorSemente = $Quantidade
    Observacao = 'combinações sorteadas por semente; cada critério é um caso por semente — não são testes unitários independentes' })
