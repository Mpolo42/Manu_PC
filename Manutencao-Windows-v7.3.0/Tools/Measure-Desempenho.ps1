#Requires -Version 5.1
<#
.SYNOPSIS
    7.9 / 7.10 (F5) — benchmark REPRODUZÍVEL da seleção sem backup e do relatório,
    com alvos FICTÍCIOS (nenhum perfil, conta, AD ou arquivo real é tocado) e
    TRAVAS: o cenário é conferido ANTES de cronometrar; cenário que não é o
    anunciado interrompe a medição e nenhum tempo é publicado.

.DESCRIPTION
    Carrega o código pelo mesmo caminho das suítes (Tests\Harness.ps1: importação
    controlada + sandbox; toda dependência com efeito é simulada) — o código
    MEDIDO é o de -ScriptPath (outra pasta = "antes"), identificado pelo SHA-256
    do código (Get-HashCodigo: entrada + manifesto + módulo).

    7.10 (F5) — a medição da 7.9.0 registrou "Elegiveis=0" nos 12 cenários: a
    fixtura ancorava a evidência temporal em 03/10 sem fixar o relógio de PAREDE
    (executada dias depois, a referência acusava salto) e o privilégio no AD
    ficava indeterminado (o dublê da leitura de grupos não devolvia objectSid nem
    tokenGroups: AD_SID_DIVERGENTE). Corrigido nas FIXTURAS — nenhuma
    proteção do produto foi alterada para o benchmark passar.

    Cenários (-Cenarios, padrão todos):
      Misto            mistura por alvo: domínio 400/450/500 dias (ramo 364),
                       domínio 300 presente (preservado), domínio 300 AUSENTE nas
                       réplicas graváveis (ramo 270), conta LOCAL 280 (ramo 270),
                       recentes (preservados), perfil carregado (bloqueado) e
                       administrador (omitido). Mede inventário, avaliação, modelo,
                       tela, redesenho e relatório (snapshot + JSON + HTML).
      Bloqueados       todos os perfis carregados: nenhum elegível (custo do
                       caminho que não seleciona nada).
      Simulacao        o fluxo inteiro (Invoke-SelecaoSemBackup) em simulação:
                       avaliação, seletor, plano, revalidação por alvo, nada alterado.
      EfeitosFicticios o fluxo inteiro com "EXCLUIR <n>" e ESPIÕES no lugar da
                       remoção (o perfil some só da lista fictícia): avaliação,
                       revalidação nova por alvo (presença e integridade), efeito
                       fictício, pós-condição e relatório da sessão.
    Travas (Test-InvariantesMedida), conferidas uma vez ANTES de cronometrar cada
    cenário/quantidade: referência temporal vigente; inventário com os N perfis;
    quantidades por ramo/estado iguais às esperadas pela fixtura (364, 270,
    preservados, bloqueados, omitidos, indeterminados = 0); a pré-seleção é a dos
    elegíveis e MUDA quando um item é desmarcado; consultas ao AD só para as contas
    que precisam (e pelo menos uma por conta); nos fluxos, simulados/removidos =
    selecionados, zero remoção de conta, zero processo encerrado. Qualquer
    divergência: mensagem, código de saída 3 e NENHUM tempo publicado.

    7.11 (Q7) — ARGUMENTOS validados ANTES de carregar o harness: quantidade
    vazia, não numérica (só dígitos ASCII), zero, acima de 100000 ou estouro;
    lista com qualquer item inválido; cenário vazio ou desconhecido; repetições
    menores que 1 => mensagem, código de saída 2 e NENHUMA medição publicada
    (antes os itens inválidos eram descartados e a ferramenta "aprovava" zero
    cenários). No PACOTE, a identidade de cada arquivo do módulo medido é o
    SHA-256 do CORPO da região recalculado (o "sha256=" do cabeçalho só é
    conferido; divergência fica em CodigoMedido.RegioesDivergentes).

    Cada medida: aquecimento + -Repeticoes execuções (padrão 5; fluxos:
    -RepeticoesFluxo, padrão 3) — mediana, mínimo, máximo e desvio-padrão em ms;
    memória = variação do heap gerenciado ([GC]::GetTotalMemory) depois de uma
    execução, aproximada. O tempo de rede real NÃO é medido (o AD é simulado):
    os números mostram o custo do PROCESSO local, não de um domínio.

    7.12 (R4) — ETAPAS separadas: o relatório também é medido em snapshot,
    JSON e HTML À PARTE (RelatorioSnapshot, RelatorioJson, RelatorioHtml; o
    Relatorio de sempre continua sendo os três juntos) e cada fluxo (Simulacao,
    EfeitosFicticios) ganha EtapasMs: o tempo INCLUSIVO, numa execução
    instrumentada à parte (fora das cronometradas), das funções de coleta
    (Get-AvaliacaoSelecaoSemBackup), revalidação (Invoke-RevalidacaoImediata),
    decisão (Get-DecisaoPoliticaPerfil) e pós-condição (Get-PosCondicaoPerfil e
    Test-PosCondicaoExclusaoPerfil) — chamadas aninhadas (a decisão dentro da
    coleta e da revalidação) entram nas duas somas. Memoria declara o que cada
    número É: heap gerenciado aproximado por medida × pico do conjunto de
    trabalho do PROCESSO inteiro (PeakWorkingSet64, limite superior, não o custo
    de um cenário). -Quantidades até 100000: teto OPERACIONAL desta ferramenta
    (fixturas inteiras em memória e tempo de medição), não limite do produto.

.PARAMETER Defeito
    SÓ PARA TESTE da trava: reproduz a fixtura defeituosa da 7.9.0
    (RelogioIncoerente: parede real, evidência ancorada em outra data;
    PrivilegioIndeterminado: leitura de grupos sem objectSid/tokenGroups). Com ele a medição TEM de
    falhar antes de cronometrar (código 3).

.EXAMPLE
    pwsh -File Tools\Measure-Desempenho.ps1 -ArquivoResultado medidas-ps7.json
    powershell.exe -File Tools\Measure-Desempenho.ps1 -Quantidades 10,100 -Repeticoes 3
    pwsh -File Tools\Measure-Desempenho.ps1 -ScriptPath ..\Manutencao-Windows-v7.9.0\Manutencao-Windows.ps1   # "antes"
