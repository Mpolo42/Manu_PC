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
# 7.3.5 — contrato POR RELEASE: título do painel "Segurança do sistema" e pendência "[ATENÇÃO]" (proposta visual); telas secundárias com o cabeçalho novo
$Script:Desde735 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.5-cabecalho-proposta'
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico, duas linhas a mais): até a 7.3.5
# vale o contrato antigo (Test-ReleaseAtualDesde e Get-OpcoesMenuContrato, do Harness)
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+" (opções 17, 18 e 19 no grupo "Atendimento"; três linhas a mais na
# coluna única do menu): até a 7.3.7 vale o contrato acima (Test-ReleaseAtualDesde e Get-AcrescimosContrato, do Harness)
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)
$Script:TituloSegT = if ($Script:Desde735) { '--- SEGURANÇA DO SISTEMA ---' } else { '--- SEGURANÇA DO DISPOSITIVO ---' }
$Script:PendenteT = if ($Script:Desde735) { '[ATENÇÃO]' } else { '[PENDENTE]' }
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

Test-Caso -Id 'Y1.1' -Tipo Reproducao 'Cabeçalho (7.3.1: estilo do painel de referência): faixa do título em ciano entre as linhas "="; "v<versão> · Interface técnica · <modo>" na margem direita da linha de campos (ou em linha própria)' {
    # 7.8 — proposta HTML (Proposta-painel-relatorio-v7.7.0.html): separador "·"
    # 7.7 — sobre os OBJETOS: 1º segmento útil = título (ciano), último = versão, só espaço entre eles, largura = janela - 1
    # 7.3.1 — o título passou para a FAIXA da moldura (linha 2 da tela, ciano); a versão completa continua uma vez, na
    # margem direita da linha "PC: ..." quando cabe (100/120) ou numa linha própria logo abaixo (80)
    Reset-Cenario
    $ok = $true
    foreach ($L in 80, 100, 120) {
        $t = Get-Tela 'TodosConformes' $L 40; $ls = @($t.Linhas)
        $esp = 'v{0} · Interface técnica · Interativo' -f $Script:Versao   # 7.10 — o modo sai sempre (antes só fora do interativo)
        $faixaOk = (@(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto 'MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO' -Cor 'Cyan').Count -eq 1) -and
                   (@(Find-SegmentoTela -Linhas @(, $ls[0]) -Padrao '^=+$').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @(, $ls[2]) -Padrao '^=+$').Count -eq 1)
        $u3 = @(Get-TextosSegmentosUteis $ls[3])
        $verOk = if ($L -ge 120) { ($u3[0] -ceq 'PC:') -and ($u3[-1] -ceq $esp) -and ((Get-LarguraLinhaObj $ls[3]) -eq ($L - 1)) -and (Test-MargemLinha -Linha $ls[3] -Margem 1) }
                 else { ($u3[0] -ceq 'PC:') -and (Test-SequenciaIgual @(Get-TextosSegmentosUteis $ls[4]) @($esp)) }
        if (-not ($faixaOk -and $verOk)) { $ok = $false; Write-Host ("      {0} : faixa {1} versão {2}" -f $L, $faixaOk, $verOk) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'Y1.2' -Tipo Reproducao 'Linha de campos (7.3.1: abaixo da moldura): "PC: PC-EXEMPLO · Windows 11 · IP · Administrador"; sem elevação => "Sem elevação" em amarelo; identidade SEM repetir o privilégio' {
    # 7.8 — separador " · " da proposta HTML (antes " | ")
    # 7.7 — sobre os OBJETOS: cada linha comparada SEGMENTO A SEGMENTO (texto exato de cada segmento)
    # 7.3.1 — referência visual ("PC: ... Usuário logado: ..."): a linha de campos é a 4ª (depois da moldura) e abre com "PC: <computador>";
    # em 120 colunas a versão fica à direita dela (segmentos depois do privilégio)
    Reset-Cenario
    $a = @((Get-Tela 'ExecucaoOutraConta' 120 40).Linhas)
    $b = Get-Tela 'AcessoNegado' 120 40; $lb = @($b.Linhas)
    # rc8 (pedido do solicitante): IP da máquina entre o computador e o privilégio
    (Test-SequenciaIgual @(Get-TextosSegmentos $a[3] | Select-Object -First 9) @(' ', 'PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'IP 192.168.0.10', ' · ', 'Administrador')) -and
    (Test-SequenciaIgual (Get-TextosSegmentos $a[4]) @(' ', 'Conta da sessão: ', 'EMPRESA\maria')) -and
    (Test-SequenciaIgual (Get-TextosSegmentos $a[5]) @(' ', 'Conta de execução: ', 'EMPRESA\suporte.admin')) -and   # 7.10 (F6)
    (Test-SequenciaIgual @(Get-TextosSegmentos $lb[3] | Select-Object -First 9) @(' ', 'PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'IP 192.168.0.10', ' · ', 'Sem elevação')) -and
    (@(Find-SegmentoTela -Linhas $b.Linhas -Texto 'Sem elevação' -Cor 'Yellow' | Where-Object Linha -eq 3).Count -eq 1) }
Test-Caso -Id 'Y1.3' -Tipo Reproducao 'Separação entre blocos (7.3.1: estilo do painel de referência): LINHA EM BRANCO antes da segurança, das políticas, do menu e do rodapé; nenhum "─"; nenhuma linha em branco na tela compacta' {
    # 7.7 — sobre os OBJETOS: posição pelos segmentos-âncora
    # 7.3.1 — os separadores "─" (proposta 7.8) deram lugar a linhas em branco, como na referência visual; a moldura "=" fica só no topo
    Reset-Cenario
    $t = Get-Tela 'ExecucaoOutraConta' 120 60; $ls = @($t.Linhas)
    $branca = { param([int]$i) ($i -ge 1) -and (@(Get-SegmentosUteis $ls[$i - 1]).Count -eq 0) }
    $iSeg = Get-IndiceLinhaTela -Linhas $t.Linhas -Texto $Script:TituloSegT
    $iMenu = Get-IndiceLinhaTela -Linhas $t.Linhas -Texto '--- LIMPEZA E MANUTENÇÃO ---'   # (esta suíte desenha sem o bloco das políticas)
    $iLog = Get-IndiceLinhaTela -Linhas $t.Linhas -Padrao ('^'+[regex]::Escape($Script:PrefixoEvidencias730))
    $c = Get-Tela 'ExecucaoOutraConta' 80 25
    ($t.Nivel -eq 0) -and ($iSeg -gt 0) -and ($iMenu -gt $iSeg) -and ($iLog -gt $iMenu) -and (& $branca $iSeg) -and (& $branca $iMenu) -and (& $branca $iLog) -and
    (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao $SEP).Count -eq 0) -and (@(Find-SegmentoTela -Linhas $c.Linhas -Padrao $SEP).Count -eq 0) -and
    (@(@($c.Linhas) | Where-Object { @(Get-SegmentosUteis $_).Count -eq 0 }).Count -eq 0) }
Test-Caso -Id 'Y1.4' -Tipo Reproducao 'Painel: "--- SEGURANÇA DO DISPOSITIVO ---" (7.3.1) à esquerda e "Consulta às HH:mm · há N min · válida até HH:mm[ · somente leitura]" terminando na margem direita; sem espaço, a consulta logo abaixo' {
    # 7.8 — textos da proposta HTML + a validade (rc4) na linha; sem espaço, a forma média
    # (sem "somente leitura"); vencida, "Consulta ANTIGA" (abaixo)
    # 7.7 — sobre os OBJETOS: bordas da linha do painel (1º e último segmento úteis, largura)
    # 7.3.1 — título de seção no estilo da referência (mais longo): 120 = forma completa na linha; 100 = forma média na linha;
    # 80 = a consulta COMPLETA quebrada na linha de baixo (recuo 3), nada cortado
    Reset-Cenario
    $ok = $true
    foreach ($larg in 80, 100, 120) {   # (nomes distintos: $l e $L seriam a mesma variável)
        $t = Get-Tela 'TodosConformes' $larg 40; $ls = @($t.Linhas)
        $i = Get-IndiceLinhaTela -Linhas $t.Linhas -Texto $Script:TituloSegT
        # 7.3.5+ — o título "--- SEGURANÇA DO SISTEMA ---" é 4 colunas mais curto: em 100 cabe a forma completa e em 80 a média, ao lado do título
        $dir = if ($Script:Desde735) { if ($larg -eq 80) { '^Consulta às \d\d:\d\d · há 3 min · válida até \d\d:\d\d$' } else { '^Consulta às \d\d:\d\d · há 3 min · válida até \d\d:\d\d · somente leitura$' } }
                elseif ($larg -eq 100) { '^Consulta às \d\d:\d\d · há 3 min · válida até \d\d:\d\d$' } else { '^Consulta às \d\d:\d\d · há 3 min · válida até \d\d:\d\d · somente leitura$' }
        $linhaOk = if ($larg -eq 80 -and -not $Script:Desde735) { ($i -ge 0) -and (@(Get-SegmentosUteis $ls[$i]).Count -eq 1) -and (Test-MargemLinha -Linha $ls[$i] -Margem 1) -and
                                       (@(Get-TextosSegmentosUteis $ls[$i + 1]).Count -eq 1) -and ((@(Get-TextosSegmentosUteis $ls[$i + 1]))[0] -cmatch $dir) -and (Test-MargemLinha -Linha $ls[$i + 1] -Margem 3) }
                   else { ($i -ge 0) -and (Test-LinhaBordas -Linha $ls[$i] -Esquerda $Script:TituloSegT -DireitaPadrao $dir -Largura ($larg - 1) -Margem 1) }
        if (-not $linhaOk) { $ok = $false; Write-Host "      $larg : linha $i" -ForegroundColor Yellow }
    }
    $ant = Get-Tela 'CacheAntigo' 120 40
    $ok -and (@(Find-SegmentoTela -Linhas $ant.Linhas -Padrao '^Consulta ANTIGA: \d\d/\d\d \d\d:\d\d').Count -eq 1) }
Test-Caso -Id 'Y1.5' -Tipo Reproducao 'Itens do painel como na proposta: "TPM 2.0 [OK] Pronto para uso", "Secure Boot [OK] Ativado", "Certificados UEFI [PENDENTE] Aguardando reinício"; opção 7 no rodapé' {
    # 7.8 — proposta HTML: item, depois o estado; a dica da opção 7 passou para o rodapé
    # 7.7 — sobre os OBJETOS: segmentos úteis de cada item, na ordem, e o espaçamento entre rótulo e estado
    Reset-Cenario
    $t = Get-Tela 'UefiAguardandoReinicio' 120 40; $ls = @($t.Linhas)
    # 7.3.1 — itens da seção com recuo 2 (um a mais que o título "--- SEGURANÇA DO DISPOSITIVO ---"), como na referência visual
    $item = { param($e) @(for ($i = 0; $i -lt $ls.Count; $i++) { if ((Test-SequenciaIgual (Get-TextosSegmentosUteis $ls[$i]) $e) -and (Test-MargemLinha -Linha $ls[$i] -Margem 2) -and (Get-EspacoEntre -Linha $ls[$i] -A $e[1] -B $e[2]) -ge 2) { $i } }) }
    $iD = @(Find-SegmentoTela -Linhas $t.Linhas -Padrao ('^'+[regex]::Escape($Script:PrefixoEvidencias730)) | ForEach-Object Linha)
    $semDicaAntiga = @(Find-SegmentoTela -Linhas $t.Linhas -Padrao '^7: nova consulta').Count -eq 0
    (@(& $item @('TPM 2.0', '[OK]', 'Pronto para uso')).Count -eq 1) -and (@(& $item @('Secure Boot', '[OK]', 'Ativado')).Count -eq 1) -and
    (@(& $item @('Certificados UEFI', $Script:PendenteT, 'Aguardando reinício')).Count -eq 1) -and   # 7.3.5+: [ATENÇÃO]
    ($iD.Count -eq 1) -and (@(Get-SegmentosUteis $ls[$iD[0]]).Count -eq 1) -and (Test-MargemLinha -Linha $ls[$iD[0]] -Margem 1) -and $semDicaAntiga }
Test-Caso -Id 'Y1.6' -Tipo Reproducao 'Rótulos do menu da proposta (0–14), com a 13 descrevendo a política AD da rc6 (7.3.6+: também 15 "Rede" e 16 "Impressão", com as descrições, no grupo "Rede e impressão" antes de "Configuração")' {
    Reset-Cenario
    $m = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false -AutorizacaoManual ([pscustomobject]@{ Autorizado = $false }) -AutorizacaoAD ([pscustomobject]@{ Autorizado = $false; Motivos = @('[TRAVA] trava global ativa (ExcluirContasLocais=false) — nenhuma exclusão em nenhuma política') })
    $r = @{}; foreach ($g in $m.Grupos) { foreach ($i in $g.Itens) { $r["$($i.Numero)"] = "$($i.Texto)" } }
    # 7.5 — 5 = submenu das políticas de perfis; 13 = atalho legado da regra AD >9 meses
    # 7.8 — proposta HTML: "Manutenção completa" com o subtítulo "Servicing + limpeza + levantamento; sem exclusão" (e subtítulos nas 9 e 14)
    $esp = [ordered]@{ '1' = 'Manutenção rápida'; '2' = 'Manutenção completa'; '3' = 'Limpar temporários'; '4' = 'Limpar navegadores'; '5' = 'Perfis inativos — políticas'
                       '6' = 'Auditoria do sistema'; '7' = 'Diagnóstico e detalhes'; '8' = 'Sincronizar data e hora'; '9' = 'Simular operação'; '10' = 'Configurações'   # 7.3.3 — rótulo da 7 da tela aprovada (antes 'Atualizar diagnóstico / detalhes')
                       # 7.9 — 13 = seleção de perfis SEM BACKUP (o mesmo fluxo do item 3 da opção 5)
                       '11' = 'Verificar e reparar o Windows'; '12' = 'Atualizar certificados UEFI'; '13' = 'Perfis SEM BACKUP — seleção'; '14' = 'Agendar reparo no próximo início'; '0' = 'Sair' }
    # 7.3.6+: as opções 15 e 16 (submenus da Rede e da Impressão), com rótulo exato
    if ($Script:Desde736) { $esp['15'] = 'Rede'; $esp['16'] = 'Impressão' }
    # 8.0.0+: as opções 17, 18 e 19 (Atendimento), com rótulo exato
    if ($Script:Desde800) { $esp['17'] = 'Análise de problemas'; $esp['18'] = 'Programas e inicialização'; $esp['19'] = 'Atendimento' }
    $dif = @($esp.Keys | Where-Object { $r[$_] -cne $esp[$_] })
    if ($dif.Count) { Write-Host ("      diferentes: {0}" -f (($dif | ForEach-Object { "$_='$($r[$_])'" }) -join '; ')) -ForegroundColor Yellow }
    $d = @{}; foreach ($g in $m.Grupos) { foreach ($i in $g.Itens) { $d["$($i.Numero)"] = "$($i.Descricao)" } }
    $descOk = ($d['2'] -ceq 'Servicing + limpeza + levantamento; sem exclusão') -and ($d['9'] -ceq 'Resultados planejados separados dos realizados') -and ($d['14'] -ceq 'Execução pendente de reinicialização') -and
              (@($d.Keys | Where-Object { $_ -notin '2', '9', '14' -and $d[$_] }).Count -eq 0)
    if ($Script:Desde736) {
        # 7.3.6+: 15 e 16 com as descrições do submenu; as demais (exceto 2, 9 e 14) continuam sem descrição
        $descOk = ($d['2'] -ceq 'Servicing + limpeza + levantamento; sem exclusão') -and ($d['9'] -ceq 'Resultados planejados separados dos realizados') -and ($d['14'] -ceq 'Execução pendente de reinicialização') -and
                  ($d['15'] -ceq 'Configuração, conectividade e cache de DNS') -and ($d['16'] -ceq 'Diagnóstico, trabalhos travados e Spooler') -and
                  (@($d.Keys | Where-Object { $_ -notin '2', '9', '14', '15', '16' -and $d[$_] }).Count -eq 0)
    }
    if ($Script:Desde800) {
        # 8.0.0+: 17, 18 e 19 com as descrições do modelo; as demais (exceto 2, 9, 14, 15 e 16) continuam sem descrição
        $descOk = ($d['2'] -ceq 'Servicing + limpeza + levantamento; sem exclusão') -and ($d['9'] -ceq 'Resultados planejados separados dos realizados') -and ($d['14'] -ceq 'Execução pendente de reinicialização') -and
                  ($d['15'] -ceq 'Configuração, conectividade e cache de DNS') -and ($d['16'] -ceq 'Diagnóstico, trabalhos travados e Spooler') -and
                  ($d['17'] -ceq 'Telas azuis, travamentos, lentidão e proteção (só leitura)') -and ($d['18'] -ceq 'Instalados, o que inicia com o Windows e CSV') -and
                  ($d['19'] -ceq 'Chamado, técnico e histórico desta máquina') -and
                  (@($d.Keys | Where-Object { $_ -notin '2', '9', '14', '15', '16', '17', '18', '19' -and $d[$_] }).Count -eq 0)
    }
    # 7.3.1 — grupos por ASSUNTO (referência visual); números, rótulos e descrições (no modelo) inalterados
    # 7.3.6+: o grupo "Rede e impressão" (15 e 16) entre "Perfis de usuário" e "Configuração", e nenhuma opção fora das esperadas
    $gruposEsp = if ($Script:Desde800) { 'Limpeza e manutenção|Diagnóstico|Sistema e segurança|Perfis de usuário|Rede e impressão|Atendimento|Configuração' } elseif ($Script:Desde736) { 'Limpeza e manutenção|Diagnóstico|Sistema e segurança|Perfis de usuário|Rede e impressão|Configuração' } else { 'Limpeza e manutenção|Diagnóstico|Sistema e segurança|Perfis de usuário|Configuração' }
    $extrasOk = (-not $Script:Desde736) -or (@($r.Keys | Where-Object { -not $esp.Contains($_) }).Count -eq 0)
    # 7.3.6+: 15 e 16 estão DENTRO do grupo "Rede e impressão" (só elas, nessa ordem) — não basta o título do grupo na sequência
    $grupoRedeOk = (-not $Script:Desde736) -or ((@(@($m.Grupos | Where-Object { "$($_.Titulo)" -ceq 'Rede e impressão' }) | ForEach-Object { @($_.Itens) } | ForEach-Object { "$($_.Numero)" }) -join ',') -ceq '15,16')
    # 8.0.0+: 17, 18 e 19 DENTRO do grupo "Atendimento" (só elas, nessa ordem)
    $grupoAtendOk = (-not $Script:Desde800) -or ((@(@($m.Grupos | Where-Object { "$($_.Titulo)" -ceq 'Atendimento' }) | ForEach-Object { @($_.Itens) } | ForEach-Object { "$($_.Numero)" }) -join ',') -ceq '17,18,19')
    ($dif.Count -eq 0) -and $descOk -and $extrasOk -and $grupoRedeOk -and $grupoAtendOk -and (@($m.Grupos | ForEach-Object Titulo) -join '|') -ceq $gruposEsp }
Test-Caso -Id 'Y1.7' -Tipo Reproducao 'Cores do menu: números e rótulos na cor de leitura (7.3.1: TODOS, a 7 inclusive — o ciano fica só nos títulos, como na referência visual); notas INTEIRAS na cor do estado, sob o item, com inicial maiúscula' {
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
    ($o7.Rotulo -ceq 'Diagnóstico e detalhes') -and ($o7.CorNumero -eq 'Padrao') -and ($o7.CorRotulo -eq 'Padrao') -and ($o1.Rotulo -ceq 'Manutenção rápida') -and ($o1.CorNumero -eq 'Padrao') -and ($o1.CorRotulo -eq 'Padrao') -and
    ($o12.Rotulo -ceq 'Atualizar certificados UEFI') -and ($o13.Rotulo -ceq 'Perfis SEM BACKUP — seleção') -and   # 7.9 — rótulo da seleção sem backup
    (& $nota $o12 'Desativado na configuração') -and (& $nota $o13 'Remoção bloqueada' '[SÓ AVALIAÇÃO]') -and ($segNota.Count -ge 1) -and (@($segNota | Where-Object C -ne 'Yellow').Count -eq 0) }   # 7.5: "Só avalia" primeiro
Test-Caso -Id 'Y1.8' -Tipo Reproducao 'Duas colunas (7.3.1: estilo do painel de referência): "[ 0] Sair" é a última opção da coluna ESQUERDA, alinhado com o "[ 1]" (com linha em branco antes no nível 0)' {
    # 7.7 — sobre os OBJETOS: opções pela estrutura número/espaço/rótulo
    # 7.3.1 — antes "0 Sair" ficava à direita, na altura do 9 (proposta 7.8); na referência ele fecha o menu, separado
    Reset-Cenario
    $ok = $true
    foreach ($d in @(@(100, 30), @(120, 40), @(120, 60))) {
        $t9 = Get-Tela 'ExecucaoOutraConta' $d[0] $d[1]; $op = @(Get-OpcoesMenuTela -Linhas $t9.Linhas); $ls = @($t9.Linhas)
        $o1 = @($op | Where-Object { $_.Numero -eq 1 }); $o0 = @($op | Where-Object { $_.Numero -eq 0 -and $_.Rotulo -ceq 'Sair' })
        $esq = @($op | Where-Object { $o1.Count -and $_.Coluna -eq $o1[0].Coluna } | Sort-Object Linha)
        # nível 0: a metade ESQUERDA da linha acima do "[ 0]" está vazia (a coluna da direita pode ter conteúdo nessa linha)
        $antes = @(if ($o0.Count -eq 1) { Find-SegmentoTela -Linhas @(, $ls[$o0[0].Linha - 1]) | Where-Object { ([string]$_.T).Trim() -and $_.Coluna -lt [int]($d[0] / 2) } })
        $branca = ($t9.Nivel -ge 1) -or ($o0.Count -eq 1 -and $antes.Count -eq 0)
        if ($o1.Count -ne 1 -or $o0.Count -ne 1 -or $o0[0].Coluna -ne $o1[0].Coluna -or $esq[-1].Numero -ne 0 -or -not $branca) { $ok = $false; Write-Host ("      {0}x{1} (nível {2})" -f $d[0], $d[1], $t9.Nivel) -ForegroundColor Yellow }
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
    # 8.0.0+: o prompt anuncia o guia das opções ("?"), declarado em Show-MenuTecnico
    $promptT = if ($Script:Desde800) { ' Escolha uma opção (? = guia): ' } else { ' Escolha uma opção: ' }
    $p = @($reg | Where-Object { $_.Texto -ceq $promptT })
    $ok = ($p.Count -eq 1) -and ($p[0].Cor -eq 'Cyan') -and ($p[0].SemQuebra -eq $true) -and ((Get-Chamadas 'Read-Host:') -eq 1)
    if (-not $ok) { Write-Host ("      registros: {0} | prompt: {1} | cor: {2} | sem quebra: {3} | read: {4}" -f $reg.Count, $p.Count, $(if ($p.Count) { $p[0].Cor }), $(if ($p.Count) { $p[0].SemQuebra }), (Get-Chamadas 'Read-Host*')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'Y1.11' -Tipo Regressao 'Privilégio nunca omitido: nível compacto máximo (título/computador numa linha) e layout mínimo (30 colunas) mostram "Administrador"/"Sem elevação"' {
    # 7.7 — sobre os OBJETOS: nível/layout da tela e o SEGMENTO do privilégio
    Reset-Cenario
    $a = Get-Tela 'ModoSimulacao' 80 12 -SemAdm
    $b = Get-Tela 'TodosConformes' 30 40
    # 7.3.1 — o nível compacto máximo passou de 7 a 8 (a moldura do novo estilo ganhou o nível 4)
    ($a.Nivel -eq 8) -and (@(Find-SegmentoTela -Linhas $a.Linhas -Texto 'Sem elevação').Count -ge 1) -and ($b.Layout -eq 'Minima') -and (@(Find-SegmentoTela -Linhas $b.Linhas -Texto 'Administrador').Count -ge 1) }
Test-Caso -Id 'Y1.12' -Tipo Regressao 'Janela estreita (25 colunas, sem elevação): "próximo início" inteiro na mesma linha, com [ADM] em linha própria' {
    # 7.7 — sobre os OBJETOS: "próximo início" num ÚNICO segmento de uma única linha; largura de cada linha (por segmento) <= 24
    Reset-Cenario
    $t = Get-Tela 'TodosConformes' 25 40 -SemAdm
    $p = @(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'próximo início')
    ($p.Count -eq 1) -and (@(@($t.Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt 24 }).Count -eq 0) }
Test-Caso -Id 'Y1.13' -Tipo Positivo 'Tela da proposta a 120x40 (dados fictícios): mesma ordem de blocos, sem passar da largura e com todas as opções (7.3.6+: 0–16, cada uma uma vez)' {
    # 7.7 — sobre os OBJETOS: cada bloco reconhecido pelos SEGMENTOS da linha, na ordem; largura por segmento; opções pela estrutura
    Reset-Cenario
    $t = Get-Tela 'UefiAguardandoReinicio' 120 40; $ls = @($t.Linhas)
    $curta = if ($Script:Versao -match '^(\d+)\.(\d+)') { '{0}.{1}' -f $Matches[1], $Matches[2] } else { $Script:Versao }
    $u = { param($l) @(Get-TextosSegmentosUteis $l) }
    # 7.3.1 — ordem dos blocos no estilo do painel de referência: moldura e faixa, "PC: ..." com a versão à direita, seção da
    # segurança, seções do menu lado a lado (por assunto), "[ 0] Sair" no fim da coluna esquerda e o rodapé
    $ordem = @(
        { param($l) $x = @(& $u $l); ($x.Count -eq 1) -and ($x[0] -cmatch '^=+$') }
        { param($l) Test-SequenciaIgual (& $u $l) @('MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO') }
        { param($l) $x = @(& $u $l); ($x.Count -eq 1) -and ($x[0] -cmatch '^=+$') }
        { param($l) $x = @(& $u $l); ($x.Count -ge 9) -and (Test-SequenciaIgual @($x | Select-Object -First 8) @('PC:', 'PC-EXEMPLO', '·', 'Windows 11', '·', 'IP 192.168.0.10', '·', 'Administrador')) -and ($x[-1] -cmatch 'Interface técnica · Interativo$') }
        { param($l) $x = @(& $u $l); ($x.Count -eq 2) -and ($x[0] -ceq $Script:TituloSegT) -and ($x[1] -cmatch '^Consulta às ') }
        { param($l) $x = @(& $u $l); ($x.Count -ge 2) -and ($x[0] -ceq 'TPM 2.0') -and ($x[1] -ceq '[OK]') }   # 7.8 — item, depois o estado
        { param($l) $x = @(& $u $l); ($x.Count -ge 2) -and ($x[0] -ceq 'Secure Boot') -and ($x[1] -ceq '[OK]') }
        { param($l) $x = @(& $u $l); ($x.Count -ge 2) -and ($x[0] -ceq 'Certificados UEFI') -and ($x[1] -ceq $Script:PendenteT) }
        { param($l) Test-SequenciaIgual (& $u $l) @('--- LIMPEZA E MANUTENÇÃO ---', '--- SISTEMA E SEGURANÇA ---') }
        { param($l) Test-SequenciaIgual (& $u $l) @('[ 1]', 'Manutenção rápida', '[ 8]', 'Sincronizar data e hora') }
        { param($l) (Test-SequenciaIgual @(& $u $l | Select-Object -First 2) @('[ 9]', 'Simular operação')) }   # (a coluna da direita pode ter conteúdo na mesma linha)
        { param($l) Test-SequenciaIgual (& $u $l) @('[ 0]', 'Sair') }
        { param($l) $x = @(& $u $l); ($x.Count -ge 1) -and ($x[0] -cmatch ('^'+[regex]::Escape($Script:PrefixoEvidencias730))) }
    )
    $pos = -1; $ok = $true; $n = 0
    foreach ($cond in $ordem) { $n++; $k = -1; for ($i = $pos + 1; $i -lt $ls.Count; $i++) { if (& $cond $ls[$i]) { $k = $i; break } }; if ($k -lt 0) { $ok = $false; Write-Host "      bloco $n fora de ordem/ausente" -ForegroundColor Yellow; break }; $pos = $k }
    $op = @(Get-OpcoesMenuTela -Linhas $t.Linhas)
    $ok -and (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt 119 }).Count -eq 0) -and (@($Script:OpcoesMenuT | Where-Object { $n0 = $_; @($op | Where-Object Numero -eq $n0).Count -ne 1 }).Count -eq 0) }   # 7.3.6+: as opções do contrato (0–16); antes, 0–14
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
    # 7.3.1 — linha de campos do novo estilo: "PC: <computador> · Windows · IP · privilégio" (logo abaixo da moldura)
    # 7.3.5+ — o cabeçalho da proposta visual também nas telas secundárias: "Windows 11 | PC-EXEMPLO | IP | privilégio"
    ((Find-SequenciaRegistros -Registros $reg -Textos $(if ($Script:Desde735) { @('Windows 11', ' | ', 'PC-EXEMPLO', ' | ', 'IP 192.168.0.10', ' | ', 'Administrador') } else { @('PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'IP 192.168.0.10', ' · ', 'Administrador') })) -ge 0) -and   # 7.8 — "·"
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
