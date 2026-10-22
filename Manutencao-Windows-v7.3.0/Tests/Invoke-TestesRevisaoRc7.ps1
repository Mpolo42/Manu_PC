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
# 7.3.0: o rodape concentra a dica sem repetir o titulo do diagnostico.
$Script:PrefixoEvidencias730 = if(Test-FuncaoExiste 'Get-PlanosUnicosRelatorio'){'Evidências: opção 7 · Log: '}else{'Diagnóstico e evidências completos: opção 7 · Log: '}

$Script:Fx = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:Fx[$f.Nome] = $f }
function Reset-Cenario { Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear() }
function Get-Tela { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm, [switch]$SomenteMenu, [string]$Mensagem)
    Set-EstadoFixtura -Fixtura $Script:Fx[$Nome]
    if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    $menu = Get-ModeloMenuTecnico -Administrador ([bool]$Script:Ambiente.Administrador) -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao ([bool]$Script:Estado.Simulacao) `
                                  -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') `
                                  -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $L -Altura $A -Mensagem $Mensagem -SomenteMenu:$SomenteMenu }
# 7.7 — a tela é verificada pelos OBJETOS (segmentos {T, C}, largura por segmento, modelo): Tests\TelaObjetos.ps1
. (Join-Path $raizTestes 'TelaObjetos.ps1')
function Get-Segmento { param($Tela, [string]$Regex) foreach ($l in @($Tela.Linhas)) { foreach ($s in @($l)) { if ($s -and "$($s.T)" -match $Regex) { return $s } } }; return $null }$SEP = [string][char]0x2500