#>
param(
    # lista separada por vírgula (texto: "-File" não converte arrays) — ex.: -Quantidades 10,100
    [string]$Quantidades = '10,100,600,1000',
    [int]$Repeticoes = 5,
    [int]$RepeticoesFluxo = 3,
    [string]$Cenarios = 'Misto,Bloqueados,Simulacao,EfeitosFicticios',
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [switch]$SomenteInvariantes,
    [ValidateSet('', 'RelogioIncoerente', 'PrivilegioIndeterminado')][string]$Defeito = ''
)
# 7.11 (Q7) — argumentos conferidos ANTES do harness; qualquer erro => código 2 e nada medido nem publicado
$Script:CenariosMedidaValidos = @('Misto', 'Bloqueados', 'Simulacao', 'EfeitosFicticios')
$errosArg = New-Object System.Collections.ArrayList
$tokN = @("$Quantidades" -split '[,;\s]+' | Where-Object { $_ })
if ($tokN.Count -eq 0) { [void]$errosArg.Add('-Quantidades vazia: informe uma ou mais quantidades (ex.: 10,100)') }
$listaN = @(foreach ($tk in $tokN) {
    $v = 0
    if ($tk -notmatch '^[0-9]+$' -or -not [int]::TryParse($tk, [Globalization.NumberStyles]::None, [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -or $v -lt 1 -or $v -gt 100000) {
        [void]$errosArg.Add(("-Quantidades: '{0}' não é um inteiro entre 1 e 100000 (só dígitos ASCII)" -f $tk))
    } else { $v } })
$tokC = @("$Cenarios" -split '[,;\s]+' | Where-Object { $_ })
if ($tokC.Count -eq 0) { [void]$errosArg.Add(('-Cenarios vazio: use {0}' -f ($Script:CenariosMedidaValidos -join ', '))) }
$listaC = @(foreach ($tk in $tokC) { $c = @($Script:CenariosMedidaValidos | Where-Object { $_ -ieq $tk }) | Select-Object -First 1
    if ($c) { $c } else { [void]$errosArg.Add(("-Cenarios: '{0}' desconhecido (válidos: {1})" -f $tk, ($Script:CenariosMedidaValidos -join ', '))) } })
if ($Repeticoes -lt 1) { [void]$errosArg.Add(('-Repeticoes deve ser 1 ou mais (recebido {0})' -f $Repeticoes)) }
if ($RepeticoesFluxo -lt 1) { [void]$errosArg.Add(('-RepeticoesFluxo deve ser 1 ou mais (recebido {0})' -f $RepeticoesFluxo)) }
if ($errosArg.Count) {
    Write-Host ('ARGUMENTOS INVÁLIDOS — nada foi medido nem publicado ({0}):' -f $errosArg.Count) -ForegroundColor Red
    foreach ($x in $errosArg) { Write-Host ('  {0}' -f $x) -ForegroundColor Red }
    exit 2
}
$raizTestes = Join-Path (Split-Path -Parent $PSScriptRoot) 'Tests'
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Desempenho'
# ambiente e código MEDIDO — lidos ANTES de qualquer dublê
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$Script:CodigoMedidoSha = Get-HashCodigo -Caminho $ScriptPath
function Get-IdentidadeModuloMedidaT {
    <# Identidade do MÓDULO medido por arquivo de origem: SHA-256 do texto normalizado (o mesmo do "#region <arquivo> sha256=" do
       pacote, Tools\New-BundleModulo.ps1) — da fonte (Privado\*.ps1) ou, no pacote, das regiões do .psm1 empacotado.
       7.11 (Q7) — no pacote, o hash é RECALCULADO do corpo de cada região; o do cabeçalho só é conferido (divergência em
       $Script:RegioesDivergentesMedida): corpo alterado com o cabeçalho preservado nunca passa pelo cabeçalho. #>
    param([Parameter(Mandatory = $true)][string]$Entrada)
    $dir = Join-Path (Split-Path -Parent $Entrada) 'Modulo\ManutencaoWindows'; $priv = Join-Path $dir 'Privado'; $h = [ordered]@{}
    $Script:RegioesDivergentesMedida = @()
    if ([IO.Directory]::Exists($priv)) {
        foreach ($f in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $priv -Filter '*.ps1' | Sort-Object Name)) {
            $t = [IO.File]::ReadAllText($f.FullName); if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
            $t = (($t -replace "`r`n", "`n" -replace "`r", "`n").TrimEnd("`n", ' ', "`t")) -replace "`n", "`r`n"
            $sha = [Security.Cryptography.SHA256]::Create()
            try { $h[$f.Name] = (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($t)) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $sha.Dispose() }
        }
    } elseif ([IO.File]::Exists((Join-Path $dir 'ManutencaoWindows.psm1'))) {
        $txt = [IO.File]::ReadAllText((Join-Path $dir 'ManutencaoWindows.psm1')); if ($txt.Length -gt 0 -and $txt[0] -eq [char]0xFEFF) { $txt = $txt.Substring(1) }
        $atual = $null; $buf = $null
        foreach ($l in @(($txt -replace "`r`n", "`n" -replace "`r", "`n") -split "`n")) {
            if (-not $atual -and $l -match '^#region (\S+\.ps1) sha256=([0-9A-F]{64})$') { $atual = @{ Nome = $Matches[1]; Cabecalho = $Matches[2] }; $buf = New-Object System.Collections.ArrayList; continue }
            if ($atual -and $l -eq ('#endregion {0}' -f $atual.Nome)) {
                $corpo = ((@($buf) -join "`n").TrimEnd("`n", ' ', "`t")) -replace "`n", "`r`n"
                $sha = [Security.Cryptography.SHA256]::Create()
                try { $hc = (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($corpo)) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $sha.Dispose() }
                $h[$atual.Nome] = $hc
                if ($hc -ne $atual.Cabecalho) { $Script:RegioesDivergentesMedida += $atual.Nome }
                $atual = $null; continue
            }
            if ($atual) { [void]$buf.Add($l) }
        }
    }
    return $h
}
$Script:ModuloMedido = Get-IdentidadeModuloMedidaT -Entrada $ScriptPath
if (@($Script:RegioesDivergentesMedida).Count) { Write-Host ('AVISO: região(ões) do pacote com o CORPO diferente do "sha256=" do cabeçalho: {0} — a identidade registrada é a do corpo.' -f (@($Script:RegioesDivergentesMedida) -join ', ')) -ForegroundColor Yellow }
$Script:AmbienteMedida = [ordered]@{
    Edicao = $PSVersionTable.PSEdition; PowerShell = "$($PSVersionTable.PSVersion)"; SO = [Environment]::OSVersion.VersionString
    Processadores = [Environment]::ProcessorCount; Processador = $(try { "$(@(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)[0].Name)".Trim() } catch { 'não lido' })
    Bits64 = [Environment]::Is64BitProcess
}
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwmed'
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }

