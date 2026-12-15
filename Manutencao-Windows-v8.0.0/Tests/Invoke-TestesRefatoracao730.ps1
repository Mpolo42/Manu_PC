#Requires -Version 5.1
<# Contratos da nova 7.3.0: derivacao explicita da 7.12.0, preservando a 7.3 historica.
   Apenas fixtures/AST; nenhuma manutencao nem AD real. #>
param(
    [string]$ScriptPath=(Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [switch]$Detalhado
)
. (Join-Path $PSScriptRoot 'Harness.ps1')
$Script:H.Suite='Refatoracao730';$Script:H.Detalhado=[bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('L','M','V') -Solicitados @('L','M','V')
$ScriptPath=[IO.Path]::GetFullPath($ScriptPath)
$plano=Get-PlanoImportacao -Caminho $ScriptPath
if($plano.Modo -eq 'DotSource'){. $plano.Caminho}else{. $plano.Bloco}
Initialize-Sandbox -Rotulo 'mw730linhagem'
. (Join-Path $PSScriptRoot 'Alteracoes-Declaradas.ps1')
$raiz=Split-Path -Parent $ScriptPath
$m=Get-ManifestoLinhagem $raiz
function Copy-LinhagemT { [IO.File]::ReadAllText((Join-Path $raiz 'Tools\linhagem-release.json'))|ConvertFrom-Json }
Test-Caso -Id 'L1' -Tipo Contrato 'Versao publica 7.3.0 identifica a derivacao da 7.12.0 com o ZIP base exato, nao o historico 7.3' {
    # 7.3.1 — o no 7.3.0-refatoracao-7.12.0 (pai 7.12.0, ZIP base exato) continua no manifesto; o release ATUAL e ele ou um
    # descendente estrito dele (7.3.1-tela-referencia), com a versao publica do manifesto igual a $Script:Versao
    $no=@(if($m){@($m.Releases)|Where-Object{$_.Id -ceq '7.3.0-refatoracao-7.12.0'}})
    [bool]($m -and $no.Count -eq 1 -and $no[0].Versao -ceq '7.3.0' -and $no[0].Pai -ceq '7.12.0' -and $Script:Versao -ceq $m.Atual.Versao -and
           ($m.Atual.Id -ceq '7.3.0-refatoracao-7.12.0' -or (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita)) -and $m.Origem.ZipSha256 -ceq '942C221CAAD58C555898C763B18BFAD71FD7FA4F6FA138C6AFEEB890E3A7F8E7')
}
Test-Caso -Id 'L2' -Tipo Positivo 'Nova identidade e descendente de todos os elos 7.5 ate 7.12; igualdade aceita e estrita recusa igualdade' {
    $ok=$true
    foreach($v in '7.5.0','7.6.0','7.7.0','7.8.0','7.9.0','7.9.1','7.10.0','7.10.1','7.11.0','7.11.1','7.12.0'){
        if(-not (Test-VersaoLinhagem -Versao $Script:Versao -Minima $v -Raiz $raiz)){$ok=$false}   # 7.3.1 — a versao do pacote (antes o literal 7.3.0)
    }
    $ok -and (Test-AncestralidadeRelease $m '7.12.0' '7.12.0') -and -not (Test-AncestralidadeRelease $m '7.12.0' '7.12.0' -Estrita)
}
Test-Caso -Id 'L3' -Tipo Reproducao '7.3 historica nao descende de 7.12; numero 7.3 sem identidade e ambiguo; ancestralidade inversa e ramo desconhecido rejeitados' {
    -not (Test-AncestralidadeRelease $m '7.3.0-historica' '7.12.0') -and
    -not (Test-AncestralidadeRelease $m '7.3.0' '7.12.0') -and
    -not (Test-AncestralidadeRelease $m '7.12.0' $m.Atual.Id) -and
    -not (Test-AncestralidadeRelease $m '8.0.0-desconhecida' '7.12.0') -and
    -not (Test-VersaoLinhagem -Versao '7.12.0' -Minima '7.12.0' -Raiz $raiz)
}
Test-Caso -Id 'L4' -Tipo Reproducao 'Grafo malformado: ciclo, pai inexistente, ID duplicado e versao atual divergente nunca aprovam' {
    $a=Copy-LinhagemT;$a.Releases[-1].Pai=$a.Atual.Id;$a.Atual.Pai=$a.Atual.Id
    $b=Copy-LinhagemT;$b.Releases[-1].Pai='inexistente';$b.Atual.Pai='inexistente'
    $c=Copy-LinhagemT;$c.Releases+=@($c.Releases[0])
    $d=Copy-LinhagemT;$d.Atual.Versao='7.12.0'
    -not (Test-ManifestoLinhagem $a) -and -not (Test-ManifestoLinhagem $b) -and -not (Test-ManifestoLinhagem $c) -and -not (Test-ManifestoLinhagem $d)
}
Test-Caso -Id 'L5' -Tipo Reproducao 'Manifesto ausente nao transforma o numero historico em release novo; manifesto invalido ou identidade do modulo trocada falha fechado' {
    $p=Join-Path $Script:H.TmpBase 'linhagem'
    [void][IO.Directory]::CreateDirectory((Join-Path $p 'Tools'))
    [void][IO.Directory]::CreateDirectory((Join-Path $p 'Modulo\ManutencaoWindows'))
    [IO.File]::WriteAllText((Join-Path $p 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'),"@{ModuleVersion='7.3.0';PrivateData=@{PSData=@{ReleaseIdentity='7.3.0-refatoracao-7.12.0'}}}")
    $ausente=-not (Test-VersaoLinhagem -Versao '7.3.0' -Minima '7.12.0' -Raiz $p)
    $semAlias=-not (Test-VersaoLinhagem -Versao '7.3.0' -Minima '7.2.2' -Raiz $p)
    [IO.File]::WriteAllText((Join-Path $p 'Tools\linhagem-release.json'),'{')
    $invalido=-not (Test-VersaoLinhagem -Versao '7.3.0' -Minima '7.12.0' -Raiz $p)
    [IO.File]::WriteAllText((Join-Path $p 'Tools\linhagem-release.json'),((Copy-LinhagemT)|ConvertTo-Json -Depth 10))
    [IO.File]::WriteAllText((Join-Path $p 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'),"@{ModuleVersion='7.3.0';PrivateData=@{PSData=@{ReleaseIdentity='7.3.0-historica'}}}")
    $ausente -and $semAlias -and $invalido -and -not (Test-VersaoLinhagem -Versao '7.3.0' -Minima '7.12.0' -Raiz $p)
}
Test-Caso -Id 'L6' -Tipo Contrato 'Declaracoes posteriores incluem o release derivado depois da 7.12, sem aceitar a 7.3 historica ou ordenar apenas por numero' {
    $post=Get-AtribuicoesPosteriores -Versao '7.12.0'
    $post.Contains('$Script:Versao') -and "$($post['$Script:Versao'])" -match '7.3.0-refatoracao-7.12.0' -and
    (Test-DeclaracaoPosterior -Candidata '7.3.0-refatoracao-7.12.0' -Base '7.12.0') -and
    -not (Test-DeclaracaoPosterior -Candidata '7.3.0-historica' -Base '7.12.0')
}

# Manifestos sinteticos: a ferramenta offline roda no mesmo motor, sem origem
# e sem executar nenhuma operacao de manutencao.
$Script:BackupManifesto730=Join-Path $Script:H.TmpBase 'backup-manifesto'
[void][IO.Directory]::CreateDirectory($Script:BackupManifesto730)
[IO.File]::WriteAllText((Join-Path $Script:BackupManifesto730 'a.txt'),'alpha')
[IO.File]::WriteAllText((Join-Path $Script:BackupManifesto730 'b.txt'),'bravo')
$Script:ItensManifesto730=@(foreach($nome in 'a.txt','b.txt'){
    $arq=Join-Path $Script:BackupManifesto730 $nome
    [pscustomobject]@{Caminho=$nome;Tamanho=[long](New-Object IO.FileInfo($arq)).Length;Sha256=(Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $arq -Algorithm SHA256).Hash}
})
function New-Manifesto730T {
    param([string]$Nome,[int]$Hashes=2,[bool]$Estrito=$false,[switch]$Divergente)
    $itens=@(for($n=0;$n -lt $Script:ItensManifesto730.Count;$n++){
        $i=$Script:ItensManifesto730[$n];$item=[ordered]@{Caminho=$i.Caminho;Tamanho=$i.Tamanho}
        if($n -lt $Hashes){$item.Sha256=if($Divergente -and $n -eq 0){'0'*64}else{$i.Sha256}}
        $item
    })
    $arquivo=Join-Path $Script:H.TmpBase ($Nome+'.manifesto.json')
    [IO.File]::WriteAllText($arquivo,([ordered]@{Arquivos=$itens.Count;HashPorArquivo=$Estrito;Itens=$itens}|ConvertTo-Json -Depth 5))
    return $arquivo
}
function Invoke-Manifesto730T {
    param([string]$Arquivo)
    $ferramenta=Join-Path $raiz 'Tools\Test-ManifestoBackup.ps1'
    $antes=@(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:BackupManifesto730 -File|ForEach-Object{'{0}|{1}' -f $_.Name,(Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash}) -join ';'
    $saida=@(& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File $ferramenta -Manifesto $Arquivo -Pasta $Script:BackupManifesto730 2>&1|ForEach-Object{"$_"})
    $codigo=$LASTEXITCODE
    $depois=@(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:BackupManifesto730 -File|ForEach-Object{'{0}|{1}' -f $_.Name,(Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash}) -join ';'
    [pscustomobject]@{Codigo=$codigo;Saida=($saida -join "`n");SomenteLeitura=($antes -ceq $depois)}
}
Test-Caso -Id 'M1' -Tipo Positivo 'Manifesto com SHA-256 de todos os arquivos: codigo 0 e comprovacao integral, somente leitura' {
    $r=Invoke-Manifesto730T (New-Manifesto730T 'completo' -Estrito $true)
    $r.Codigo -eq 0 -and $r.Saida -match 'CONFERIDO: 2 arquivo' -and $r.SomenteLeitura
}
Test-Caso -Id 'M2' -Tipo Reproducao 'Manifesto misto: codigo 4, hashes disponiveis conferidos e cobertura parcial explicita; nunca anuncia comprovacao integral' {
    $r=Invoke-Manifesto730T (New-Manifesto730T 'parcial' -Hashes 1)
    $r.Codigo -eq 4 -and $r.Saida -match 'COBERTURA PARCIAL DE SHA-256: 1 de 2' -and $r.Saida -match 'N.O foi comprovado' -and $r.Saida -notmatch '(?m)^CONFERIDO:' -and $r.SomenteLeitura
}
Test-Caso -Id 'M3' -Tipo Regressao 'Manifesto sem hashes preserva codigo 4 e diagnostico legado de conferencia somente por tamanho' {
    $r=Invoke-Manifesto730T (New-Manifesto730T 'sem-hash' -Hashes 0)
    $r.Codigo -eq 4 -and $r.Saida -match 'CONFERIDO S. POR TAMANHO' -and $r.Saida -match 'sem SHA-256 por arquivo' -and $r.SomenteLeitura
}
Test-Caso -Id 'M4' -Tipo Regressao 'Hash divergente em manifesto parcial continua codigo 1: divergencia tem precedencia sobre cobertura parcial' {
    $r=Invoke-Manifesto730T (New-Manifesto730T 'divergente' -Hashes 1 -Divergente)
    $r.Codigo -eq 1 -and $r.Saida -match 'HASH DIVERGENTE' -and $r.SomenteLeitura
}
Test-Caso -Id 'M5' -Tipo Contrato 'HashPorArquivo=true com SHA-256 ausente continua manifesto invalido, codigo 2 e nada conferido' {
    $r=Invoke-Manifesto730T (New-Manifesto730T 'estrito-incompleto' -Hashes 1 -Estrito $true)
    $r.Codigo -eq 2 -and $r.Saida -match 'HashPorArquivo=true mas 1 de 2 item' -and $r.Saida -match 'nada conferido' -and $r.SomenteLeitura
}

# Impressao obtida somente por AST do bundle original 7.12.0, antes das alteracoes.
$Script:ImpressaoBase730=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'impressao-funcoes-v7.12.0.json'))|ConvertFrom-Json
function Get-HashTexto730T {
    param([string]$Texto)
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n","`n"))))).Replace('-','')}finally{$sha.Dispose()}
}
function Get-ImpressaoAtual730T {
    $ast=Get-AstCodigo -Caminho $ScriptPath
    $fn=[ordered]@{};$assin=[ordered]@{};$atrTextos=[ordered]@{};$atr=[ordered]@{}
    foreach($f in @($ast.FindAll({param($n)$n -is [System.Management.Automation.Language.FunctionDefinitionAst]},$true))){
        $fn[$f.Name]=Get-HashTexto730T $f.Extent.Text
        $p=if($f.Body.ParamBlock){@($f.Body.ParamBlock.Parameters)}else{@($f.Parameters)}
        $assin[$f.Name]=Get-HashTexto730T ((@($p|ForEach-Object{$_.Extent.Text -replace '\s+',' '})) -join ' | ')
    }
    foreach($a in @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)){
        $tk=$null;$er=$null;$arq=[System.Management.Automation.Language.Parser]::ParseFile($a,[ref]$tk,[ref]$er)
        foreach($s in $arq.EndBlock.Statements){
            if($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]){continue}
            $k=$s.Left.Extent.Text
            if($k -in @('$Script:ModuloEmpacotado','$Script:ArquivosEmpacotados')){continue}
            if($atrTextos.Contains($k)){$atrTextos[$k]+="`n"+$s.Extent.Text}else{$atrTextos[$k]=$s.Extent.Text}
        }
    }
    foreach($k in $atrTextos.Keys){$atr[$k]=Get-HashTexto730T $atrTextos[$k]}
    [pscustomobject]@{Funcoes=$fn;Assinaturas=$assin;Atribuicoes=$atr}
}
$Script:ImpressaoAtual730=Get-ImpressaoAtual730T
Test-Caso -Id 'V1' -Tipo Contrato 'Todas as 435 funcoes da 7.12.0 continuam presentes com as mesmas assinaturas, inclusive a funcao aninhada' {
    $base=$Script:ImpressaoBase730;$atual=$Script:ImpressaoAtual730
    $faltam=@($base.Funcoes.PSObject.Properties.Name|Where-Object{-not $atual.Funcoes.Contains($_)})
    $assinaturas=@($base.Assinaturas.PSObject.Properties|Where-Object{-not $atual.Assinaturas.Contains($_.Name) -or $atual.Assinaturas[$_.Name] -cne $_.Value})
    if($faltam.Count -or $assinaturas.Count){Write-Host ('      faltam: {0}; assinaturas: {1}' -f ($faltam -join ','),(($assinaturas|ForEach-Object{$_.Name}) -join ','))}
    $base.Total -eq 435 -and @($base.Funcoes.PSObject.Properties).Count -eq 435 -and $faltam.Count -eq 0 -and $assinaturas.Count -eq 0 -and $atual.Funcoes.Contains('New-DefNavegador')
}
Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados e funcoes novas contra a 7.12.0 sao exatamente os declarados para a nova identidade, cada um com motivo' {
    $base=$Script:ImpressaoBase730;$atual=$Script:ImpressaoAtual730
    $decl=$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseRefatoracao730]
    $novasDecl=$Script:FuncoesNovasPorVersao[$Script:ReleaseRefatoracao730]
    $mudaram=@($base.Funcoes.PSObject.Properties|Where-Object{$atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value}|ForEach-Object{$_.Name})
    $novas=@($atual.Funcoes.Keys|Where-Object{-not $base.Funcoes.PSObject.Properties[$_]})
    # 7.3.1 — como as suites anteriores: alem da PROPRIA lista (exata), aceita o que versoes POSTERIORES declararam
    $postAlt=Get-AlteracoesPosteriores -Versao $Script:ReleaseRefatoracao730; $postNovas=Get-FuncoesNovasPosteriores -Versao $Script:ReleaseRefatoracao730
    $ruins=@($mudaram|Where-Object{-not $decl.Contains($_) -and -not $postAlt.Contains($_)})+@($decl.Keys|Where-Object{$mudaram -notcontains $_ -or -not "$($decl[$_])".Trim()})+@($novas|Where-Object{-not $novasDecl.Contains($_) -and -not $postNovas.Contains($_)})+@($novasDecl.Keys|Where-Object{$novas -notcontains $_ -or -not "$($novasDecl[$_])".Trim()})
    if($ruins.Count){Write-Host ('      declaracoes divergentes: '+($ruins -join ','))}
    $decl.Count -gt 0 -and $novasDecl.Count -eq 3 -and $ruins.Count -eq 0 -and $atual.Funcoes.Count -eq (438 + @($postNovas.Keys|Where-Object{$novas -contains $_}).Count)
}
Test-Caso -Id 'V3' -Tipo Contrato 'Atribuicoes do modulo: nenhuma removida e alteracoes exatamente declaradas; marcadores do empacotamento tratados apenas como formato' {
    $base=$Script:ImpressaoBase730;$atual=$Script:ImpressaoAtual730
    $decl=$Script:AtribuicoesPorVersao[$Script:ReleaseRefatoracao730]
    $faltam=@($base.Atribuicoes.PSObject.Properties.Name|Where-Object{-not $atual.Atribuicoes.Contains($_)})
    $mudaram=@($base.Atribuicoes.PSObject.Properties|Where-Object{$atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value}|ForEach-Object{$_.Name})
    $novas=@($atual.Atribuicoes.Keys|Where-Object{-not $base.Atribuicoes.PSObject.Properties[$_]})
    $tocadas=@($mudaram)+@($novas)
    # 7.3.4 — como V2 desde a 7.3.1 e as suítes 731–733: além da PRÓPRIA lista (exata), aceita as constantes declaradas,
    # com motivo, por versões POSTERIORES (a 7.3.4 mudou o texto de três constantes de ajuda e tarefas: sem travas)
    $postAtr=Get-AtribuicoesPosteriores -Versao $Script:ReleaseRefatoracao730
    $ruins=@($tocadas|Where-Object{-not $decl.Contains($_) -and -not $postAtr.Contains($_)})+@($decl.Keys|Where-Object{$tocadas -notcontains $_ -or -not "$($decl[$_])".Trim()})
    if($faltam.Count -or $ruins.Count){Write-Host ('      atribuicoes ausentes: {0}; declaracoes divergentes: {1}' -f ($faltam -join ','),($ruins -join ','))}
    $faltam.Count -eq 0 -and $ruins.Count -eq 0 -and $decl.Count -eq 3
}
Test-Caso -Id 'L7' -Tipo Contrato 'Pureza aceita somente os dois membros puros usados no historico e mantem bloqueio de I/O, host e membros nao revisados' {
    $boa=[scriptblock]::Create('function PuraT { param($a,$b) $comparador=[StringComparer]::Ordinal; return [object]::ReferenceEquals($a,$b) }').Ast.Find({param($n)$n -is [System.Management.Automation.Language.FunctionDefinitionAst]},$true)
    $ok=(@(Get-ImpurezasFuncao -Funcao $boa -Permitidos @()).Count -eq 0)
    foreach($txt in @('function RuimT { [IO.File]::ReadAllText("FICTICIO") }','function RuimT { [Environment]::GetEnvironmentVariable("FICTICIO") }','function RuimT { [StringComparer]::CurrentCulture }','function RuimT { [object]::Equals(1,1) }')) {
        $f=[scriptblock]::Create($txt).Ast.Find({param($n)$n -is [System.Management.Automation.Language.FunctionDefinitionAst]},$true)
        if(@(Get-ImpurezasFuncao -Funcao $f -Permitidos @()).Count -eq 0){$ok=$false}
    }
    $ok
}
Reset-TodosMocks
Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp
if($Script:H.Falhou){exit 1}
exit 0
