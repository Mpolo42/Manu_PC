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
      T2 cada opção 0–14 aparece exatamente uma vez (7.3.6+: 0–16);
      T3 rótulo da opção 13 ("SEM BACKUP — seleção", 7.9; antes ">9 meses") e "próximo início" (opção 14, rc7) inteiros; "[BLOQUEADO]" com a política AD desligada
         desligada;
      T4 com largura >= 80 e altura >= 24, a tela cabe com o prompt (7.3.6+: altura >= 26; em 24–25, cabe ou o aviso pede a altura exata, até 26; 8.0.0+: até 29);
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
# 7.7 — a tela é verificada pelos OBJETOS: Tests\TelaObjetos.ps1
. (Join-Path $raizTestes 'TelaObjetos.ps1')
$Script:H.Suite = 'TelaAleatoria'; $Script:H.Detalhado = [bool]$Detalhado
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwaleat'
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico, duas linhas a mais): até a 7.3.5
# vale o contrato antigo (Test-ReleaseAtualDesde e Get-OpcoesMenuContrato, do Harness)
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — com 17, 18 e 19 (três linhas a mais na coluna única do menu em 80 a 99 colunas) a maior altura pedida pelo renderizador
# antigo passa de 26 a 29 linhas (medido nas duas sementes: 28 em 24 linhas e 29 em 25 linhas); até a 7.3.7, 26
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$Script:LimT4 = if ($Script:Desde800) { 29 } else { 26 }
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
Write-Host ("Script: {0} | sementes {1} | {2} combinações por semente | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), ($Sementes -join ', '), $Quantidade, $PSVersionTable.PSVersion) -ForegroundColor Gray

$renderOk = [bool](Get-Command -Name 'Format-TelaPrincipal' -CommandType Function -ErrorAction SilentlyContinue)
$nomes = [ordered]@{ T1 = 'nenhuma linha passa da largura (tela principal e detalhes)'; T2 = 'opções 0–14 exatamente uma vez (7.3.6+: 0–16)'
                     T3 = 'rótulos críticos inteiros (SEM BACKUP — seleção, próximo início, [BLOQUEADO]/[SÓ AVALIAÇÃO]/[SEM ACESSO])'; T4 = 'tela + prompt cabem (>= 80x24; 7.3.6+: >= 80x26 — em 24 e 25 linhas, cabe ou avisa a altura exata, até 26, e nela cabe; 8.0.0+: até 29)'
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
            # 7.7 — sobre os OBJETOS: linhas (segmentos), largura por segmento, opções pela estrutura e as PALAVRAS dos
            # segmentos em ordem de leitura (frases podem estar quebradas entre linhas) — nada é juntado num texto
            $ls = @($tela.Linhas); $p = @(Get-PalavrasTela $ls)
            $tem = { param([string[]]$Pad, [switch]$Caixa) (Find-SequenciaPalavras -Palavras $p -Padroes $Pad -SemCaixa:(-not $Caixa)) -ge 1 }
            $d = New-Object System.Collections.ArrayList
            Add-LinhasDetalhes -Destino $d -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $Script:Estado.DiagnosticoTentativa `
                               -SolicitacaoUEFI $Script:Estado.SolicitacaoUEFI -LogCompleto $Script:Estado.LogFile -Largura $larg
            $dl = @(@($d) | Where-Object { -not @(Find-SegmentoTela -Linhas @(, $_) -Padrao ([regex]::Escape($Script:FixturaLog))).Count })
            if (@(@($ls) + @($dl) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($larg - 1) }).Count) { $problemas.T1 += $id }
            $op = @(Get-OpcoesMenuTela -Linhas $ls)
            # 7.3.6+: as opções do contrato (0–16, Get-OpcoesMenuContrato); antes da 7.3.6, 0–14
            foreach ($n0 in $Script:OpcoesMenuT) { if (@($op | Where-Object Numero -eq $n0).Count -ne 1) { $problemas.T2 += "$id opção $n0"; break } }
            # 7.9 — o rótulo crítico da 13 passou a ser "Perfis SEM BACKUP — seleção" (antes ">9 meses")
            # 7.10 (F6) — sem autorização a 13 (e a 5) diz "[SÓ AVALIAÇÃO]" (abre e avalia; remoção bloqueada) e, sem elevação, "[SEM ACESSO]":
            # o marcador de bloqueio da remoção continua obrigatório e inteiro (antes era sempre "[BLOQUEADO]")
            $marcaBloq = (& $tem @('\[BLOQUEADO\]') -Caixa) -or (& $tem @('\[SÓ', 'AVALIAÇÃO\]') -Caixa) -or (& $tem @('\[SEM', 'ACESSO\]') -Caixa)
            if (-not (& $tem @('SEM', 'BACKUP', '—', 'seleção') -Caixa) -or -not (& $tem @('próximo', 'início') -Caixa) -or (-not $Script:Config.ExcluirInativos365SemBackup -and -not $marcaBloq)) { $problemas.T3 += $id }   # rc7: "próximo início" (opção 14)
            if ($larg -ge 80 -and $alt -ge 24 -and ($ls.Count + 1) -gt $alt) {
                # 7.3.6+: com as duas linhas a mais do menu (15 e 16), a tela cabe com o prompt a partir de 26 linhas; em 24 e 25, quando
                # não cabe, passa da janela COM o aviso e a altura pedida é EXATA: maior que a janela, no máximo 26 e, com ela, a MESMA
                # combinação cabe com o prompt, sem passar da janela (antes da 7.3.6: a partir de 24 linhas sempre cabe)
                # 8.0.0+: com 17, 18 e 19, no máximo 29 ($Script:LimT4, medido nas duas sementes)
                $okT4 = $false
                if ($Script:Desde736 -and ($alt -lt $Script:LimT4) -and ($tela.Excede -eq $true)) {
                    $nT4 = [int]$tela.AlturaNecessaria
                    if (($nT4 -gt $alt) -and ($nT4 -le $Script:LimT4) -and (& $tem @('amplie', 'para', "$nT4", 'linhas'))) {
                        $telaT4 = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $larg -Altura $nT4 -Mensagem $msg
                        $okT4 = ($telaT4.Excede -ne $true) -and ((@($telaT4.Linhas).Count + 1) -le $nT4)
                        # a altura pedida é a MENOR: com uma linha a menos (quando ela não é a própria janela) a tela ainda passa da janela
                        if ($okT4 -and (($nT4 - 1) -gt $alt)) {
                            $okT4 = ((Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $larg -Altura ($nT4 - 1) -Mensagem $msg).Excede -eq $true) }
                    }
                }
                if (-not $okT4) { $problemas.T4 += "$id ($($ls.Count)+1 linhas)" }
            }
            if (($msg -and -not (& $tem @('Opção', 'inválida:?'))) -or (-not $Script:Ambiente.Administrador -and -not (& $tem @('requer', 'administrador'))) -or
                ($Script:Estado.Simulacao -and -not (& $tem @('\[SIMULADO\]'))) -or ($Script:Estado.ConfigDegradada -and -not (& $tem @('Configuração', 'inválida:?')))) { $problemas.T5 += $id }
            $temAviso = & $tem @('Janela', 'com', '\d+', 'linhas:?')
            if (($tela.Excede -eq $true) -ne $temAviso -or (-not $temAviso -and ($ls.Count + 1) -gt $alt)) { $problemas.T7 += $id }
            if ($larg -lt 40 -and (($tela.Layout -ne 'Minima') -or -not (& $tem @('estreita')))) { $problemas.T8 += $id }
            # 7.10 (F6) — rótulos "Conta da sessão:", "Conta (sessão e execução):" e "Conta de execução:" (antes "Usuário ...")
            if (-not ((& $tem @('Conta', '(da|de|\(sessão)')) -or (& $tem @('Sessão', 'interativa:?'))) -or -not ((& $tem @('Administrador')) -or (& $tem @('Sem', 'elevação')))) { $problemas.T9 += $id }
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