$T0 = [datetime]::SpecifyKind([datetime]'2026-10-03T12:00:00', [DateTimeKind]::Utc)
$DOM = 'S-1-5-21-7-7-7'; $MAQ = 'S-1-5-21-1-1-1'
$Script:RaizPerfis = 'C:\Users'
$Script:DCsMedida = @('dc1', 'dc2')   # duas réplicas GRAVÁVEIS: a prova de ausência (7.10, F2) consulta as duas

# tipo do alvo k (Misto): k % 10 => (descrição, SID, dias, AD, carregado, administrador, esperado)
function Get-TipoAlvoMedidaT { param([int]$K, [string]$Cenario)
    if ($Cenario -eq 'Bloqueados') { return [pscustomobject]@{ Dom = $true; Dias = 400; AD = 'Presente'; Carregado = $true; Admin = $false; Esperado = 'Bloqueado' } }
    switch ($K % 10) {
        0 { [pscustomobject]@{ Dom = $true;  Dias = 400; AD = 'Presente'; Carregado = $false; Admin = $false; Esperado = 'Ramo364' } }
        1 { [pscustomobject]@{ Dom = $true;  Dias = 500; AD = 'Ausente';  Carregado = $false; Admin = $false; Esperado = 'Ramo364' } }
        2 { [pscustomobject]@{ Dom = $true;  Dias = 300; AD = 'Presente'; Carregado = $false; Admin = $false; Esperado = 'Preservado' } }
        3 { [pscustomobject]@{ Dom = $true;  Dias = 300; AD = 'Ausente';  Carregado = $false; Admin = $false; Esperado = 'Ramo270' } }
        4 { [pscustomobject]@{ Dom = $false; Dias = 280; AD = '';         Carregado = $false; Admin = $false; Esperado = 'Ramo270' } }
        5 { [pscustomobject]@{ Dom = $true;  Dias = 10;  AD = 'Presente'; Carregado = $false; Admin = $false; Esperado = 'Preservado' } }
        6 { [pscustomobject]@{ Dom = $true;  Dias = 400; AD = 'Presente'; Carregado = $true;  Admin = $false; Esperado = 'Bloqueado' } }
        7 { [pscustomobject]@{ Dom = $true;  Dias = 400; AD = 'Presente'; Carregado = $false; Admin = $true;  Esperado = 'Omitido' } }
        8 { [pscustomobject]@{ Dom = $true;  Dias = 450; AD = 'Presente'; Carregado = $false; Admin = $false; Esperado = 'Ramo364' } }
        default { [pscustomobject]@{ Dom = $false; Dias = 30; AD = ''; Carregado = $false; Admin = $false; Esperado = 'Preservado' } }
    }
}
function New-CenarioMedidaT { param([int]$N, [string]$Cenario)
    $perfis = New-Object System.Collections.ArrayList; $pl = New-Object System.Collections.ArrayList; $pastas = New-Object System.Collections.ArrayList
    $contas = @{}; $ad = @{}; $admins = New-Object System.Collections.ArrayList
    $esp = [ordered]@{ Ramo364 = 0; Ramo270 = 0; Preservado = 0; Bloqueado = 0; Omitido = 0; ComAD = @{} }
    for ($k = 1; $k -le $N; $k++) {
        $t = Get-TipoAlvoMedidaT -K $k -Cenario $Cenario
        $sid = if ($t.Dom) { '{0}-{1}' -f $DOM, (5000 + $k) } else { '{0}-{1}' -f $MAQ, (5000 + $k) }
        $cam = 'C:\Users\usuario{0:0000}' -f $k
        [void]$perfis.Add([pscustomobject]@{ SID = $sid; LocalPath = $cam; Special = $false; Loaded = [bool]$t.Carregado; LastUseTime = $T0.AddDays(-$t.Dias) })
        [void]$pl.Add([pscustomobject]@{ Chave = $sid; Sid = $sid; Bak = $false; Caminho = $cam })
        [void]$pastas.Add([pscustomobject]@{ Nome = ('usuario{0:0000}' -f $k); Caminho = $cam; Reparse = $false })
        if (-not $t.Dom) { $contas[$sid] = [pscustomobject]@{ Nome = ('usuario{0:0000}' -f $k); Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-$t.Dias); Origem = 'Local' } }
        if ($t.Dom) { $ad[$sid] = $t.AD }
        if ($t.Admin) { [void]$admins.Add($sid) }
        $esp[$t.Esperado]++
        # consulta ao AD é devida SÓ a conta de domínio com 270 dias ou mais e sem outra proteção (carregado/administrador)
        if ($t.Dom -and $t.Dias -ge 270 -and -not $t.Carregado -and -not $t.Admin) { $esp.ComAD[$sid] = $true }
    }
    $Script:MedPerfis = New-Object System.Collections.ArrayList; foreach ($p in $perfis) { [void]$Script:MedPerfis.Add($p) }
    $Script:MedPL = [pscustomobject]@{ Completo = $true; Erro = $null; Entradas = @($pl) }
    $Script:MedPastas = [pscustomobject]@{ Completo = $true; Erro = $null; Raiz = 'C:\Users'; Pastas = @($pastas) }
    $Script:MedContas = $contas; $Script:MedAD = $ad; $Script:MedAdmins = @($admins); $Script:MedEsperado = $esp
}
function Set-DublesMedidaT {
    $Script:Config = Get-DefaultConfig
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirSelecaoSemBackup = $true; $Script:Config.VersaoRegraSelecaoSemBackup = 1; $Script:Config.PermitirRemoverPerfilDominio = $true
    $Script:Estado.RunId = 'MEDIDA00710'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.DestrutivoBloqueado = $false
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-MEDIDA'; Usuario = 'operador'; Administrador = $true; UsuarioSID = "$MAQ-9001"; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'
                                          Sessoes = @(); SessoesCompleto = $true; SO = 'Windows 11 Pro'; Build = 26100; Geracao = 'Windows 11'; TipoIngresso = 'AD' }
    # F5 — relógio COERENTE: evidência temporal E relógio de parede na mesma âncora (o defeito da 7.9.0 deixava a parede real)
    Set-EvidenciaTemporalTeste -Utc $T0
    if ($Defeito -ne 'RelogioIncoerente') { $Script:RelogioFixoUtc = $T0 } else { $Script:RelogioFixoUtc = $null; Set-EvidenciaTemporalTeste -Utc $T0.AddDays(-2) }
    $Script:ChamadasADMedida = @{}; $Script:MutacoesMedida = New-Object System.Collections.ArrayList
    Set-Mock 'Get-CimInstance' { [CmdletBinding()] param([string]$ClassName, [string]$Filter)
        if ($ClassName -eq 'Win32_UserProfile') { if ("$Filter" -match "SID='([^']+)'") { $s = $Matches[1]; return @($Script:MedPerfis | Where-Object { $_.SID -eq $s }) }; return @($Script:MedPerfis) }
        if ($ClassName -eq 'Win32_UserAccount' -and "$Filter" -match "SID='([^']+)'") { $s = $Matches[1]; if ($Script:MedContas.ContainsKey($s)) { return @([pscustomobject]@{ SID = $s; Name = $Script:MedContas[$s].Nome }) } }
        return @() }
    Set-Mock 'Read-ProfileListRegistro' { $Script:MedPL }
    Set-Mock 'Read-PastasPerfisRaiz' { param($Raiz) $Script:MedPastas }
    Set-Mock 'Get-SidsAdministradores' { [pscustomobject]@{ Sids = @($Script:MedAdmins); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true } }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; $Script:MedContas }
    Set-Mock 'Get-MachineSid' { $MAQ }
    Set-Mock 'Get-DependenciasDeContas' { [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}; Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null }; Tarefas = [pscustomobject]@{ Nome = 'Tarefas'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } } }
    Set-Mock 'Get-MapaProcessosPorSid' { [pscustomobject]@{ Confiavel = $true; Mapa = @{}; Erro = $null } }
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) [pscustomobject]@{ Confiavel = $true; Processos = @(); Erro = $null } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) $true }
    Set-Mock 'Update-SessoesAmbiente' { [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
    Set-Mock 'Get-UltimoUsoPerfil' { param($Perfil, $ContasLocais) [pscustomobject]@{ UltimoUsoConfiavel = $Perfil.LastUseTime; FonteConfiavel = 'Win32_UserProfile.LastUseTime'; UltimoUsoAuxiliar = $null; FonteAuxiliar = 'nenhuma'; DataConservadora = $Perfil.LastUseTime; TemFonteConfiavel = $true; DiasInatividadeExato = 0; DiasInatividade = 0 } }
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    Set-Mock 'Test-CancelamentoSolicitado' { $false }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg)
        [pscustomobject]@{ Encontrado = $true; DominioSid = $DOM; DominioDns = 'empresa.exemplo'; Pdc = $Script:DCsMedida[0]; DCs = @($Script:DCsMedida | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = $false } })
                           Completo = $true; Origem = 'floresta'; Erros = @(); RaizFlorestaSid = $DOM; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = 1 } }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg)
        $Script:ChamadasADMedida[$Sid] = 1 + [int]$Script:ChamadasADMedida[$Sid]
        # conta comum: adminCount AUSENTE (como no AD real; ausente = sem veto)
        $ac = $null
        $o = if ($Script:MedAD[$Sid] -eq 'Ausente') { @() } else { @([pscustomobject]@{ Dn = "CN=$Sid"; Sam = 'c'; Guid = "g-$Sid"; SidObjeto = $Sid; SidHistorico = @(); Uac = '512'; LastLogonTimestamp = $null; Classes = @('user'); AdminCount = $ac; PrimaryGroupId = '513' }) }
        [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; Objetos = $o; Erro = $null } }
    # F5 — tokenGroups do MESMO objeto (objectSid igual ao do GUID consultado) sem grupo protegido: só Domain Users (513).
    # O dublê da 7.9.0 devolvia {Sucesso; Sids} — sem objectSid nem tokenGroups: o produto (corretamente) acusava AD_SID_DIVERGENTE
    if ($Defeito -ne 'PrivilegioIndeterminado') {
        Set-Mock 'Read-GruposTokenAD' { param($Servidor, $ObjectGuid, $TimeoutSeg) [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; TokenGroups = @("$DOM-513"); SidObjeto = ("$ObjectGuid" -replace '^g-', ''); Erro = $null } }
    } else { Set-Mock 'Read-GruposTokenAD' { param($Servidor, $ObjectGuid, $TimeoutSeg) [pscustomobject]@{ Sucesso = $true; Sids = @("$DOM-513"); Erro = $null } } }
    Use-Original 'Get-PrivilegioContaAD'
    # ESPIÕES no lugar de todo efeito (fluxos): o perfil sai só da lista FICTÍCIA
    Set-Mock 'Enter-BloqueioManutencao' { $true }
    Set-Mock 'Test-Administrator' { $true }
    Set-Mock 'Assert-CaminhoPerfil' { param($Caminho, $SidEsperado) $true }
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) [void]$Script:MutacoesMedida.Add("Nativo:$Arquivo"); [pscustomobject]@{ Codigo = 0; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    Set-Mock 'Backup-UserProfile' { param($Usuario, $Regra) [void]$Script:MutacoesMedida.Add("Backup:$($Usuario.SID)"); $true }
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) [void]$Script:MutacoesMedida.Add("Perfil:$($InputObject.SID)")
        foreach ($x in @($Script:MedPerfis | Where-Object { $_.SID -eq $InputObject.SID })) { [void]$Script:MedPerfis.Remove($x) } }
    Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) [void]$Script:MutacoesMedida.Add("Conta:$SID") }
    Set-Mock 'Stop-Process' { [CmdletBinding()] param($Id, [switch]$Force) [void]$Script:MutacoesMedida.Add('Processo') }
    Set-Mock 'Remove-UserProfileFallbackSafely' { param($CaminhoPerfil, $SidEsperado, [switch]$VinculoPreValidado, $Tipo) [void]$Script:MutacoesMedida.Add('Fallback'); [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0; Completo = $false } }
    Set-Mock 'Remove-OrphanProfileRegistry' { param($Usuario) $true }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $false }   # pastas e chaves FICTÍCIAS: nunca existem em disco
    Set-Mock 'Write-LinhasTela' { param($Linhas) }
    Set-Mock 'Show-LinhasPaginadas' { param($Linhas, $Titulo) }
    Set-Mock 'Get-DimensoesConsole' { ConvertTo-DimensoesConsole -LarguraJanela 120 -LarguraBuffer 120 -AlturaJanela 40 }
}
function Set-RespostasMedidaT { param([string[]]$R)
    $Script:FilaMedida = New-Object System.Collections.Queue; foreach ($x in $R) { $Script:FilaMedida.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) if ($Script:FilaMedida.Count) { $Script:FilaMedida.Dequeue() } else { 'X' } } }
