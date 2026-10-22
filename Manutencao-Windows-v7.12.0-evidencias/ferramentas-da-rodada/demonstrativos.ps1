param([Parameter(Mandatory = $true)][string]$Raiz, [Parameter(Mandatory = $true)][string]$Saida)
# Evidências DEMONSTRATIVAS da 7.12.0 com dados FICTÍCIOS: relatório HTML/JSON/console de uma sessão inventada (todas as
# categorias de alvo, real e simulada) e transcrições do painel e dos detalhes da opção 7 em vários tamanhos. Carrega o código
# pelo harness das suítes (sandbox; nenhuma coleta real); só GRAVA em -Saida.
$ErrorActionPreference = 'Stop'
$T = Join-Path $Raiz 'Tests'
. (Join-Path $T 'Harness.ps1'); . (Join-Path $T 'TelaObjetos.ps1'); . (Join-Path $T 'Fixturas-Painel.ps1')
$ScriptPath = Join-Path $Raiz 'Manutencao-Windows.ps1'
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwdemo'
[void][IO.Directory]::CreateDirectory($Saida)
$utf8 = New-Object Text.UTF8Encoding($false)
$grava = { param([string]$Nome, [string]$Texto) [IO.File]::WriteAllText((Join-Path $Saida $Nome), ($Texto -replace "`r?`n", "`r`n"), $utf8) }
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
try {
    # ---------------- painel e detalhes ----------------
    $fx = @{}; foreach ($f in (Get-FixturasPainel)) { $fx[$f.Nome] = $f }
    $txtTela = { param($Linhas) ((@($Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) -join "`n") }
    foreach ($n in 'TodosConformes', 'ExecucaoOutraConta', 'UefiAguardandoReinicio', 'ContaLocalEmMaquinaAD', 'SessaoSistema') {
        foreach ($d in @(@(80, 25), @(80, 45), @(120, 25), @(120, 45), @(60, 20))) {
            Set-EstadoFixtura -Fixtura $fx[$n]
            $t = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura $d[0] -Altura $d[1] -Politicas (Get-ModeloPoliticasAtual)
            $ascii = ConvertTo-TextoAsciiTela -Texto (& $txtTela $t.Linhas)
            & $grava ('painel-{0}-{1}x{2}.txt' -f $n, $d[0], $d[1]) ("DADOS FICTÍCIOS — Manutenção Windows {0} — {1} — {2}x{3}`n{4}`n" -f $Script:Versao, $n, $d[0], $d[1], (& $txtTela $t.Linhas))
            if ($d[0] -eq 80 -and $d[1] -eq 25) { & $grava ('painel-{0}-80x25-ascii.txt' -f $n) ("DADOS FICTÍCIOS (modo ASCII)`n{0}`n" -f $ascii) }
        }
        Set-EstadoFixtura -Fixtura $fx[$n]
        $l = New-Object System.Collections.ArrayList
        Add-LinhasDetalhes -Destino $l -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $Script:Estado.DiagnosticoTentativa -SolicitacaoUEFI $Script:Estado.SolicitacaoUEFI -LogCompleto $Script:Estado.LogFile -Largura 100 `
            -Identidade $Script:Estado.Identidade -Sistema (Get-ModeloCabecalhoAtual).Sistema -Contexto (Get-ModeloCabecalhoAtual).Contexto -ConsultaAD $Script:Estado.PoliticaInativosAD -Menu (Get-ModeloMenuAtual) `
            -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio') -EnderecosIP $Script:Ambiente.EnderecosIP -Plano $null -Tema $null -Relatorio (Get-ModeloRelatorioFinalAtual)
        & $grava ('detalhes-opcao7-{0}-100.txt' -f $n) ("DADOS FICTÍCIOS — detalhes da opção 7 — {0}`n{1}`n" -f $n, (& $txtTela $l))
    }
    # ---------------- sessão fictícia: plano real e plano simulado ----------------
    Reset-TodosMocks; Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) }
    $Script:Config = Get-DefaultConfig
    $Script:Estado.RunId = 'DEMO00071200'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.Inicio = (Get-Date).AddMinutes(-7)
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-FICTICIO'; SO = 'Windows 11 Pro'; Build = 26100; Geracao = 'Windows 11'; TipoIngresso = 'AD'; Administrador = $true; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'; IngressoVerificado = $true }
    $Script:Estado.Identidade = [pscustomobject]@{ Sessao = [pscustomobject]@{ Conta = 'EMPRESA\maria.ficticia'; Status = 'Verificada'; Dominio = 'EMPRESA' }; Execucao = [pscustomobject]@{ Conta = 'EMPRESA\suporte.ficticio' } }
    $D = 'S-1-5-21-7-7-7'
    $mk = { param([string]$Nome, [int]$Rid, [string]$Acao, [string]$Estado = 'Autorizado', [string]$Regra = 'Local180')
        [pscustomobject]@{ Nome = $Nome; SID = "$D-$Rid"; Tipo = 'Domínio'; SemPerfil = $false; Caminho = "C:\Users\$Nome"; Regra = $Regra; RegraRotulo = $(switch ($Regra) { 'Local180' { 'Local >180 dias (com backup)' } 'AD9Meses' { 'AD >9 meses (sem backup)' } default { $Regra } }); Estado = $Estado
                           Backup = $(if ($Regra -eq 'Local180') { 'Obrigatorio' } else { 'Nenhum' }); Acao = $Acao; BackupResultado = $(if ($Regra -eq 'Local180' -and $Acao -eq 'Removido') { 'criado e verificado' } else { 'SEM BACKUP' }); EstadoAD = 'NaoConsultado'
                           UltimoUsoLocalUtc = '2025-03-01T00:00:00Z'; UltimoLogonADUtc = $null; Motivos = @('motivo fictício de demonstração'); PosCondicao = $(if ($Acao -in @('Removido', 'Já ausente')) { [pscustomobject]@{ Completa = $true } } else { $null }); Revalidacao = 'Aprovada'; ResultadoExecucao = $null } }
    $p1 = [pscustomobject]@{ OperationId = 'DEMO-OP-POLITICAS'; Escopo = 'Todas'; Modo = 'Remocao'; Origem = 'Menu'; Itens = @((& $mk 'ana.removida' 2001 'Removido'), (& $mk 'bruno.erro' 2002 'Erro (etapa Efeito)' 'Autorizado' 'AD9Meses'), (& $mk 'carla.ja' 2003 'Já ausente'), (& $mk 'davi.bloqueado' 2004 'nenhuma' 'Bloqueado'), (& $mk 'elisa.abortada' 2005 'Abortado na revalidação')); StatusConsultaAD = 'Completa'; ADConsultado = $true; ColetadaEmSeg = 1 }
    $p2 = [pscustomobject]@{ OperationId = 'DEMO-OP-SIMULACAO'; Escopo = 'Todas'; Modo = 'Simulacao'; Origem = 'Menu'; Itens = @((& $mk 'fabio.simulado' 2006 'Simulado'), (& $mk 'gil.erro.simulado' 2007 'Erro (simulação, etapa Efeito)')); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false; ColetadaEmSeg = 2 }
    foreach ($p in $p1, $p2) { $p | Add-Member -Force -NotePropertyName Contadores -NotePropertyValue (Get-ContadoresPlano @($p.Itens)); Add-PlanoHistorico -Plano $p }
    $Script:Estado.LogFile = 'C:\ProgramData\Manutencao-Windows\Logs\Manutencao_Windows_2026-10-11_120000_DEMO00071200.log'
    Register-Solicitacao -Modulos @('Perfis inativos (políticas)', 'Perfis inativos 365') -Origem 'Menu'
    $Script:Stats.UsuariosAbortados = 1; $Script:Stats.UsuariosComFalha = 1; $Script:Stats.UsuariosExcluidos = 1; $Script:Stats.Erros = 2
    $Script:Mensagens.Erros = @('Falha fictícia na etapa Efeito de bruno.erro (demonstração)', 'Comando de remoção fictício falhou; a pós-condição confirma a ausência (demonstração N3)')
    Set-StatusModulo 'Perfis inativos (políticas)' 'PARCIAL' -Realizado $false -Efeito 'Parcial' -EfeitosConfirmados 1 -EfeitosNaoRealizados 2 -Resultado 'removidos=1; abortados=1; falhas=1; simulados=0; já ausentes=1' -Motivo 'demonstração' -DuracaoSegundos 12.3
    Set-StatusModulo 'Perfis inativos 365' 'CONCLUÍDO' -Realizado $true -Efeito 'Nenhum' -EfeitosConfirmados 0 -EfeitosNaoRealizados 0 -Resultado 'removidos=0; abortados=0; falhas=0; simulados=0; efeito não confirmado=1' -Motivo 'demonstração (N3)' -DuracaoSegundos 1.2
    Add-EfeitosAlvosModulo -Nome 'Perfis inativos 365' -Contadores ([pscustomobject]@{ NaoConfirmados = 1; JaAusentes = 0 })
    $null = Add-OperacaoRegistro -Tipo 'PoliticasPerfis' -Rotulo 'políticas de perfis (demonstração)' -Modulo 'Perfis' -Itens 1 -Ignorados 2 -InicioSeg 1 -Resultado 'removidos=1; abortados=1; falhas=1'
    $Script:Estado.StatusFinal = Get-StatusFinal; $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal $Script:Estado.StatusFinal
    $snap = New-SnapshotExecucao
    $pubs = @([pscustomobject]@{ Artefato = 'JSON'; Caminho = 'C:\ProgramData\Manutencao-Windows\Logs\Manutencao_Windows_DEMO00071200.json'; Estado = 'Publicado'; Motivo = ''; Sha256 = ('A1B2' * 16); HoraCivil = (Get-Date).ToString('o') })
    & $grava 'relatorio-demonstrativo.html' (ConvertTo-RelatorioHtml -Snapshot $snap -Publicacoes $pubs)
    & $grava 'relatorio-demonstrativo.json' ((ConvertTo-ObjetoRelatorioJson -Snapshot $snap) | ConvertTo-Json -Depth 20)
    & $grava 'relatorio-demonstrativo-console.txt' ("DADOS FICTÍCIOS — relatório final do console`n" + ((@(Get-LinhasRelatorioFinal -Snapshot $snap -Publicacoes $pubs) | ForEach-Object { $_.Texto }) -join "`n"))
    Write-Host ("demonstrativos gravados em {0}: {1} arquivo(s)" -f $Saida, @(Get-ChildItem -LiteralPath $Saida -File).Count)
} finally { Reset-TodosMocks; Remove-SandboxTmp }
