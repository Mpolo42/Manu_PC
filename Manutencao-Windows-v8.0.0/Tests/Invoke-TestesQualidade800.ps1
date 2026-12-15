#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 8.0.0 — QUALIDADE DO CÓDIGO pelo parser (Tools\Measure-QualidadeCodigo.ps1): trava as metas da refatoração
    (seção 5 do plano da 8.0.0) — partes até 600 linhas, toda função com ajuda, nenhum catch vazio sem dizer por quê,
    nenhum apelido, Invoke-Expression, $global: nem $ErrorActionPreference no topo, complexidade e duplicação que não
    crescem, formato (BOM, CRLF, sem tabulação nem espaço no fim) e o Write-Host fora das partes de tela numa lista fechada.

.DESCRIPTION
    Nada do projeto é executado nem carregado: a ferramenta só usa o parser (a suíte só valida o plano de importação).
    No pacote entregue o módulo é EMPACOTADO (Tools\New-BundleModulo.ps1): a suíte reconstrói a fonte modular a partir
    das regiões do .psm1 (o texto normalizado de cada parte, com BOM e CRLF) numa pasta temporária própria e mede a
    reconstrução — os mesmos números da fonte; o formato do .psm1 empacotado é conferido no próprio arquivo.
    Grupos:
      F  cobertura da medida e formato (arquivos, funções, parser, BOM/CRLF, tabulação, espaço no fim, linhas longas);
      T  tamanho, ajuda e catch (partes até 600 linhas, funções longas numa lista fechada, ajuda, catch comentado);
      R  regras proibidas (apelido, Invoke-Expression, $global:, $ErrorActionPreference no topo);
      C  complexidade e duplicação (agregados ao lado do valor da 7.3.7, teto por função acima de 25, as funções da
         7.3.7 que cresceram na 8.0.0 com o motivo, janelas duplicadas);
      W  Write-Host fora das partes de tela: lista fechada por arquivo.
    Os valores da 7.3.7 foram medidos pela MESMA ferramenta na árvore da 7.3.7 (só leitura) e estão no
    CHANGELOG-v8.0.0.md. Os tetos só podem DESCER: quem reduzir uma função baixa o teto; quem precisar subir declara.