function Invoke-FluxoMedidaT { param([string[]]$Respostas, [switch]$Simulacao)
    $Script:Estado.HistoricoPlanos.Clear(); $Script:RegistroOperacoes.Clear(); if ($Script:Estado.SelecoesSemBackup) { $Script:Estado.SelecoesSemBackup.Clear() }
    $Script:Estado.Simulacao = [bool]$Simulacao
    Set-RespostasMedidaT $Respostas
    $Script:NaoPausar = $false; $Script:Silencioso = $false
    try { & { Invoke-SelecaoSemBackup -Origem 'Medida' } *> $null } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true; $Script:Estado.Simulacao = $false }
    return $Script:Estado.SelecaoSemBackup }

function Test-InvariantesMedida {
    <# Trava F5: o cenário é o anunciado? Devolve {Aprovado, Falhas, Obtido}. Nada é cronometrado antes disto. #>
    param([string]$Cenario, $Plano, $Sessao = $null)
    $e = $Script:MedEsperado; $c = $Plano.Contadores; $f = New-Object System.Collections.ArrayList
    $ok = { param([bool]$Cond, [string]$Msg) if (-not $Cond) { [void]$f.Add($Msg) } }
    & $ok ([bool]$Plano.ReferenciaVigente) ('referência temporal NÃO vigente ({0}) — relógio da fixtura incoerente' -f $Plano.ReferenciaTemporal)
    & $ok ($Plano.Inventario.Perfis -eq @($Script:MedPL.Entradas).Count) ('inventário: {0} perfis, esperados {1}' -f $Plano.Inventario.Perfis, @($Script:MedPL.Entradas).Count)
    & $ok ($c.Ramo364 -eq $e.Ramo364) ('ramo 364: {0}, esperados {1}' -f $c.Ramo364, $e.Ramo364)
    & $ok ($c.Ramo270ForaAD -eq $e.Ramo270) ('ramo 270 fora do AD: {0}, esperados {1}' -f $c.Ramo270ForaAD, $e.Ramo270)
    & $ok ($c.Preservados -eq $e.Preservado) ('preservados: {0}, esperados {1}' -f $c.Preservados, $e.Preservado)
    & $ok ($c.Bloqueados -eq $e.Bloqueado) ('bloqueados: {0}, esperados {1}' -f $c.Bloqueados, $e.Bloqueado)
    & $ok ($c.Omitidos -eq $e.Omitido) ('omitidos: {0}, esperados {1}' -f $c.Omitidos, $e.Omitido)
    & $ok ($c.Indeterminados -eq 0) ('indeterminados: {0} (a fixtura não tem indeterminado: privilégio ou presença não verificáveis)' -f $c.Indeterminados)
    $m = New-ModeloSelecao -Itens @($Plano.Itens)
    $pre = @(Get-ItensSelecionados -Modelo $m).Count
    & $ok ($pre -eq ($e.Ramo364 + $e.Ramo270)) ('pré-seleção: {0}, esperada {1}' -f $pre, ($e.Ramo364 + $e.Ramo270))
    if ($pre -gt 0) { $null = Set-ItemSelecao -Modelo $m -Numeros @(1); & $ok (@(Get-ItensSelecionados -Modelo $m).Count -eq ($pre - 1)) 'desmarcar o item 1 não mudou a seleção' }
    $semAD = @($Script:ChamadasADMedida.Keys | Where-Object { -not $e.ComAD.ContainsKey($_) })
    $faltaAD = @($e.ComAD.Keys | Where-Object { -not $Script:ChamadasADMedida.ContainsKey($_) })
    & $ok ($semAD.Count -eq 0) ('consultas ao AD sem necessidade: {0} conta(s)' -f $semAD.Count)
    & $ok ($faltaAD.Count -eq 0) ('contas sem a consulta ao AD devida: {0}' -f $faltaAD.Count)
    if ($Sessao) {
        $cs = $Sessao.Plano.Contadores; $sel = @($Sessao.SelecaoFinal).Count
        if ($Cenario -eq 'Simulacao') { & $ok (($cs.Simulados -eq $sel) -and ($cs.Removidos -eq 0)) ('simulação: simulados {0}, removidos {1}, selecionados {2}' -f $cs.Simulados, $cs.Removidos, $sel) }
        else { & $ok (($cs.Removidos -eq $sel) -and ($cs.Abortados -eq 0) -and ($cs.Falhas -eq 0)) ('efeitos fictícios: removidos {0}, abortados {1}, falhas {2}, selecionados {3}' -f $cs.Removidos, $cs.Abortados, $cs.Falhas, $sel) }
        & $ok (@($Script:MutacoesMedida | Where-Object { $_ -like 'Conta:*' -or $_ -eq 'Processo' -or $_ -like 'Nativo:*' -or $_ -like 'Backup:*' }).Count -eq 0) 'conta removida, processo encerrado, comando nativo ou backup num fluxo da seleção sem backup'
        $efeitos = @($Script:MutacoesMedida | Where-Object { $_ -like 'Perfil:*' }).Count
        if ($Cenario -eq 'Simulacao') { & $ok ($efeitos -eq 0) ('simulação com {0} remoção(ões) de perfil' -f $efeitos) } else { & $ok ($efeitos -eq $sel) ('efeitos fictícios: {0} remoção(ões) de perfil no espião, selecionados {1}' -f $efeitos, $sel) }
        & $ok ($sel -eq ($e.Ramo364 + $e.Ramo270)) ('seleção final: {0}, esperada {1}' -f $sel, ($e.Ramo364 + $e.Ramo270))
    }
    return [pscustomobject][ordered]@{ Aprovado = ($f.Count -eq 0); Falhas = @($f)
        Obtido = [ordered]@{ Ramo364 = $c.Ramo364; Ramo270ForaAD = $c.Ramo270ForaAD; Preservados = $c.Preservados; Bloqueados = $c.Bloqueados; Omitidos = $c.Omitidos; Indeterminados = $c.Indeterminados
                             PreSelecionados = $pre; ContasComConsultaAD = @($Script:ChamadasADMedida.Keys).Count; ConsultasAD = (@($Script:ChamadasADMedida.Values) | Measure-Object -Sum).Sum } }
}
function Measure-CasoT { param([scriptblock]$Bloco, [int]$Rep, [scriptblock]$Preparar = $null)
    $t = New-Object System.Collections.ArrayList
    if ($Preparar) { $null = & $Preparar }
    [GC]::Collect(); $m0 = [GC]::GetTotalMemory($true)
    $null = & $Bloco
    $mem = [Math]::Max(0, [GC]::GetTotalMemory($false) - $m0)
    for ($i = 0; $i -lt $Rep; $i++) {
        if ($Preparar) { $null = & $Preparar }
        $sw = [Diagnostics.Stopwatch]::StartNew(); $null = & $Bloco; $sw.Stop(); [void]$t.Add($sw.Elapsed.TotalMilliseconds) }
    $o = @($t | Sort-Object); $med = if ($o.Count % 2) { $o[[int][Math]::Floor($o.Count / 2)] } else { ($o[$o.Count / 2 - 1] + $o[$o.Count / 2]) / 2 }
    $avg = ($o | Measure-Object -Average).Average; $dp = [Math]::Sqrt((($o | ForEach-Object { ($_ - $avg) * ($_ - $avg) }) | Measure-Object -Sum).Sum / [Math]::Max(1, $o.Count - 1))
    [pscustomobject][ordered]@{ MedianaMs = [Math]::Round($med, 1); MinMs = [Math]::Round($o[0], 1); MaxMs = [Math]::Round($o[-1], 1); DesvioMs = [Math]::Round($dp, 1); Execucoes = $o.Count; MemoriaKB = [Math]::Round($mem / 1KB, 0) }
}
function Get-AvaliacaoMedidaT { $Script:Estado.HistoricoPlanos.Clear(); $Script:RegistroOperacoes.Clear(); Get-AvaliacaoSelecaoSemBackup -ConsultarAD -Origem 'Medida' }
# 7.12 (R4) — tempo INCLUSIVO por etapa de UM fluxo: cada função da etapa ganha um invólucro com o MESMO bloco de parâmetros
# (o executor confere os parâmetros da revalidação) que soma o tempo e chama a original; restaurado ao final, sempre
$Script:EtapasFuncoesMedida = [ordered]@{ Coleta = @('Get-AvaliacaoSelecaoSemBackup'); Revalidacao = @('Invoke-RevalidacaoImediata'); Decisao = @('Get-DecisaoPoliticaPerfil')
                                          PosCondicao = @('Get-PosCondicaoPerfil', 'Test-PosCondicaoExclusaoPerfil') }