# =============================================================================
if (Test-Grupo 'Y1') {
Write-Host ''; Write-Host '=== Y1 — TELA CONFORME A PROPOSTA VISUAL ===' -ForegroundColor Cyan

Test-Caso -Id 'Y1.1' -Tipo Reproducao 'Linha 1: título (ciano) à esquerda e "v<versão> · Interface técnica · <modo>" alinhado à margem direita' {
    # 7.8 — proposta HTML (Proposta-painel-relatorio-v7.7.0.html): separador "·" 
    # 7.7 — sobre os OBJETOS: 1º segmento útil = título (ciano), último = versão, só espaço entre eles, largura = janela - 1
    Reset-Cenario
    $ok = $true
    foreach ($L in 80, 100, 120) {
        $t = Get-Tela 'TodosConformes' $L 40; $l0 = @($t.Linhas)[0]
        # 7.5 — título pedido: "Manutenção Windows 7.5" (versão curta); a completa continua à direita
        $esp = 'v{0} · Interface técnica · Interativo' -f $Script:Versao   # 7.10 — o modo sai sempre (antes só fora do interativo)
        $curta = if ($Script:Versao -match '^(\d+)\.(\d+)') { '{0}.{1}' -f $Matches[1], $Matches[2] } else { $Script:Versao }
        $tit = if(Get-Command Get-PlanosUnicosRelatorio -ErrorAction SilentlyContinue){'Manutenção Windows'}else{'Manutenção Windows ' + $curta}
        if (-not (Test-LinhaBordas -Linha $l0 -Esquerda $tit -Direita $esp -Largura ($L - 1) -Margem 1)) { $ok = $false; Write-Host ("      {0} : {1}" -f $L, ((Get-TextosSegmentos $l0 | ForEach-Object { "[$_]" }) -join '')) -ForegroundColor Yellow }
        if (@(Find-SegmentoTela -Linhas $t.Linhas -Texto $tit -Cor 'Cyan' | Where-Object Linha -eq 0).Count -ne 1) { $ok = $false }
    }
    $ok }
Test-Caso -Id 'Y1.2' -Tipo Reproducao 'Linha 2: "Windows 11 · PC-EXEMPLO · Administrador"; sem elevação => "Sem elevação" em amarelo; identidade SEM repetir o privilégio' {
    # 7.8 — separador " · " da proposta HTML (antes " | ")
    # 7.7 — sobre os OBJETOS: cada linha comparada SEGMENTO A SEGMENTO (texto exato de cada segmento)
    Reset-Cenario
    $a = @((Get-Tela 'ExecucaoOutraConta' 120 40).Linhas)
    $b = Get-Tela 'AcessoNegado' 120 40; $lb = @($b.Linhas)
    # rc8 (pedido do solicitante): IP da máquina entre o computador e o privilégio
    (Test-SequenciaIgual (Get-TextosSegmentos $a[1]) @(' ', 'Windows 11', ' · ', 'PC-EXEMPLO', ' · ', 'IP 192.168.0.10', ' · ', 'Administrador')) -and
    (Test-SequenciaIgual (Get-TextosSegmentos $a[2]) @(' ', 'Conta da sessão: ', 'EMPRESA\maria')) -and
    (Test-SequenciaIgual (Get-TextosSegmentos $a[3]) @(' ', 'Conta de execução: ', 'EMPRESA\suporte.admin')) -and   # 7.10 (F6)
    (Test-SequenciaIgual (Get-TextosSegmentos $lb[1]) @(' ', 'Windows 11', ' · ', 'PC-EXEMPLO', ' · ', 'IP 192.168.0.10', ' · ', 'Sem elevação')) -and
    (@(Find-SegmentoTela -Linhas $b.Linhas -Texto 'Sem elevação' -Cor 'Yellow' | Where-Object Linha -eq 1).Count -eq 1) }
Test-Caso -Id 'Y1.3' -Tipo Reproducao 'Separadores discretos: 3 linhas "─" (cabeçalho | segurança | menu | rodapé), cor apagada, largura útil; nenhuma na tela compacta' {
    # 7.7 — sobre os OBJETOS: linha separadora = margem + UM segmento só de "─" (cinza); posição pelos segmentos-âncora
    Reset-Cenario
    $t = Get-Tela 'ExecucaoOutraConta' 120 40; $ls = @($t.Linhas)
    $achados = @(Find-SegmentoTela -Linhas $t.Linhas -Padrao ('^' + $SEP + '+$'))
    $seps = @($achados | ForEach-Object Linha | Select-Object -Unique)
    $soSep = @($seps | Where-Object { (@(Get-SegmentosUteis $ls[$_]).Count -eq 1) -and (Test-MargemLinha -Linha $ls[$_] -Margem 1) }).Count -eq $seps.Count
    $cores = @($achados | ForEach-Object C | Select-Object -Unique)
    # 7.8 — título "Segurança do dispositivo" e rodapé "Diagnóstico e evidências completos: opção 7 · Log: …" da proposta HTML
    $iSeg = Get-IndiceLinhaTela -Linhas $t.Linhas -Texto 'Segurança do dispositivo'
    $iMenu = Get-IndiceLinhaTela -Linhas $t.Linhas -Texto 'Manutenção e diagnóstico'
    $iLog = Get-IndiceLinhaTela -Linhas $t.Linhas -Padrao ('^'+[regex]::Escape($Script:PrefixoEvidencias730))
    $c = Get-Tela 'ExecucaoOutraConta' 80 25
    ($seps.Count -eq 3) -and $soSep -and ($seps[0] -eq $iSeg - 1) -and ($seps[1] -eq $iMenu - 1) -and ($seps[2] -eq $iLog - 1) -and ((Get-LarguraLinhaObj $ls[$seps[0]]) -eq 119) -and
    ((@($cores) -join ',') -eq 'DarkGray') -and (@(Find-SegmentoTela -Linhas $c.Linhas -Padrao $SEP).Count -eq 0) }
Test-Caso -Id 'Y1.4' -Tipo Reproducao 'Painel: "Segurança do dispositivo" à esquerda e "Consulta às HH:mm · há N min · válida até HH:mm · somente leitura" terminando na margem direita' {
    # 7.8 — textos da proposta HTML + a validade (rc4) na linha; em 80 colunas a forma média
    # (sem "somente leitura"); vencida, "Consulta ANTIGA" (abaixo)
    # 7.7 — sobre os OBJETOS: bordas da linha do painel (1º e último segmento úteis, largura)
    Reset-Cenario
    $ok = $true
    foreach ($larg in 80, 100, 120) {   # (nomes distintos: $l e $L seriam a mesma variável)
        $t = Get-Tela 'TodosConformes' $larg 40
        $i = Get-IndiceLinhaTela -Linhas $t.Linhas -Texto 'Segurança do dispositivo'
        $dir = if ($larg -eq 80) { '^Consulta às \d\d:\d\d · há 3 min · válida até \d\d:\d\d$' } else { '^Consulta às \d\d:\d\d · há 3 min · válida até \d\d:\d\d · somente leitura$' }
        if ($i -lt 0 -or -not (Test-LinhaBordas -Linha @($t.Linhas)[$i] -Esquerda 'Segurança do dispositivo' -DireitaPadrao $dir -Largura ($larg - 1) -Margem 1)) { $ok = $false; Write-Host "      $larg : linha $i" -ForegroundColor Yellow }
    }
    $ant = Get-Tela 'CacheAntigo' 120 40
    $ok -and (@(Find-SegmentoTela -Linhas $ant.Linhas -Padrao '^Consulta ANTIGA: \d\d/\d\d \d\d:\d\d').Count -eq 1) }
Test-Caso -Id 'Y1.5' -Tipo Reproducao 'Itens do painel como na proposta: "TPM 2.0 [OK] Pronto para uso", "Secure Boot [OK] Ativado", "Certificados UEFI [PENDENTE] Aguardando reinício"; opção 7 no rodapé' {
    # 7.8 — proposta HTML: item, depois o estado; a dica da opção 7 passou para o rodapé
    # 7.7 — sobre os OBJETOS: segmentos úteis de cada item, na ordem, e o espaçamento entre rótulo e estado
    Reset-Cenario
    $t = Get-Tela 'UefiAguardandoReinicio' 120 40; $ls = @($t.Linhas)
    $item = { param($e) @(for ($i = 0; $i -lt $ls.Count; $i++) { if ((Test-SequenciaIgual (Get-TextosSegmentosUteis $ls[$i]) $e) -and (Test-MargemLinha -Linha $ls[$i] -Margem 1) -and (Get-EspacoEntre -Linha $ls[$i] -A $e[1] -B $e[2]) -ge 2) { $i } }) }
    $iD = @(Find-SegmentoTela -Linhas $t.Linhas -Padrao ('^'+[regex]::Escape($Script:PrefixoEvidencias730)) | ForEach-Object Linha)
    $semDicaAntiga = @(Find-SegmentoTela -Linhas $t.Linhas -Padrao '^7: nova consulta').Count -eq 0
    (@(& $item @('TPM 2.0', '[OK]', 'Pronto para uso')).Count -eq 1) -and (@(& $item @('Secure Boot', '[OK]', 'Ativado')).Count -eq 1) -and
    (@(& $item @('Certificados UEFI', '[PENDENTE]', 'Aguardando reinício')).Count -eq 1) -and
    ($iD.Count -eq 1) -and (@(Get-SegmentosUteis $ls[$iD[0]]).Count -eq 1) -and (Test-MargemLinha -Linha $ls[$iD[0]] -Margem 1) -and $semDicaAntiga }
Test-Caso -Id 'Y1.6' -Tipo Reproducao 'Rótulos do menu da proposta (0–14), com a 13 descrevendo a política AD da rc6' {
    Reset-Cenario
    $m = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false -AutorizacaoManual ([pscustomobject]@{ Autorizado = $false }) -AutorizacaoAD ([pscustomobject]@{ Autorizado = $false; Motivos = @('[TRAVA] trava global ativa (ExcluirContasLocais=false) — nenhuma exclusão em nenhuma política') })
    $r = @{}; foreach ($g in $m.Grupos) { foreach ($i in $g.Itens) { $r["$($i.Numero)"] = "$($i.Texto)" } }
    # 7.5 — 5 = submenu das políticas de perfis; 13 = atalho legado da regra AD >9 meses
    # 7.8 — proposta HTML: "Manutenção completa" com o subtítulo "Servicing + limpeza + levantamento; sem exclusão" (e subtítulos nas 9 e 14)
    $esp = [ordered]@{ '1' = 'Manutenção rápida'; '2' = 'Manutenção completa'; '3' = 'Limpar temporários'; '4' = 'Limpar navegadores'; '5' = 'Perfis inativos — políticas'
                       '6' = 'Auditoria do sistema'; '7' = 'Atualizar diagnóstico / detalhes'; '8' = 'Sincronizar data e hora'; '9' = 'Simular operação'; '10' = 'Configurações'
                       # 7.9 — 13 = seleção de perfis SEM BACKUP (o mesmo fluxo do item 3 da opção 5)
                       '11' = 'Verificar e reparar o Windows'; '12' = 'Atualizar certificados UEFI'; '13' = 'Perfis SEM BACKUP — seleção'; '14' = 'Agendar reparo no próximo início'; '0' = 'Sair' }
    $dif = @($esp.Keys | Where-Object { $r[$_] -cne $esp[$_] })
    if ($dif.Count) { Write-Host ("      diferentes: {0}" -f (($dif | ForEach-Object { "$_='$($r[$_])'" }) -join '; ')) -ForegroundColor Yellow }
    $d = @{}; foreach ($g in $m.Grupos) { foreach ($i in $g.Itens) { $d["$($i.Numero)"] = "$($i.Descricao)" } }
    $descOk = ($d['2'] -ceq 'Servicing + limpeza + levantamento; sem exclusão') -and ($d['9'] -ceq 'Resultados planejados separados dos realizados') -and ($d['14'] -ceq 'Execução pendente de reinicialização') -and
              (@($d.Keys | Where-Object { $_ -notin '2', '9', '14' -and $d[$_] }).Count -eq 0)
    ($dif.Count -eq 0) -and $descOk -and (@($m.Grupos | ForEach-Object Titulo) -join '|') -ceq 'Manutenção e diagnóstico|Configuração e operações avançadas' }
Test-Caso -Id 'Y1.7' -Tipo Reproducao 'Cores do menu: números e rótulos na cor de leitura; só a 7 (consulta) em ciano; notas INTEIRAS na cor do estado, sob o item, com inicial maiúscula' {
    # 7.7 — sobre os OBJETOS: cor de cada segmento e COLUNA da nota = coluna do rótulo do item (Find-SegmentoTela/Get-OpcoesMenuTela)
    Reset-Cenario
    $t = Get-Tela 'TodosConformes' 120 40; $ls = @($t.Linhas)
    $op = @(Get-OpcoesMenuTela -Linhas $t.Linhas)
    $o7 = @($op | Where-Object Numero -eq 7)[0]; $o1 = @($op | Where-Object Numero -eq 1)[0]
    $o12 = @($op | Where-Object Numero -eq 12)[0]; $o13 = @($op | Where-Object Numero -eq 13)[0]   # 7.5: rótulo do atalho
    $colRot = { param($o) @(Find-SegmentoTela -Linhas $t.Linhas -Texto $o.Rotulo | Where-Object Linha -eq $o.Linha)[0].Coluna }
    # 7.10 (F6) — o marcador é parâmetro: a 12 continua "[BLOQUEADO]"; a 13 sem autorização é "[SÓ AVALIAÇÃO]" (abre e avalia)
    $nota = { param($o, [string]$Texto, [string]$Marca = '[BLOQUEADO]') $b = @(Find-SegmentoTela -Linhas $t.Linhas -Texto $Marca | Where-Object Linha -eq ($o.Linha + 1))
        $uteis = @(Get-TextosSegmentosUteis $ls[$o.Linha + 1]); $iB = [Array]::IndexOf($uteis, $Marca)
        ($b.Count -eq 1) -and ($b[0].Coluna -eq (& $colRot $o)) -and ($iB -ge 0) -and ($iB + 1 -lt $uteis.Count) -and ($uteis[$iB + 1] -cmatch ('^' + [regex]::Escape($Texto))) -and ((Get-EspacoEntre -Linha $ls[$o.Linha + 1] -A $Marca -B $uteis[$iB + 1]) -eq 1) }
    $segNota = @(Find-SegmentoTela -Linhas $t.Linhas -Texto 'Desativado na configuração')
    ($o7.Rotulo -ceq 'Atualizar diagnóstico / detalhes') -and ($o7.CorNumero -eq 'Cyan') -and ($o7.CorRotulo -eq 'Cyan') -and ($o1.Rotulo -ceq 'Manutenção rápida') -and ($o1.CorNumero -eq 'Padrao') -and ($o1.CorRotulo -eq 'Padrao') -and
    ($o12.Rotulo -ceq 'Atualizar certificados UEFI') -and ($o13.Rotulo -ceq 'Perfis SEM BACKUP — seleção') -and   # 7.9 — rótulo da seleção sem backup
    (& $nota $o12 'Desativado na configuração') -and (& $nota $o13 'Remoção bloqueada' '[SÓ AVALIAÇÃO]') -and ($segNota.Count -ge 1) -and (@($segNota | Where-Object C -ne 'Yellow').Count -eq 0) }   # 7.5: "Só avalia" primeiro
Test-Caso -Id 'Y1.8' -Tipo Reproducao 'Duas colunas: "0 Sair" na altura da última linha da coluna esquerda (o 9 ou o subtítulo dele), à direita, como na proposta' {
    # 7.7 — sobre os OBJETOS: opções 9 e 0 (estrutura número/"  "/rótulo), 0 à direita do 9
    # 7.8 — com o subtítulo do 9 (proposta HTML), o 0 fica na linha do subtítulo; compacto, na do 9
    Reset-Cenario
    $ok = $true
    foreach ($d in @(@(100, 30), @(120, 40))) {
        $t9 = Get-Tela 'ExecucaoOutraConta' $d[0] $d[1]; $op = @(Get-OpcoesMenuTela -Linhas $t9.Linhas)
        $o9 = @($op | Where-Object { $_.Numero -eq 9 -and $_.Rotulo -ceq 'Simular operação' }); $o0 = @($op | Where-Object { $_.Numero -eq 0 -and $_.Rotulo -ceq 'Sair' })
        $outros = @($op | Where-Object { $o9.Count -and $_.Linha -eq $o9[0].Linha -and $_.Numero -notin 9, 0 })
        $linhaEsperada = if ($o9.Count -and @(Find-SegmentoTela -Linhas $t9.Linhas -Texto 'Resultados planejados separados dos realizados' | Where-Object Linha -eq ($o9[0].Linha + 1)).Count) { $o9[0].Linha + 1 } elseif ($o9.Count) { $o9[0].Linha } else { -1 }
        if ($o9.Count -ne 1 -or $o0.Count -ne 1 -or $o0[0].Linha -ne $linhaEsperada -or $o0[0].Coluna -le $o9[0].Coluna -or $outros.Count) { $ok = $false; Write-Host ("      {0}x{1}" -f $d[0], $d[1]) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'Y1.9' -Tipo Reproducao 'Rodapé: "Diagnóstico e evidências completos: opção 7 · Log: <nome>" (sem o caminho completo)' {
    # 7.8 — texto do rodapé da proposta HTML
    # 7.7 — sobre os OBJETOS: o segmento do rodapé (texto exato, margem 1, sozinho na linha) e NENHUM segmento com o caminho (nem a pasta)
    Reset-Cenario
    $t = Get-Tela 'TodosConformes' 120 40; $ls = @($t.Linhas)
    $rod = @(Find-SegmentoTela -Linhas $t.Linhas -Texto ($Script:PrefixoEvidencias730 + [IO.Path]::GetFileName($Script:FixturaLog)))
    ($rod.Count -eq 1) -and (@(Get-SegmentosUteis $ls[$rod[0].Linha]).Count -eq 1) -and (Test-MargemLinha -Linha $ls[$rod[0].Linha] -Margem 1) -and
    (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao ([regex]::Escape($Script:FixturaLog))).Count -eq 0) -and
    (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao ([regex]::Escape((Split-Path -Parent $Script:FixturaLog)))).Count -eq 0) }
Test-Caso -Id 'Y1.10' -Tipo Reproducao 'Prompt do menu em ciano, na margem das demais linhas: " Escolha uma opção: "' {
    # 7.7 — REGISTROS de console como objetos (Get-RegistrosConsole: texto, cor, sem quebra), sem juntar a saída
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:Fx['TodosConformes']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ("Read-Host:{0}" -f $Prompt); '0' }
    # NO_COLOR (no-color.org) remove TODA cor por projeto; o caso verifica a cor, então a isola
    $noColor = $env:NO_COLOR; $env:NO_COLOR = $null
    $reg = @()
    try { $reg = @(Get-RegistrosConsole { Show-MenuTecnico }) } finally { $Script:Silencioso = $true; $env:NO_COLOR = $noColor }
    $p = @($reg | Where-Object { $_.Texto -ceq ' Escolha uma opção: ' })
    $ok = ($p.Count -eq 1) -and ($p[0].Cor -eq 'Cyan') -and ($p[0].SemQuebra -eq $true) -and ((Get-Chamadas 'Read-Host:') -eq 1)
    if (-not $ok) { Write-Host ("      registros: {0} | prompt: {1} | cor: {2} | sem quebra: {3} | read: {4}" -f $reg.Count, $p.Count, $(if ($p.Count) { $p[0].Cor }), $(if ($p.Count) { $p[0].SemQuebra }), (Get-Chamadas 'Read-Host*')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'Y1.11' -Tipo Regressao 'Privilégio nunca omitido: nível compacto máximo (título/computador numa linha) e layout mínimo (30 colunas) mostram "Administrador"/"Sem elevação"' {
    # 7.7 — sobre os OBJETOS: nível/layout da tela e o SEGMENTO do privilégio
    Reset-Cenario
    $a = Get-Tela 'ModoSimulacao' 80 12 -SemAdm
    $b = Get-Tela 'TodosConformes' 30 40
    ($a.Nivel -eq 7) -and (@(Find-SegmentoTela -Linhas $a.Linhas -Texto 'Sem elevação').Count -ge 1) -and ($b.Layout -eq 'Minima') -and (@(Find-SegmentoTela -Linhas $b.Linhas -Texto 'Administrador').Count -ge 1) }
Test-Caso -Id 'Y1.12' -Tipo Regressao 'Janela estreita (25 colunas, sem elevação): "próximo início" inteiro na mesma linha, com [ADM] em linha própria' {
    # 7.7 — sobre os OBJETOS: "próximo início" num ÚNICO segmento de uma única linha; largura de cada linha (por segmento) <= 24
    Reset-Cenario
    $t = Get-Tela 'TodosConformes' 25 40 -SemAdm
    $p = @(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'próximo início')
    ($p.Count -eq 1) -and (@(@($t.Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt 24 }).Count -eq 0) }
Test-Caso -Id 'Y1.13' -Tipo Positivo 'Tela da proposta a 120x40 (dados fictícios): mesma ordem de blocos, sem passar da largura e com todas as opções' {
    # 7.7 — sobre os OBJETOS: cada bloco reconhecido pelos SEGMENTOS da linha, na ordem; largura por segmento; opções pela estrutura
    Reset-Cenario
    $t = Get-Tela 'UefiAguardandoReinicio' 120 40; $ls = @($t.Linhas)
    $curta = if ($Script:Versao -match '^(\d+)\.(\d+)') { '{0}.{1}' -f $Matches[1], $Matches[2] } else { $Script:Versao }
    $u = { param($l) @(Get-TextosSegmentosUteis $l) }
    $ordem = @(
        { param($l) $x = @(& $u $l); ($x.Count -eq 2) -and ($x[0] -ceq $(if(Get-Command Get-PlanosUnicosRelatorio -ErrorAction SilentlyContinue){'Manutenção Windows'}else{'Manutenção Windows ' + $curta})) -and ($x[1] -cmatch 'Interface técnica · Interativo$') }   # 7.5: título "Manutenção Windows 7.5"
        { param($l) Test-SequenciaIgual (& $u $l) @('Windows 11', '·', 'PC-EXEMPLO', '·', 'IP 192.168.0.10', '·', 'Administrador') }   # 7.8 — "·" 
        { param($l) $x = @(& $u $l); ($x.Count -eq 1) -and ($x[0] -cmatch ('^' + $SEP + '+$')) }
        { param($l) $x = @(& $u $l); ($x.Count -eq 2) -and ($x[0] -ceq 'Segurança do dispositivo') -and ($x[1] -cmatch '^Consulta às ') }   # 7.8
        { param($l) $x = @(& $u $l); ($x.Count -ge 2) -and ($x[0] -ceq 'TPM 2.0') -and ($x[1] -ceq '[OK]') }   # 7.8 — item, depois o estado
        { param($l) $x = @(& $u $l); ($x.Count -ge 2) -and ($x[0] -ceq 'Secure Boot') -and ($x[1] -ceq '[OK]') }
        { param($l) $x = @(& $u $l); ($x.Count -ge 2) -and ($x[0] -ceq 'Certificados UEFI') -and ($x[1] -ceq '[PENDENTE]') }
        { param($l) $x = @(& $u $l); ($x.Count -eq 1) -and ($x[0] -cmatch ('^' + $SEP + '+$')) }
        { param($l) Test-SequenciaIgual (& $u $l) @('Manutenção e diagnóstico', 'Configuração e operações avançadas') }
        { param($l) Test-SequenciaIgual (& $u $l) @('1', 'Manutenção rápida', '10', 'Configurações') }
        { param($l) Test-SequenciaIgual (& $u $l) @('9', 'Simular operação') }   # 7.8 — subtítulo do 9 na linha seguinte, com o 0 à direita
        { param($l) Test-SequenciaIgual (& $u $l) @('Resultados planejados separados dos realizados', '0', 'Sair') }
        { param($l) $x = @(& $u $l); ($x.Count -eq 1) -and ($x[0] -cmatch ('^' + $SEP + '+$')) }
        { param($l) $x = @(& $u $l); ($x.Count -ge 1) -and ($x[0] -cmatch ('^'+[regex]::Escape($Script:PrefixoEvidencias730))) }
    )
    $pos = -1; $ok = $true; $n = 0
    foreach ($cond in $ordem) { $n++; $k = -1; for ($i = $pos + 1; $i -lt $ls.Count; $i++) { if (& $cond $ls[$i]) { $k = $i; break } }; if ($k -lt 0) { $ok = $false; Write-Host "      bloco $n fora de ordem/ausente" -ForegroundColor Yellow; break }; $pos = $k }
    $op = @(Get-OpcoesMenuTela -Linhas $t.Linhas)
    $ok -and (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt 119 }).Count -eq 0) -and (@(0..14 | Where-Object { $n0 = $_; @($op | Where-Object Numero -eq $n0).Count -ne 1 }).Count -eq 0) }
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
    # 7.7 — sobre os OBJETOS: nenhum segmento de cabeçalho/painel/separador/rodapé; opções 13 e 0 pela estrutura
    Reset-Cenario
    $t = Get-Tela 'ExecucaoOutraConta' 100 40 -SomenteMenu
    $op = @(Get-OpcoesMenuTela -Linhas $t.Linhas)
    (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'Manutenção Windows|Usuário|Executando|Segurança|Log:').Count -eq 0) -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao $SEP).Count -eq 0) -and
    # 7.9 — a 13 é a seleção sem backup
    (@($op | Where-Object { $_.Numero -eq 13 -and $_.Rotulo -cmatch '^Perfis SEM BACKUP' }).Count -eq 1) -and (@($op | Where-Object { $_.Numero -eq 0 -and $_.Rotulo -ceq 'Sair' }).Count -eq 1) }   # 7.5: título e rótulo 13 novos
