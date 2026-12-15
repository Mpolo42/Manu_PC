#Requires -Version 5.1
<# Safe standalone refinement checks. Models, synthetic identities and history;
   no Windows/AD collection, maintenance, account changes or network. Gate suite: objects and fixtures. #>
param(
 [string]$Root=(Split-Path -Parent $PSScriptRoot),
 [string]$Output='',
 [string]$ScriptPath='',
 [string]$ArquivoResultado,
 [switch]$Detalhado
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Harness.ps1')
$Script:H.Suite='Refino730';$Script:H.Detalhado=[bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('UI') -Solicitados @('UI')
if($ScriptPath){$ScriptPath=[IO.Path]::GetFullPath($ScriptPath);$Root=Split-Path -Parent $ScriptPath}else{$ScriptPath=Join-Path $Root 'Manutencao-Windows.ps1'}
# A analise do harness valida o carregamento antes de importar o modulo com os modelos.
$planoImportacao730=Get-PlanoImportacao -Caminho $ScriptPath
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico): até a 7.3.5 vale o contrato antigo
# (Test-ReleaseAtualDesde e Get-OpcoesMenuContrato, do Harness; o bloco do módulo recebe os dois por parâmetro)
$Script:Desde736=Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
$Script:OpcoesMenuT=@(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)
# 7.3.7 — sem -Output, a pasta é da PRÓPRIA suíte (nome com GUID no TEMP) e é apagada no fim, também quando a suíte
# aborta (antes ficava uma mw-refino730-* por execução); com -Output, a pasta fica com quem a pediu
$Script:SaidaPropria730=-not $Output
if(-not $Output){$Output=Join-Path $env:TEMP ('mw-refino730-'+[guid]::NewGuid().ToString('N'))}
function Remove-SaidaPropria730 {
 if($Script:SaidaPropria730 -and ((Split-Path -Leaf $Output) -match '^mw-refino730-[0-9a-f]{32}$') -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Output)){
  Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Output -Recurse -Force -ErrorAction SilentlyContinue}
}
trap {Remove-SaidaPropria730;break}
[IO.Directory]::CreateDirectory($Output)|Out-Null
$m=Import-Module (Join-Path $Root 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1') -Force -PassThru
try {
 $result=& $m {
  param($Out,$Objetos730,$Desde736,$OpcoesMenu736)
  . $Objetos730
  $cases=New-Object System.Collections.ArrayList
  $check={param($Id,$Name,[bool]$Pass) [void]$cases.Add([pscustomobject]@{Id=$Id;Nome=$Name;Resultado=$(if($Pass){'PASS'}else{'FAIL'})})}
  $Script:Config=Get-DefaultConfig;$Script:Interface='Tecnico';$Script:Estado.ModoEfetivo='Interativo';$Script:Estado.RunId='DEMONSTRACAO_FICTICIA_730'
  $Script:Estado.Inicio=[datetime]'2026-10-14T12:00:00';$Script:Estado.Termino=[datetime]'2026-10-14T12:02:44'
  $Script:Estado.LogFile=Join-Path $Out 'FICTICIO.log'
  $Script:Ambiente=[pscustomobject]@{Computador='PC-EXEMPLO';Geracao='Windows 11';SO='Windows ficticio';Build=1;Administrador=$true;PartOfDomain=$true;EntraJoined=$false;IngressoVerificado=$true;DominioDNS='maquina.exemplo';TipoIngresso='AD'}
  $Script:Estado.Identidade=[pscustomobject]@{Mesma=$false;Sessao=[pscustomobject]@{Status='Verificada';Conta='EMPRESA\maria.exemplo';Dominio='EMPRESA'};Execucao=[pscustomobject]@{Status='Verificada';Conta='SUPORTE\operador.exemplo';Representacao=$false}}
  function script:Write-Log {param($Mensagem,$Nivel,[switch]$SemConsole)}
  function script:Get-SegundosMonotonicos {100.0}
  function script:Get-CimInstance {throw 'GUARD: no real CIM'}
  function script:Invoke-NativeCommand {throw 'GUARD: no native process'}
  function script:Get-UserProfiles {throw 'GUARD: no Windows inventory'}
  function script:Remove-LocalUser {throw 'GUARD: no account changes'}
  function script:Remove-CimInstance {throw 'GUARD: no profile changes'}
  function script:Invoke-WebRequest {throw 'GUARD: no network'}
  $sid='S-1-5-21-111-222-333-1201'
  $newItem={param($Name,$Action)
   [pscustomobject]@{Nome=$Name;SID=$sid;Caminho='C:\Users\FICTICIO';Tipo='Local';SemPerfil=$false;Estado='Autorizado';Regra='SemBackupSelecao';RegraRotulo='364/270 dias';Backup='Nao';UltimoUsoLocalUtc='2025-01-01T00:00:00Z';Motivos=@('EVIDENCIA FICTICIA');Acao=$Action;Revalidacao='Aprovada';ResultadoExecucao=$null;PosCondicao=$null}
  }
  $newPlan={param($Id,$Item)
   [pscustomobject]@{OperationId=$Id;Escopo='SemBackupSelecao';Modo='Remocao';Origem='FICTICIO';Itens=@($Item);Contadores=(Get-ContadoresPlano @($Item));StatusConsultaAD='NaoConsultada';ADConsultado=$false;ColetadaEmSeg=90;InicioParedeUtc='2026-10-14T12:00:00Z'}
  }
  $p1=& $newPlan 'EXEMPLO-OP001' (& $newItem 'OperacaoUm' 'Removido')
  $erroSim='Erro (simula'+[char]0xe7+[char]0xe3+'o, etapa Efeito)'
  $p2=& $newPlan 'EXEMPLO-OP002' (& $newItem 'OperacaoDois' $erroSim)
  $copy=Copy-ObjetoProfundo $p2;$copy.Itens[0].Nome='OperacaoDoisCopiaAtual'
  [void]$Script:Estado.HistoricoPlanos.Add($p1);[void]$Script:Estado.HistoricoPlanos.Add($p2)
  $Script:Estado.PoliticasPerfis=$copy
  $unique=@(Get-PlanosUnicosRelatorio @($p1,$p2,$copy))
  & $check 'U01' 'Same OperationId keeps one operation with current copy' ($unique.Count -eq 2 -and $unique[1].Itens[0].Nome -eq 'OperacaoDoisCopiaAtual')
  & $check 'U02' 'Same SID in two OperationIds preserves both historical actions' ($unique[0].Itens[0].SID -eq $unique[1].Itens[0].SID -and $unique[0].Itens[0].Acao -ne $unique[1].Itens[0].Acao)
  $legacy=[pscustomobject]@{Itens=@()};$legacyCopy=[pscustomobject]@{Itens=@()}
  & $check 'U03' 'No OperationId merges only same reference, not unrelated legacy records' (@(Get-PlanosUnicosRelatorio @($legacy,$legacy,$legacyCopy)).Count -eq 2)
  $caseId=Copy-ObjetoProfundo $p1;$caseId.OperationId='exemplo-op001'
  & $check 'U04' 'OperationId comparison is ordinal and case sensitive' (@(Get-PlanosUnicosRelatorio @($p1,$caseId)).Count -eq 2)
  & $check 'C01' 'HTML generation is enabled in default configuration' ($Script:Config.GerarRelatorioHtml -eq $true)
  Set-StatusModulo -Nome 'Verificacao ficticia' -Status PARCIAL -Realizado $false -Efeito Parcial -EfeitosConfirmados 1 -EfeitosNaoRealizados 1 -Motivo 'EVIDENCIA FICTICIA'
  $Script:Estado.StatusFinal='SUCESSO PARCIAL';$Script:Estado.ExitCodeFinal=4
  $s=Close-SnapshotExecucao -Duracao ([pscustomobject]@{Segundos=164;Texto='2 min 44 s';Fonte='Monotonico'})
  & $check 'S01' 'Snapshot has two OperationIds and preserved legacy last-plan field' ($s.Planos.Count -eq 2 -and $s.PoliticasPerfis.OperationId -eq 'EXEMPLO-OP002')
  $can=ConvertTo-TextoCanonicoSnapshot (Get-SnapshotFechado)
  $copy.Itens[0].Nome='PRODUCER_CHANGED';$s.Contexto.Computador='CONSUMER_CHANGED'
  & $check 'S02' 'Closed snapshot remains detached from producer and consumer' ($can -ceq (ConvertTo-TextoCanonicoSnapshot (Get-SnapshotFechado)))
  $s=Get-SnapshotFechado
  $s.Codigo.ScriptHash='FICTICIO-SEM-HASH-DE-PRODUCAO'
  $s.Resultado.Motivos=@('MOTIVO FICTICIO DUPLICADO','MOTIVO FICTICIO DUPLICADO')
  $pending=@(Get-PendenciasRelatorio $s)
  & $check 'H01' 'Pending messages deduplicated without mutating raw reasons' (@($pending|Where-Object{$_ -eq 'MOTIVO FICTICIO DUPLICADO'}).Count -eq 1 -and $s.Resultado.Motivos.Count -eq 2)
  $s.Planos+=Copy-ObjetoProfundo $s.Planos[1]
  $html=ConvertTo-RelatorioHtml $s
  & $check 'H02' 'Legacy repeated last plan renders two rows, same SID history retained' ([regex]::Matches($html,'<tr data-grupo=').Count -eq 2 -and $html.Contains('EXEMPLO-OP001') -and $html.Contains('EXEMPLO-OP002'))
  & $check 'H03' 'Summary has a single identity block and a single pending list' ([regex]::Matches($html,'Conta da sess'+[char]0xe3+'o:').Count -eq 1 -and [regex]::Matches($html,'id="pendencias"').Count -eq 1 -and [regex]::Matches($html,'<li>MOTIVO FICTICIO DUPLICADO</li>').Count -eq 1)
  $inline=[regex]::Match($html,'(?s)<script>(.*?)</script>').Groups[1].Value
  $sha=[Security.Cryptography.SHA256]::Create();try{$hash=[Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($inline)))}finally{$sha.Dispose()}
  & $check 'H04' 'Inline JavaScript hash matches CSP' ($html.Contains('sha256-'+$hash))
  $bad=Copy-ObjetoProfundo $s;$bad.Contexto.Computador='<img src=x onerror=alert(1)>';$bad.Erros=@('<script>malicioso()</script>')
  $escaped=ConvertTo-RelatorioHtml $bad
  & $check 'H05' 'Untrusted names/errors are escaped, not executable HTML' ($escaped.Contains('&lt;img src=x onerror=alert(1)&gt;') -and -not $escaped.Contains('<script>malicioso()</script>'))
  & $check 'H06' 'Attention and simulated nature remain independent in markup' ($html.Contains('data-atencao="sim"') -and $html.Contains('data-natureza="simulada"'))
  $ids=@([regex]::Matches($html,'\bid="([^"]+)"')|ForEach-Object{$_.Groups[1].Value});$missing=@([regex]::Matches($html,'href="#([^"]+)"')|Where-Object{$ids -notcontains $_.Groups[1].Value})
  & $check 'H07' 'Every local navigation link resolves to one section' ($missing.Count -eq 0 -and @($ids|Group-Object|Where-Object{$_.Count -gt 1}).Count -eq 0)
  $step=Copy-ObjetoProfundo $s;$step.Modulos[0].ProximoPasso='PASSO FICTICIO UNICO'
  $stepHtml=ConvertTo-RelatorioHtml $step
  & $check 'H08' 'Module next step is written once and module links to pending section' ([regex]::Matches($stepHtml,'PASSO FICTICIO UNICO').Count -eq 1 -and $stepHtml.Contains('href="#pendencias">Pr'))
  foreach($status in @('SUCESSO','SUCESSO PARCIAL','FALHA','CANCELADO')) {
   $empty=Copy-ObjetoProfundo $s;$empty.Planos=@();$empty.Operacoes=@();$empty.Selecao=@();$empty.Modulos=@();$empty.Resultado.Motivos=@();$empty.Resultado.Status=$status;$empty.Metricas.Efeitos.Desconhecidos=0
   $emptyHtml=ConvertTo-RelatorioHtml $empty
   & $check ('E'+$status.Replace(' ','')) 'Empty execution preserves status and explicit empty sections' ($emptyHtml.Contains($status) -and $emptyHtml.Contains('Nenhuma pend') -and $emptyHtml.Contains('Nenhuma etapa registrada') -and $emptyHtml.Contains('Nenhum m'))
  }
  & $check 'H09' 'Print defines paper and ink independently from dark preference' ($html.Contains('@media print{:root{color-scheme:light;--bg:#fff;--paper:#fff;--text:#111;'))
  & $check 'H10' 'Filters are optional, keyboard focus is visible and report has no remote resources' ($html.Contains('.filtros{display:none;') -and $html.Contains('input:focus-visible') -and -not [regex]::IsMatch($html,'(?i)(?:src|href)="(?:https?:)?//'))
  $Script:Estado.PoliticasPerfis=$null;$Script:Estado.SelecaoSemBackup=$null
  $cab=Get-ModeloCabecalhoAtual;$painel=Get-ModeloPainelAtual;$menu=Get-ModeloMenuAtual;$politicas=Get-ModeloPoliticasAtual
  $panels=@()
  foreach($size in @(@(80,25),@(120,40),@(50,20),@(40,10),@(30,15))) {
   $t=Format-TelaPrincipal -Cabecalho $cab -Painel $painel -Menu $menu -Politicas $politicas -Largura $size[0] -Altura $size[1]
   $widths=@(foreach($line in @($t.Linhas)){$n=0;foreach($seg in @($line)){$n+=Get-LarguraExibicao $seg.T};$n})
   $max=($widths|Measure-Object -Maximum).Maximum
   $panels+=[pscustomobject]@{Largura=$size[0];Altura=$size[1];Layout=$t.Layout;Nivel=$t.Nivel;Paginas=@($t.Paginas).Count;Excede=$t.Excede;MaxColunas=$max;Linhas=@($t.Linhas);PaginasLinhas=@($t.Paginas)}
   # 7.3.1 — o numero da opcao pode vir no estilo do painel de referencia ("[ 1]", "[14]"): conta o numero sem os colchetes
   $renderedNumbers=@(foreach($line in @($t.Linhas)){foreach($seg in @($line)){$nn=($seg.T.Trim() -replace '^\[ ?(\d{1,2})\]$','$1');if($nn -match '^(?:[0-9]|1[0-4])$'){$nn}}})
   # 7.3.6+: o menu vai de 0 a 16 (15 Rede, 16 Impressão): os números "[n]" da tela são EXATAMENTE os do contrato (nenhum faltando,
   # nenhum a mais); antes da 7.3.6, os 15 números 0-14
   $numsOk=if($Desde736){$renderedAll=@(@(foreach($line in @($t.Linhas)){foreach($seg in @($line)){$nn=($seg.T.Trim() -replace '^\[ ?(\d{1,2})\]$','$1');if($nn -match '^\d{1,2}$'){[int]$nn}}})|Sort-Object -Unique);(($renderedAll -join ',') -eq (@($OpcoesMenu736) -join ','))}else{@($renderedNumbers|Select-Object -Unique).Count -eq 15}
   # 7.3.6+: em 80x25 a tela PAGINA (medido: 27 linhas no nível 8, 2 páginas; na 7.3.5 cabia em 24 linhas) — afirmado aqui para o
   # F80 não sumir em silêncio se 80x25 voltar a caber
   $pag80Ok=if($Desde736 -and $size[0] -eq 80 -and $size[1] -eq 25){@($t.Paginas).Count -ge 2}else{$true}
   & $check ('P'+$size[0]) ('Panel renderer keeps width and every menu number 0-14 (7.3.6+: exactly 0-16'+$(if($size[0] -eq 80 -and $size[1] -eq 25){'; 80x25 paginates, so F80 exists'}else{''})+')') ($max -le ($t.Largura-1) -and $numsOk -and $pag80Ok)
   if(@($t.Paginas).Count) {
    $pageLines=@(foreach($pg in @($t.Paginas)){foreach($line in @($pg)){if(@($line|Where-Object{$_.T -match '^\s*\[P.gina \d+/\d+\]'}).Count){break};,$line}})
    $pageOptions=@(Get-OpcoesMenuTela -Linhas $pageLines)
    # 7.3.6+: com as duas linhas a mais do menu, 80x25 também pagina (F80); nas páginas, as duas identidades e CADA número do
    # contrato (0-16) exatamente uma vez; antes da 7.3.6, os 15 números 0-14
    $pageNumsOk=if($Desde736){((@(@($pageOptions|ForEach-Object{[int]$_.Numero})|Sort-Object) -join ',') -eq (@($OpcoesMenu736) -join ','))}else{@($pageOptions|Select-Object -ExpandProperty Numero -Unique).Count -eq 15}
    & $check ('F'+$size[0]) 'Pagination preserves both identities and every menu number (7.3.6+: 0-16, each once)' ((Test-TextoEmPedacos -Linhas $pageLines -Texto 'EMPRESA\maria.exemplo') -and (Test-TextoEmPedacos -Linhas $pageLines -Texto 'SUPORTE\operador.exemplo') -and $pageNumsOk)
   }
   $versions=(@(foreach($line in @($t.Linhas)){foreach($seg in @($line)){[regex]::Matches("$($seg.T)",[regex]::Escape('v'+$Script:Versao)).Count}})|Measure-Object -Sum).Sum
   & $check ('V'+$size[0]) 'Full version occurs once in normal header objects' ($versions -eq 1 -or $size[0] -lt $Script:TelaLarguraMinima)
  }
  $syntheticLines=@(0..17|ForEach-Object{,@(New-SegmentoTela ('FICTICIO-LINHA-{0:00}' -f $_) 'Padrao')})
  $smallPages=Split-TelaEmPaginas -Linhas $syntheticLines -Fixas 8 -Altura 10 -Largura 40
  $smallLines=@(foreach($pg in @($smallPages)){foreach($ln in @($pg)){,$ln}})
  & $check 'PF01' 'Header too tall to repeat still appears in paginated flow' (@(0..17|Where-Object{-not (Test-TextoEmPedacos -Linhas $smallLines -Texto ('FICTICIO-LINHA-{0:00}' -f $_))}).Count -eq 0)
  $longCab=Copy-ObjetoProfundo $cab
  $longSession=('DOMINIO-FICTICIO-'*10)+'\usuario-ficticio'
  $longExecution=('SUPORTE-FICTICIO-'*10)+'\operador-ficticio'
  $longCab.Identidade[0].Valor=$longSession;$longCab.Identidade[1].Valor=$longExecution
  $longTela=Format-TelaPrincipal -Cabecalho $longCab -Painel $painel -Menu $menu -Politicas $politicas -Largura 40 -Altura 10
  $longLines=@(foreach($pg in @($longTela.Paginas)){foreach($ln in @($pg)){if(@($ln|Where-Object{$_.T -match '^\s*\[P.gina \d+/\d+\]'}).Count){break};,$ln}})
  & $check 'PL01' 'Long domain identities remain complete across narrow fallback pages' ((Test-TextoEmPedacos -Linhas $longLines -Texto $longSession) -and (Test-TextoEmPedacos -Linhas $longLines -Texto $longExecution))
  $fixtureHtml=$html.Replace('<h1>Relat'+[char]0xf3+'rio de manuten'+[char]0xe7+[char]0xe3+'o</h1>','<h1>Demonstrativo fict'+[char]0xed+'cio de manuten'+[char]0xe7+[char]0xe3+'o</h1>')
  $fixtureHtml=$fixtureHtml.Replace('<main>','<main><aside class="atencao" role="note"><strong>DEMONSTRACAO FICTICIA.</strong> Dados e resultados inventados para conferir o formato. Nenhuma manutencao real foi executada para gerar este arquivo.</aside>')
  [IO.File]::WriteAllText((Join-Path $Out ('Demonstrativo-relatorio-'+$PSVersionTable.PSEdition+'.html')),$fixtureHtml,(New-Object Text.UTF8Encoding($false)))
  [pscustomobject]@{Ficticio=$true;Edicao=$PSVersionTable.PSEdition;PowerShell=$PSVersionTable.PSVersion.ToString();Limite='Models and inline HTML only; no real Windows/AD, browser, CSS rendering or printing verified';Passou=@($cases|Where-Object{$_.Resultado -eq 'PASS'}).Count;Falhou=@($cases|Where-Object{$_.Resultado -eq 'FAIL'}).Count;Casos=@($cases);Paineis=$panels;Snapshot=$s}
 } $Output (Join-Path $Root 'Tests/TelaObjetos.ps1') $Script:Desde736 $Script:OpcoesMenuT
} finally {Remove-Module $m}
$result|ConvertTo-Json -Depth 32|Set-Content -LiteralPath (Join-Path $Output ('refino730-'+$PSVersionTable.PSEdition+'.json')) -Encoding UTF8
$result|Select-Object Edicao,PowerShell,Passou,Falhou,Casos|ConvertTo-Json -Depth 5
foreach($case730 in @($result.Casos)) {
    Test-Caso -Id $case730.Id -Tipo Contrato -Nome $case730.Nome -Bloco { $case730.Resultado -ceq 'PASS' }
}
Remove-SaidaPropria730
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