function Measure-EtapasFluxoT { param([scriptblock]$Preparar, [scriptblock]$Fluxo)
    $Script:EtapasMsT = [ordered]@{}; foreach ($k in $Script:EtapasFuncoesMedida.Keys) { $Script:EtapasMsT[$k] = 0.0 }
    $Script:OrigEtapaT = @{}
    $null = & $Preparar
    try {
        foreach ($k in $Script:EtapasFuncoesMedida.Keys) { foreach ($fn in $Script:EtapasFuncoesMedida[$k]) {
            $item = Get-Item -LiteralPath "function:$fn" -ErrorAction SilentlyContinue
            if (-not $item) { continue }
            $Script:OrigEtapaT[$fn] = $item.ScriptBlock
            $pb = if ($item.ScriptBlock.Ast.Body.ParamBlock) { $item.ScriptBlock.Ast.Body.ParamBlock.Extent.Text } else { 'param()' }
            $corpo = "{0}`n`$sw = [Diagnostics.Stopwatch]::StartNew(); try {{ & `$Script:OrigEtapaT['{1}'] @PSBoundParameters }} finally {{ `$Script:EtapasMsT['{2}'] += `$sw.Elapsed.TotalMilliseconds }}" -f $pb, $fn, $k
            Set-Item -Path "function:script:$fn" -Value ([scriptblock]::Create($corpo)) } }
        $null = & $Fluxo
    } finally { foreach ($fn in @($Script:OrigEtapaT.Keys)) { Set-Item -Path "function:script:$fn" -Value $Script:OrigEtapaT[$fn] } }
    $o = [ordered]@{}; foreach ($k in $Script:EtapasMsT.Keys) { $o[$k] = [Math]::Round($Script:EtapasMsT[$k], 1) }
    return [pscustomobject]$o }