Test-Caso -Id 'Y2.3' -Tipo Regressao 'Telas secundárias (configurações, menu doméstico) usam o mesmo cabeçalho: "Interface técnica/doméstica" e o privilégio na 2ª linha' {
    # 7.7 — console como REGISTROS (um objeto por Write-Host; a linha da identidade é a SEQUÊNCIA dos segmentos) e o
    # cabeçalho doméstico pelos objetos das linhas
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:Fx['TodosConformes']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } }
    $reg = @()
    try { $reg = @(Get-RegistrosConsole { Show-Cabecalho }) } finally { $Script:Silencioso = $true }
    $Interface = 'Domestico'
    $l = New-Object System.Collections.ArrayList; Add-LinhasCabecalho -Destino $l -Modelo (Get-ModeloCabecalhoAtual) -Largura 100
    $Interface = 'Tecnico'
    (@(Find-RegistroConsole -Registros $reg -Padrao 'Interface técnica').Count -ge 1) -and
    ((Find-SequenciaRegistros -Registros $reg -Textos @('Windows 11', ' · ', 'PC-EXEMPLO', ' · ', 'IP 192.168.0.10', ' · ', 'Administrador')) -ge 0) -and   # 7.8 — "·" 
    (@(Find-SegmentoTela -Linhas $l -Padrao 'Interface doméstica').Count -ge 1) }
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