.EXAMPLE
    .\Invoke-TestesQualidade800.ps1
    .\Invoke-TestesQualidade800.ps1 -Grupos C,W -Detalhado
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('F', 'T', 'R', 'C', 'W'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Qualidade800'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('F', 'T', 'R', 'C', 'W') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
# só a VALIDAÇÃO do plano de importação (sintaxe e "só definições"; registra o modo): o módulo não é carregado
$plano = Get-PlanoImportacao -Caminho $ScriptPath
# a pasta temporária (só no modo empacotado) é apagada também quando um erro interrompe a suíte
trap { Remove-SandboxTmp; break }
Write-Host ("Script: {0} | importação: {1} (só o parser; módulo NÃO carregado) | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
$raiz = Split-Path -Parent $ScriptPath
$Script:ModuloT = Get-ModuloCodigo -Caminho $ScriptPath

# ---------------------------------------------------------------------------
# Valores de referência. 7.3.7: a mesma ferramenta na árvore da 7.3.7 (só leitura). 8.0.0: esta entrega.
# ---------------------------------------------------------------------------
$Script:Base737T = [ordered]@{ Arquivos = 48; Funcoes = 527; FuncoesSemAjuda = 28; FuncoesSoComentarioDeLinha = 1; ArquivosAcimaDoLimite = 10
    FuncoesLongas = 10; FuncoesComplexas = 87; ComplexidadeMediana = 8; ComplexidadeMaxima = 121; AninhamentoMaximo = 9; CatchVazioSemComentario = 104
    JanelasDuplicadas = 13; OcorrenciasDuplicadas = 29; LinhasComEspacoNoFim = 1; LinhasLongas = 631; WriteHostForaDaTela = 37 }
# funções acima de 150 linhas (lista FECHADA, com o tamanho desta entrega): o núcleo destrutivo, que a 8.0.0 só mudou por
# estrutura, ajuda e comentários (plano, seção 5, regra 1), e a leitura e a tela da configuração
$Script:LongasT = [ordered]@{ 'Backup-UserProfile' = 177; 'Remove-UserProfileControlled' = 218; 'Invoke-RevalidacaoImediata' = 152; 'Get-DecisaoPoliticaPerfil' = 153
    'ConvertFrom-ValorConfig' = 162; 'Show-Configuracoes' = 215 }
# teto de complexidade das funções acima de 25 (lista FECHADA, com o valor desta entrega; só pode descer)
$Script:TetoComplexidadeT = [ordered]@{}
foreach ($par in @(@'
Add-CelulasItemMenu=33 Add-LinhaFluida=27 Add-LinhasBlocoSeguranca=38 Add-LinhasCabecalho=32 Add-LinhasCabecalhoProposta=28
Add-LinhasConfiguracaoRede=48 Add-LinhasDetalhes=64 Add-LinhasEquipamento=58 Add-LinhasEstadoImpressao=34 Add-LinhasMenu=38
Add-LinhasPoliticas=30 Add-LinhasSeletorSemBackup=46 Add-LinhasTabelaPerfis=30 Backup-UserProfile=48 Clear-BrowserCaches=32
ConvertFrom-ValorConfig=77 ConvertTo-DiscosEquipamento=54 ConvertTo-EntraEquipamento=41 ConvertTo-EstadoImpressao=80
ConvertTo-FichaEquipamento=44 ConvertTo-InventarioRede=37 ConvertTo-SecaoHtmlEquipamento=73 ConvertTo-SecaoHtmlSelecao=32
ConvertTo-WindowsEquipamento=39 ConvertTo-WindowsUpdateEquipamento=67 Copy-ObjetoProfundo=30 Format-TelaPrincipal=49
Format-TelaPrincipalEnxuta=66 Get-AvaliacaoAtividadeAD=48 Get-AvaliacaoMedicaoDesvio=32 Get-AvaliacaoPerfis=29
Get-AvaliacaoPresencaAD=62 Get-AvaliacaoPrivilegioAD=34 Get-AvaliacaoSelecaoSemBackup=33 Get-BlocoEquipamentoFicha=34
Get-BlocoSondaRede=43 Get-BloqueioDependencia=26 Get-ContadoresAlvosExclusao=50 Get-DecisaoFundoAzul=38
Get-DecisaoPoliticaPerfil=86 Get-DecisaoSelecaoSemBackup=60 Get-EvidenciaAtividadeAD=69 Get-EvidenciaPresencaAD=43
Get-IdentidadesObjeto=30 Get-IntegridadeAlvoInventario=28 Get-LinhasRelatorioFinal=52 Get-ModeloContextoIdentidade=48
Get-ModeloEstadoTela=33 Get-ModeloMenuTecnico=31 Get-ModeloPoliticas=48 Get-MotivosProtecaoPerfil=34
Get-NavegadoresInstalados=31 Get-PerfisGeckoDeProfilesIni=29 Get-PrivilegioContaAD=44 Get-ProjecaoAlvoExclusao=41
Get-ResultadoSfc=33 Get-ResultadoTPM=29 Get-SidsAdministradores=29 Get-SystemInformation=40 Get-TopologiaDominioAD=28
Initialize-Application=30 Invoke-AtualizacaoCertificadosUEFI=29 Invoke-PoliticasPerfis=59 Invoke-ReinicioSpooler=53
Invoke-RemocaoTrabalhosTravados=32 Invoke-RevalidacaoImediata=43 Invoke-SelecaoSemBackup=63 Invoke-TesteConectividade=29
Merge-InventarioPerfis=68 New-SnapshotExecucao=44 Read-EstadoImpressao=41 Remove-ContaLocalSemPerfil=27
Remove-UserProfileControlled=58 Show-Configuracoes=80 Show-MenuTecnico=33 Show-SeletorSemBackup=39 Show-UserSelection=26
Split-TelaEmPaginas=31 Start-CorporateRun=26 Start-Logging=29 Sync-SystemTime=41 Test-BackupDestino=35
Test-ConfigCoerencia=41 Test-ReferenciaTemporal=50
'@ -split '\s+' | Where-Object { $_ })) { $kv = $par -split '=', 2; $Script:TetoComplexidadeT[$kv[0]] = [int]$kv[1] }
# funções da 7.3.7 que CRESCERAM na 8.0.0 (as únicas, pela comparação da rodada), com o valor da 7.3.7 e o motivo
$Script:CresceramT = @(
    [pscustomobject]@{ Funcao = 'Write-JsonReport'; V737 = 24; V800 = 25; Motivo = 'E11: o JSON sai com dados do atendimento mesmo sem pedido' }
    [pscustomobject]@{ Funcao = 'Write-FinalReport'; V737 = 13; V800 = 14; Motivo = 'E11: o HTML sai com dados do atendimento mesmo sem pedido' }
    [pscustomobject]@{ Funcao = 'ConvertTo-ObjetoRelatorioJson'; V737 = 9; V800 = 12; Motivo = 'esquema 7: Saude, Analise e Atendimento' })
# Write-Host fora das partes de tela (Test-ParteDeTela da ferramenta), por arquivo — lista FECHADA
$Script:WriteHostForaT = [ordered]@{ '03-Log-Relatorio.ps1' = 8; '04-Ambiente-Privilegios.ps1' = 11; '10-Selecao-Usuarios.ps1' = 1; '10g-Executor-Etapas.ps1' = 3
    '11b-Diagnostico-UEFI.ps1' = 5; '12-Data-Hora.ps1' = 4; '13b-Servicing-Sistema.ps1' = 1; '17-PreVoo-Elevacao.ps1' = 4; '29b-Atendimento.ps1' = 1 }

# ---------------------------------------------------------------------------
# A medida (uma vez). No pacote: fonte reconstruída a partir das regiões do .psm1 empacotado, numa pasta própria.
# ---------------------------------------------------------------------------
$Script:MedidaT = $null; $Script:ErroMedidaT = $null; $raizMedida = $raiz
try {
    if ($Script:ModuloT -and $Script:ModuloT.Empacotado) {
        $Script:H.TmpBase = Join-Path ([IO.Path]::GetTempPath()) ('mw800qual_{0}' -f [guid]::NewGuid().ToString('N').Substring(0, 8))
        $raizMedida = Join-Path $Script:H.TmpBase 'fonte'
        $privT = Join-Path $raizMedida 'Modulo\ManutencaoWindows\Privado'
        [void][IO.Directory]::CreateDirectory($privT)
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        $textoBundle = Get-TextoNormalizado ([IO.File]::ReadAllText($Script:ModuloT.ModuloRaiz))
        $utf8Bom = New-Object System.Text.UTF8Encoding($true)
        foreach ($g in @(Get-RegioesBundle -Texto $textoBundle)) { [IO.File]::WriteAllText((Join-Path $privT $g.Nome), ($g.Texto + "`r`n"), $utf8Bom) }
        # o .psm1 sem as regiões (o código das partes já está em Privado): cabeçalho, lista e exportação
        $foraRegioes = New-Object System.Collections.ArrayList; $regiaoAberta = $null
        foreach ($l in ($textoBundle -split "`r`n")) {
            if (-not $regiaoAberta -and $l -match '^#region (\S+\.ps1) sha256=[0-9A-F]{64}$') { $regiaoAberta = $Matches[1]; continue }
            if ($regiaoAberta) { if ($l -ceq ('#endregion {0}' -f $regiaoAberta)) { $regiaoAberta = $null }; continue }
            [void]$foraRegioes.Add($l)
        }
        [IO.File]::WriteAllText((Join-Path $raizMedida 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'), (($foraRegioes -join "`r`n") + "`r`n"), $utf8Bom)
        [IO.File]::Copy($ScriptPath, (Join-Path $raizMedida 'Manutencao-Windows.ps1'))
    }
    $Script:MedidaT = & (Join-Path $raiz 'Tools\Measure-QualidadeCodigo.ps1') -Raiz $raizMedida
} catch { $Script:ErroMedidaT = $_.Exception.Message }   # sem medida, cada caso reprova com o motivo (Get-MedidaT)

function Get-MedidaT { if (-not $Script:MedidaT) { throw ('medida de qualidade indisponível: {0}' -f $Script:ErroMedidaT) }; return $Script:MedidaT }
function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
function Get-PartesMedidasT { @((Get-MedidaT).Arquivos | Where-Object { $_.Arquivo -like 'Modulo\ManutencaoWindows\Privado\*' }) }
function Get-ComplexidadesT { $m = @{}; foreach ($f in @((Get-MedidaT).Funcoes)) { $m[$f.Funcao] = $f.Complexidade }; return $m }

# =============================================================================
#  F — COBERTURA DA MEDIDA E FORMATO
# =============================================================================
if (Test-Grupo 'F') {
Write-Host ''; Write-Host '=== F — COBERTURA DA MEDIDA E FORMATO ===' -ForegroundColor Cyan

Test-Caso -Id 'F1' -Tipo Contrato 'Medida pelo parser (Tools\Measure-QualidadeCodigo.ps1, limites 600/150/25/6): 69 arquivos — a entrada, o módulo raiz e as 67 partes da lista do módulo, nenhuma a mais nem a menos —, 655 funções sem nome repetido, nenhum erro de parser; no pacote, a medida é a da fonte reconstruída das regiões do .psm1 empacotado' {
    $q = Get-MedidaT
    $partes = @(Get-PartesMedidasT | ForEach-Object { Split-Path $_.Arquivo -Leaf } | Sort-Object)
    $lista = @($Script:ModuloT.Nomes | Sort-Object)
    $repetidas = @($q.Funcoes | Group-Object Funcao | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    Test-TudoT ([ordered]@{ limites = ('{0}/{1}/{2}/{3}' -f $q.Limites.ArquivoLinhas, $q.Limites.FuncaoLinhas, $q.Limites.Complexidade, $q.Limites.JanelaDuplicacao) -ceq '600/150/25/6'
        arquivos = ($q.Resumo.Arquivos -eq 69) -and (@($q.Arquivos | Where-Object { $_.Arquivo -ceq 'Manutencao-Windows.ps1' }).Count -eq 1) -and (@($q.Arquivos | Where-Object { $_.Arquivo -ceq 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1' }).Count -eq 1)
        partesDaLista = ($partes.Count -eq 67) -and (($partes -join ',') -ceq ($lista -join ','))
        funcoes = ($q.Resumo.Funcoes -eq 655) -and ($repetidas.Count -eq 0); parser = ($q.Resumo.ErrosParser -eq 0) }) ('{0} arquivos, {1} partes, {2} funções, repetidas: {3}' -f $q.Resumo.Arquivos, $partes.Count, $q.Resumo.Funcoes, ($repetidas -join ',')) }

Test-Caso -Id 'F2' -Tipo Contrato 'Formato: todo arquivo com BOM e CRLF, sem tabulação e sem espaço no fim da linha (7.3.7: 1 linha); linhas com mais de 200 caracteres não crescem (8.0.0: 816; 7.3.7: 631 — as tabelas das partes novas; declarado no CHANGELOG); no pacote, o .psm1 empacotado também com BOM e só CRLF' {
    $q = Get-MedidaT
    $ruins = @($q.Arquivos | Where-Object { -not $_.Bom -or $_.FimDeLinha -cne 'CRLF' -or $_.LinhasComTab -or $_.LinhasComEspacoNoFim } | ForEach-Object { $_.Arquivo })
    # linhas longas: entrada e partes (o .psm1 da fonte não tem nenhuma; o empacotado tem cabeçalho próprio)
    $longas = (@($q.Arquivos | Where-Object { $_.Arquivo -cne 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1' }) | Measure-Object -Property LinhasLongas -Sum).Sum
    $bundle = $true
    if ($Script:ModuloT.Empacotado) { $b = [IO.File]::ReadAllBytes($Script:ModuloT.ModuloRaiz); $t = [Text.Encoding]::UTF8.GetString($b)
        $bundle = ($b.Length -gt 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF) -and (-not ($t -replace "`r`n", '').Contains("`n")) -and (-not $t.Contains("`t")) }
    Test-TudoT ([ordered]@{ formato = ($ruins.Count -eq 0) -and ($q.Resumo.ArquivosSemBom -eq 0) -and ($q.Resumo.ArquivosNaoCrlf -eq 0) -and ($q.Resumo.LinhasComTab -eq 0) -and ($q.Resumo.LinhasComEspacoNoFim -eq 0)
        linhasLongas = ($longas -le 816); bundleEmpacotado = $bundle }) ('fora do formato: {0} | linhas longas: {1}' -f ($ruins -join ','), $longas) }
}

# =============================================================================
#  T — TAMANHO, AJUDA E CATCH
# =============================================================================
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — TAMANHO, AJUDA E CATCH ===' -ForegroundColor Cyan

Test-Caso -Id 'T1' -Tipo Contrato 'Tamanho: nenhuma parte do módulo acima de 600 linhas (7.3.7: 10); funções acima de 150 linhas só as 6 da lista fechada (7.3.7: 10), cada uma sem crescer — o núcleo destrutivo (backup, remoção, revalidação e decisão de política, que a 8.0.0 só mudou por estrutura, ajuda e comentários) e a configuração' {
    $q = Get-MedidaT
    $grandes = @(Get-PartesMedidasT | Where-Object { $_.Linhas -gt 600 } | ForEach-Object { '{0} ({1})' -f (Split-Path $_.Arquivo -Leaf), $_.Linhas })
    $longas = @($q.Funcoes | Where-Object { $_.Linhas -gt 150 })
    $foraDaLista = @($longas | Where-Object { -not $Script:LongasT.Contains($_.Funcao) } | ForEach-Object { '{0} ({1})' -f $_.Funcao, $_.Linhas })
    $cresceram = @($longas | Where-Object { $Script:LongasT.Contains($_.Funcao) -and $_.Linhas -gt $Script:LongasT[$_.Funcao] } | ForEach-Object { '{0} ({1} > {2})' -f $_.Funcao, $_.Linhas, $Script:LongasT[$_.Funcao] })
    Test-TudoT ([ordered]@{ partes = ($grandes.Count -eq 0) -and ($q.Resumo.ArquivosAcimaDoLimite -eq 0); listaFechada = ($foraDaLista.Count -eq 0); semCrescer = ($cresceram.Count -eq 0)
        menosQue737 = ($q.Resumo.FuncoesLongas -le $Script:LongasT.Count) -and ($Script:LongasT.Count -lt $Script:Base737T.FuncoesLongas) }) ((@($grandes) + @($foraDaLista) + @($cresceram)) -join ' | ') }

Test-Caso -Id 'T2' -Tipo Contrato 'Ajuda e catch: toda função com ajuda (7.3.7: 28 sem), nenhuma só com comentário de linha no lugar da ajuda (7.3.7: 1), nenhum catch vazio sem dizer por quê (7.3.7: 104)' {
    $q = Get-MedidaT
    $semAjuda = @($q.Funcoes | Where-Object { -not $_.TemAjuda } | ForEach-Object { $_.Funcao })
    $catch = @($q.Funcoes | Where-Object { $_.CatchVazioSemComentario -gt 0 } | ForEach-Object { '{0} ({1})' -f $_.Funcao, $_.CatchVazioSemComentario })
    Test-TudoT ([ordered]@{ ajuda = ($q.Resumo.FuncoesSemAjuda -eq 0) -and ($semAjuda.Count -eq 0); soComentarioDeLinha = ($q.Resumo.FuncoesSoComentarioDeLinha -eq 0)
        catch = ($q.Resumo.CatchVazioSemComentario -eq 0) -and ($catch.Count -eq 0) }) ((@($semAjuda | Select-Object -First 5) + @($catch | Select-Object -First 5)) -join ' | ') }
}

# =============================================================================
#  R — REGRAS PROIBIDAS
# =============================================================================
if (Test-Grupo 'R') {
Write-Host ''; Write-Host '=== R — REGRAS PROIBIDAS ===' -ForegroundColor Cyan

Test-Caso -Id 'R1' -Tipo Contrato 'Regras proibidas na entrada e no módulo: nenhum apelido de comando, nenhum Invoke-Expression, nenhuma atribuição em $global:, nenhum $ErrorActionPreference fora de função, nenhum arquivo longo nem erro de parser — só as regras de MEDIDA (complexidade, função longa e Write-Host fora da tela) aparecem nos achados' {
    $q = Get-MedidaT
    $permitidas = @('ComplexidadeAlta', 'FuncaoLonga', 'WriteHostForaDaTela')
    $proibidos = @($q.Achados | Where-Object { $permitidas -cnotcontains $_.Regra })
    $regras = @($q.Resumo.AchadosPorRegra.Keys | Where-Object { $permitidas -cnotcontains $_ })
    Test-TudoT ([ordered]@{ semProibidos = ($proibidos.Count -eq 0) -and ($regras.Count -eq 0) }) ((@($proibidos | Select-Object -First 5 | ForEach-Object { '{0} {1}:{2} {3}' -f $_.Regra, $_.Arquivo, $_.Linha, $_.Texto })) -join ' | ') }
}

# =============================================================================
#  C — COMPLEXIDADE E DUPLICAÇÃO
# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — COMPLEXIDADE E DUPLICAÇÃO ===' -ForegroundColor Cyan

Test-Caso -Id 'C1' -Tipo Contrato 'Complexidade agregada não cresce: funções acima de 25 até 84 (7.3.7: 87); máxima até 86 (7.3.7: 121); mediana até 8 (7.3.7: 8); aninhamento até 8 (7.3.7: 9)' {
    $r = (Get-MedidaT).Resumo
    Test-TudoT ([ordered]@{ acimaDe25 = ($r.FuncoesComplexas -le 84) -and (84 -lt $Script:Base737T.FuncoesComplexas); maxima = ($r.ComplexidadeMaxima -le 86) -and (86 -lt $Script:Base737T.ComplexidadeMaxima)
        mediana = ($r.ComplexidadeMediana -le 8); aninhamento = ($r.AninhamentoMaximo -le 8) }) ('acima de 25: {0} | máxima: {1} | mediana: {2} | aninhamento: {3}' -f $r.FuncoesComplexas, $r.ComplexidadeMaxima, $r.ComplexidadeMediana, $r.AninhamentoMaximo) }

Test-Caso -Id 'C2' -Tipo Contrato 'Teto por função: toda função acima de 25 está na lista fechada (84, com o valor desta entrega) e não passa do seu teto — função nova ou alterada que cruza 25, ou que cresce, reprova; a lista só diminui' {
    $q = Get-MedidaT
    $acima = @($q.Funcoes | Where-Object { $_.Complexidade -gt 25 })
    $novas = @($acima | Where-Object { -not $Script:TetoComplexidadeT.Contains($_.Funcao) } | ForEach-Object { '{0} ({1})' -f $_.Funcao, $_.Complexidade })
    $cresceram = @($acima | Where-Object { $Script:TetoComplexidadeT.Contains($_.Funcao) -and $_.Complexidade -gt $Script:TetoComplexidadeT[$_.Funcao] } | ForEach-Object { '{0} ({1} > {2})' -f $_.Funcao, $_.Complexidade, $Script:TetoComplexidadeT[$_.Funcao] })
    $maiorTeto = @($Script:TetoComplexidadeT.Values | Measure-Object -Maximum)[0].Maximum
    Test-TudoT ([ordered]@{ lista = ($Script:TetoComplexidadeT.Count -eq 84) -and (@($Script:TetoComplexidadeT.Values | Where-Object { $_ -le 25 }).Count -eq 0) -and ($maiorTeto -eq 86)
        semNovas = ($novas.Count -eq 0); semCrescer = ($cresceram.Count -eq 0) }) ((@($novas) + @($cresceram)) -join ' | ') }

Test-Caso -Id 'C3' -Tipo Contrato 'As 3 funções da 7.3.7 que cresceram na 8.0.0, com o motivo: Write-JsonReport 24 → 25 e Write-FinalReport 13 → 14 (E11: o relatório sai com dados do atendimento mesmo sem pedido) e ConvertTo-ObjetoRelatorioJson 9 → 12 (esquema 7) — não passam desses valores' {
    $cx = Get-ComplexidadesT
    $ruins = @($Script:CresceramT | Where-Object { -not $cx.ContainsKey($_.Funcao) -or $cx[$_.Funcao] -gt $_.V800 -or $_.V800 -le $_.V737 -or -not $_.Motivo } | ForEach-Object { '{0} ({1}; declarado {2})' -f $_.Funcao, $cx[$_.Funcao], $_.V800 })
    Test-TudoT ([ordered]@{ declaradas = ($Script:CresceramT.Count -eq 3) -and ($ruins.Count -eq 0) }) ($ruins -join ' | ') }

Test-Caso -Id 'C4' -Tipo Contrato 'Duplicação não cresce: janelas de 6 linhas iguais até 12 (7.3.7: 13) e ocorrências até 26 (7.3.7: 29)' {
    $r = (Get-MedidaT).Resumo
    Test-TudoT ([ordered]@{ janelas = ($r.JanelasDuplicadas -le 12) -and (12 -lt $Script:Base737T.JanelasDuplicadas); ocorrencias = ($r.OcorrenciasDuplicadas -le 26) -and (26 -lt $Script:Base737T.OcorrenciasDuplicadas) }) ('janelas: {0} | ocorrências: {1}' -f $r.JanelasDuplicadas, $r.OcorrenciasDuplicadas) }
}

# =============================================================================
#  W — WRITE-HOST FORA DAS PARTES DE TELA
# =============================================================================
if (Test-Grupo 'W') {
Write-Host ''; Write-Host '=== W — WRITE-HOST FORA DAS PARTES DE TELA ===' -ForegroundColor Cyan

Test-Caso -Id 'W1' -Tipo Contrato 'Write-Host fora das partes de tela: lista FECHADA por arquivo, 38 (7.3.7: 37) — o +1 é a pergunta do atendimento (29b); as outras são as mensagens de console da 7.3.7, só que a divisão mudou a parte de duas (o aviso do CHKDSK foi de 13 para 13b; o "Operação IRREVERSÍVEL" de 23 para a tela 23b)' {
    $q = Get-MedidaT
    $porArquivo = [ordered]@{}
    foreach ($g in @($q.Achados | Where-Object { $_.Regra -ceq 'WriteHostForaDaTela' } | Group-Object { Split-Path $_.Arquivo -Leaf } | Sort-Object Name)) { $porArquivo[$g.Name] = $g.Count }
    $esperado = (@($Script:WriteHostForaT.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $Script:WriteHostForaT[$_] }) -join ',')
    $real = (@($porArquivo.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $porArquivo[$_] }) -join ',')
    $total = (@($Script:WriteHostForaT.Values) | Measure-Object -Sum).Sum
    Test-TudoT ([ordered]@{ listaFechada = ($real -ceq $esperado); total = ($total -eq 38) -and ($q.Resumo.AchadosPorRegra['WriteHostForaDaTela'] -eq 38) -and ($total -eq $Script:Base737T.WriteHostForaDaTela + 1) }) ('real: ' + $real) }
}

$codigoSaida800q = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a pasta da reconstrução (modo empacotado) não fica no TEMP de quem roda os testes
exit $codigoSaida800q