$resultados = New-Object System.Collections.ArrayList
$reprovados = New-Object System.Collections.ArrayList
Write-Host ("Medindo — PowerShell {0}, {1} repetição(ões) (fluxos: {2}), alvos: {3}, cenários: {4} — código {5}" -f $PSVersionTable.PSVersion, $Repeticoes, $RepeticoesFluxo, ($listaN -join ', '), ($listaC -join ', '), $Script:CodigoMedidoSha.Substring(0, 12)) -ForegroundColor Cyan
foreach ($cen in $listaC) {
    foreach ($n in $listaN) {
        $base = if ($cen -in @('Misto', 'Simulacao', 'EfeitosFicticios')) { 'Misto' } else { $cen }
        New-CenarioMedidaT -N $n -Cenario $base; Set-DublesMedidaT
        $r = [ordered]@{ Cenario = $cen; Alvos = $n }
        # ---- TRAVA: o cenário é conferido uma vez, ANTES de qualquer cronômetro ----
        $pl = Get-AvaliacaoMedidaT
        $sess = $null
        if ($cen -eq 'Simulacao') { $sess = Invoke-FluxoMedidaT -Respostas @('C', '') -Simulacao }
        elseif ($cen -eq 'EfeitosFicticios') { $sel = $Script:MedEsperado.Ramo364 + $Script:MedEsperado.Ramo270; $sess = Invoke-FluxoMedidaT -Respostas @('C', ('EXCLUIR {0}' -f $sel)) }
        $inv = Test-InvariantesMedida -Cenario $cen -Plano $pl -Sessao $sess
        $r.Invariantes = $inv
        if (-not $inv.Aprovado) {
            [void]$reprovados.Add(('{0}/{1}: {2}' -f $cen, $n, ($inv.Falhas -join ' | ')))
            Write-Host ("  {0,-17} {1,5} alvos: CENÁRIO REPROVADO — {2}" -f $cen, $n, ($inv.Falhas -join ' | ')) -ForegroundColor Red
            continue
        }
        if ($SomenteInvariantes) { Write-Host ("  {0,-17} {1,5} alvos: cenário conferido ({2})" -f $cen, $n, (($inv.Obtido.GetEnumerator() | ForEach-Object { '{0}={1}' -f $_.Key, $_.Value }) -join ', ')) -ForegroundColor Green; [void]$resultados.Add([pscustomobject]$r); continue }
        if ($cen -in @('Misto', 'Bloqueados')) {
            New-CenarioMedidaT -N $n -Cenario $base; Set-DublesMedidaT
            $r.Inventario = Measure-CasoT -Rep $Repeticoes { Merge-InventarioPerfis -Cim $Script:MedPerfis -ProfileList $Script:MedPL -Pastas $Script:MedPastas -Raiz 'C:\Users' }
            $r.Avaliacao = Measure-CasoT -Rep $Repeticoes { Get-AvaliacaoMedidaT }
            $pl = Get-AvaliacaoMedidaT
            $r.Modelo = Measure-CasoT -Rep $Repeticoes { $m = New-ModeloSelecao -Itens @($pl.Itens); $null = Set-ItemSelecao -Modelo $m -Numeros @(Expand-ComandoSelecao -Texto ('1-{0}' -f $n) -Max $n); Set-SelecaoTodos -Modelo $m -Marcar $false; $null = Merge-SelecaoReconsulta -Modelo $m -Itens @($pl.Itens) }
            # 1º desenho (modelo novo, sem nada memorizado) e REDESENHO (mesmo modelo: o que acontece a cada tecla)
            $r.Tela = Measure-CasoT -Rep $Repeticoes { $m = New-ModeloSelecao -Itens @($pl.Itens); Add-LinhasSeletorSemBackup -Modelo $m -Plano $pl -Largura 120 -Altura 40 }
            $mTela = New-ModeloSelecao -Itens @($pl.Itens); $null = Add-LinhasSeletorSemBackup -Modelo $mTela -Plano $pl -Largura 120 -Altura 40
            $r.Redesenho = Measure-CasoT -Rep $Repeticoes { $null = Set-ItemSelecao -Modelo $mTela -Numeros @(1); Add-LinhasSeletorSemBackup -Modelo $mTela -Plano $pl -Largura 120 -Altura 40 }
        } else {
            $resp = if ($cen -eq 'Simulacao') { @('C', '') } else { @('C', ('EXCLUIR {0}' -f ($Script:MedEsperado.Ramo364 + $Script:MedEsperado.Ramo270))) }
            $prep = { New-CenarioMedidaT -N $n -Cenario 'Misto'; Set-DublesMedidaT }
            $r.Fluxo = Measure-CasoT -Rep $RepeticoesFluxo -Preparar $prep { Invoke-FluxoMedidaT -Respostas $resp -Simulacao:($cen -eq 'Simulacao') }
            # 7.12 (R4) — uma execução INSTRUMENTADA à parte (fora das cronometradas): tempo inclusivo por etapa
            $r.EtapasMs = Measure-EtapasFluxoT -Preparar $prep -Fluxo { Invoke-FluxoMedidaT -Respostas $resp -Simulacao:($cen -eq 'Simulacao') }
        }
        # relatório: Misto — a avaliação vira uma sessão "concluída" fabricada; fluxos — a sessão REAL do fluxo
        if ($cen -ne 'Bloqueados') {
            if ($cen -eq 'Misto') {
                foreach ($i in @($pl.Itens | Where-Object { $_.Elegivel })) { $i.Selecionado = $true; $i.Acao = 'Removido'; $i.PosCondicao = [pscustomobject]@{ PerfilAusente = $true; PastaAusente = $true; ChaveAusente = $true; ContaAusente = $null; Completa = $true } }
                $Script:Estado.SelecoesSemBackup.Clear(); [void]$Script:Estado.SelecoesSemBackup.Add([pscustomobject]@{ Plano = $pl; Natureza = 'Real'; PreSelecao = @($pl.Itens | Where-Object { $_.PreSelecionado } | ForEach-Object { $_.Chave }); SelecaoFinal = @(); Confirmacao = 'Confirmada'; OperationId = 'MEDIDA-OP001'; Origem = 'Medida' })
            } else { New-CenarioMedidaT -N $n -Cenario 'Misto'; Set-DublesMedidaT; $null = Invoke-FluxoMedidaT -Respostas $resp -Simulacao:($cen -eq 'Simulacao') }
            $Script:Estado.Inicio = Get-Date
            $tam = @{}
            $r.Relatorio = Measure-CasoT -Rep $Repeticoes {
                $Script:Estado.Fechamento = $null; $Script:Estado.FechamentoCanonico = $null; $Script:Estado.FechamentoSha256 = $null
                $s = Close-SnapshotExecucao
                $j = ConvertTo-ObjetoRelatorioJson -Snapshot $s | ConvertTo-Json -Depth 20
                $h = ConvertTo-RelatorioHtml -Snapshot $s
                $tam.Json = [Text.Encoding]::UTF8.GetByteCount($j); $tam.Html = [Text.Encoding]::UTF8.GetByteCount($h) }
            $r.JsonKB = [Math]::Round($tam.Json / 1KB, 0); $r.HtmlKB = [Math]::Round($tam.Html / 1KB, 0)
            # 7.12 (R4) — as três etapas do relatório À PARTE: fechamento do snapshot; JSON e HTML do MESMO snapshot fechado
            $r.RelatorioSnapshot = Measure-CasoT -Rep $Repeticoes { $Script:Estado.Fechamento = $null; $Script:Estado.FechamentoCanonico = $null; $Script:Estado.FechamentoSha256 = $null; $null = Close-SnapshotExecucao }
            $sFix = Close-SnapshotExecucao
            $r.RelatorioJson = Measure-CasoT -Rep $Repeticoes { $null = (ConvertTo-ObjetoRelatorioJson -Snapshot $sFix | ConvertTo-Json -Depth 20) }
            $r.RelatorioHtml = Measure-CasoT -Rep $Repeticoes { $null = ConvertTo-RelatorioHtml -Snapshot $sFix }
        }
        [void]$resultados.Add([pscustomobject]$r)
        $txt = if ($r.Contains('Fluxo')) { 'fluxo {0} ms (mín {1}, máx {2})' -f $r.Fluxo.MedianaMs, $r.Fluxo.MinMs, $r.Fluxo.MaxMs } else { 'inventário {0} ms · avaliação {1} ms · modelo {2} ms · tela {3} ms · redesenho {4} ms' -f $r.Inventario.MedianaMs, $r.Avaliacao.MedianaMs, $r.Modelo.MedianaMs, $r.Tela.MedianaMs, $r.Redesenho.MedianaMs }
        if ($r.Contains('EtapasMs')) { $txt += (' [coleta {0} · revalidação {1} · decisão {2} · pós-condição {3} ms, inclusivos]' -f $r.EtapasMs.Coleta, $r.EtapasMs.Revalidacao, $r.EtapasMs.Decisao, $r.EtapasMs.PosCondicao) }
        if ($r.Contains('Relatorio')) { $txt += (' · relatório {0} ms (snapshot {3} · JSON {4} · HTML {5}) · JSON {1} KB · HTML {2} KB' -f $r.Relatorio.MedianaMs, $r.JsonKB, $r.HtmlKB, $r.RelatorioSnapshot.MedianaMs, $r.RelatorioJson.MedianaMs, $r.RelatorioHtml.MedianaMs) }
        Write-Host ("  {0,-17} {1,5} alvos: {2}" -f $cen, $n, $txt)
    }
}
Remove-SandboxTmp
if ($reprovados.Count) {
    Write-Host ("MEDIÇÃO INTERROMPIDA: {0} cenário(s) reprovado(s) nas travas — nenhum tempo publicado." -f $reprovados.Count) -ForegroundColor Red
    foreach ($x in $reprovados) { Write-Host "  $x" -ForegroundColor Red }
    exit 3
}
$pico = [Math]::Round([Diagnostics.Process]::GetCurrentProcess().PeakWorkingSet64 / 1MB, 1)
$saida = [pscustomobject][ordered]@{ Ferramenta = 'Measure-Desempenho'; VersaoFerramenta = '7.12.0'; CodigoMedido = [ordered]@{ Versao = $Script:Versao; CodigoSha256 = $Script:CodigoMedidoSha; Entrada = (Split-Path -Leaf (Split-Path -Parent $ScriptPath)); ArquivosModulo = $Script:ModuloMedido; RegioesDivergentes = @($Script:RegioesDivergentesMedida) }
                                     Ambiente = $Script:AmbienteMedida; Repeticoes = $Repeticoes; RepeticoesFluxo = $RepeticoesFluxo; SomenteInvariantes = [bool]$SomenteInvariantes
                                     DataUtc = (Get-Date).ToUniversalTime().ToString('o'); Observacao = 'AD, perfis, contas e processos SIMULADOS (respostas instantâneas): custo local do processo, não de rede. Cenários conferidos pelas travas antes de medir.'
                                     # 7.12 (R4) — o que cada número de memória É, e o teto das quantidades
                                     Memoria = [ordered]@{ Heap = 'MemoriaKB de cada medida = variação APROXIMADA do heap gerenciado ([GC]::GetTotalMemory) depois de UMA execução — não é o pico do processo nem a memória nativa'
                                                           PicoProcessoMB = $pico; NotaPico = 'pico do conjunto de trabalho (PeakWorkingSet64) do PROCESSO da medição inteiro (carga do código, todas as quantidades e cenários): limite superior, não o custo de um cenário' }
                                     TetoQuantidades = 'até 100000 alvos por quantidade: teto OPERACIONAL desta ferramenta (fixturas inteiras em memória e tempo de medição), não um limite funcional do produto'
                                     Etapas = 'RelatorioSnapshot/RelatorioJson/RelatorioHtml: as três partes do Relatorio medidas à parte (mesmo snapshot fechado); EtapasMs: tempo INCLUSIVO numa execução instrumentada à parte (aninhadas contam nas duas)'
                                     Resultados = @($resultados) }
if ($ArquivoResultado) { [IO.File]::WriteAllText($ArquivoResultado, ($saida | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding($false))); Write-Host "Resultado: $ArquivoResultado" -ForegroundColor Gray }
exit 0
