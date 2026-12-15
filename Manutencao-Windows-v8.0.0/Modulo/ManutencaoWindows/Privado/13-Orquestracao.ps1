# Manutenção Windows Unificada — módulo ManutencaoWindows
# 13-Orquestracao
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 13 função(ões) foram para 13b-Servicing-Sistema.ps1, com o mesmo texto.
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 13 — ORQUESTRAÇÃO, RELATÓRIOS E CÓDIGO DE SAÍDA
# =============================================================================

# =============================================================================
#  7.3.0 — SERVICING: CHKDSK /scan, DISM RestoreHealth, SFC, DISM componentes
#  Fontes (consultadas em 25/09/2026, a revalidar):
#   - CHKDSK: learn.microsoft.com/windows-server/administration/windows-commands/chkdsk
#   - SFC após DISM RestoreHealth: support.microsoft.com (Using System File Checker)
#   - WinSxS: learn.microsoft.com/.../clean-up-the-winsxs-folder
# =============================================================================

<#
Executa um módulo da manutenção isolando a falha: o erro vai para o log (com a pilha no detalhe) e o status do módulo
fica FALHOU, sem interromper os módulos seguintes.
#>
function Invoke-ComProtecao {
    param([scriptblock]$Acao, [string]$Nome)
    try { & $Acao }
    catch {
        Write-Log ("Falha no módulo '{0}': {1}" -f $Nome, (Get-ErroDescricao $_)) 'ERRO'
        Write-Log ("Detalhe: {0}" -f $_.ScriptStackTrace) 'DETAL' -SemConsole
        Set-StatusModulo $Nome 'FALHOU'
    }
}

<#
EFEITO (disco): limpeza rápida ou completa (Windows\Temp, Prefetch só na completa, temporários dos perfis e caches dos
navegadores), com o espaço livre antes e depois no log fora da simulação.
#>
function Start-Cleanup {
    param([switch]$Rapida)
    Write-Titulo $(if ($Rapida) { 'LIMPEZA RÁPIDA' } else { 'LIMPEZA COMPLETA' })
    $antes = Get-EspacoLivre

    Clear-WindowsTemp
    if ($Rapida) { Set-StatusModulo 'Prefetch' 'IGNORADO' } else { Clear-Prefetch }
    Clear-UserTemp
    Clear-BrowserCaches

    if (-not $Script:Estado.Simulacao) {
        $depois = Get-EspacoLivre
        Write-Log ('Espaço livre em {0}: antes {1} | depois {2} | variação {3}' -f `
            $env:SystemDrive, (Format-Bytes $antes), (Format-Bytes $depois), (Format-Bytes ($depois - $antes))) 'INFO'
    }
}


function Invoke-PreparacaoInicial {
    <#
      Preparação ÚNICA por execução, depois da decisão de elevação e antes do
      menu/despacho:
        1. sincronização de hora (execução operacional: Interativo/Corporativo);
        2. verificação de TPM, Secure Boot e certificados UEFI (somente leitura);
        3. avaliação da referência temporal.
      Auditoria não sincroniza (só lê a fonte); Simulação só registra o que faria.
      Abrir o menu aciona SOMENTE isto — nenhuma exclusão acontece aqui.
    #>
    if ($Script:Estado.PreparacaoConcluida) { return }
    Write-Titulo 'PREPARAÇÃO INICIAL'
    if ($Script:Config.SincronizarHoraNoInicio) {
        Register-Solicitacao -Modulos @('Data/hora') -Origem 'Preparacao'
        Invoke-ComProtecao { Sync-SystemTime -Origem 'Preparacao' } 'Data/hora'
    } else { Write-Log 'SincronizarHoraNoInicio=false: sincronização inicial desativada.' 'INFO' }
    if ($Script:Config.VerificarSegurancaNoInicio) {
        Register-Solicitacao -Modulos @('TPM', 'Secure Boot', 'Certificados UEFI (inventário)') -Origem 'Preparacao'
        Invoke-ComProtecao { $null = Start-SystemDiagnostics -Origem 'Preparacao' } 'Diagnóstico'
    } else { Write-Log 'VerificarSegurancaNoInicio=false: verificação inicial desativada; o painel fica "Não consultado" até a opção 7.' 'INFO' }
    $Script:Estado.PreparacaoConcluida = $true
}

function Start-FullMaintenance {
    <#
      Manutenção completa (ordem justificada em Start-ServicingSistema):
        volume -> imagem -> arquivos do sistema -> componentes -> limpeza
        existente -> política de usuários -> relatório.
      Hora e verificações de segurança já rodaram na preparação (flag por
      RunId: não são repetidas).
      7.4.0 — a manutenção completa NUNCA exclui contas ou perfis, em nenhuma
      interface (na 7.3.0 a Técnica aplicava a política >365 dias sem backup).
      Aqui a política roda só como LEVANTAMENTO; a exclusão existe apenas como
      opção/tarefa explícita (menu Técnico 13 / -Tarefas ExcluirInativos365).
    #>
    param([string]$Origem = 'Menu')
    Write-Titulo 'MANUTENÇÃO COMPLETA'
    Register-Solicitacao -Tarefas @('Hora', 'Diagnostico', 'WindowsTemp', 'Prefetch', 'UserTemp', 'Navegadores') -Origem $Origem
    Invoke-PreparacaoInicial
    if ($Script:Config.ExecutarServicingNaManutencaoCompleta -and $Interface -ne 'Domestico') {
        Invoke-ComProtecao { Start-ServicingSistema -Origem $Origem } 'Servicing'
    }
    Invoke-ComProtecao { Start-Cleanup } 'Limpeza'
    if ($Interface -eq 'Domestico') {
        Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário'
        Write-Log 'Interface doméstica: usuários antigos apenas LISTADOS.' 'INFO'
    } else {
        # 7.5 — só AVALIAÇÃO local das três regras (decisão única), sem AD e sem remover
        Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Avaliar' -Origem $Origem } $Script:NomesModuloRegra['Todas']
        Write-Log 'Manutenção completa NÃO exclui perfis nem consulta o AD: as políticas foram só AVALIADAS localmente (perfis de domínio ficam indeterminados). Exclusão: opção 5 (ou 13) / tarefas RemoverPerfisLocal180, RemoverPerfisAD9Meses, RemoverPerfisLocal365.' 'INFO'
    }
}

<#
Nomes aceitos em -Tarefas na linha de comando; qualquer outro nome torna a execução inválida (TarefasInvalidas).
#>
function Get-TarefasValidas {
    return @('Diagnostico', 'AuditoriaUsuarios', 'Hora', 'WindowsTemp', 'Prefetch', 'UserTemp', 'Navegadores',
             'ExcluirInativos365', 'Servicing', 'ChkdskScan', 'DismRestoreHealth', 'Sfc',
             'DismComponentes', 'AtualizarCertificadosUEFI', 'Tudo',
             # rc6 — política Inativos9MesesAD: avaliação (somente leitura) e remoção
             'AvaliarInativosAD', 'RemoverPerfisInativosAD',
             # 7.5 — políticas de perfis pela decisão única: avaliar (todas as regras,
             # somente leitura) e remover POR REGRA (tarefa + permissões explícitas)
             'AvaliarPerfisInativos', 'RemoverPerfisLocal180', 'RemoverPerfisAD9Meses', 'RemoverPerfisLocal365')
}

# 7.5 — tarefas LEGADAS mantidas com mapeamento EXPLÍCITO (registrado no log):
# a semântica é a da 7.5. 7.3.4 — sem travas de configuração: a tarefa explícita
# basta (as antigas chaves de autorização são legadas, aceitas e ignoradas).
$Script:TarefasLegadasMapeadas = @{
    'ExcluirInativos365'      = "Tarefa legada 'ExcluirInativos365' = RemoverPerfisLocal365 (regra Local >365 dias, SEM backup; contas locais sem perfil só com LastLogon confiável). 7.3.4: sem travas de configuração (PermitirPoliticaLocal365, PermitirRemoverContaLocal e ExcluirInativos365SemBackup são legadas)."
    'RemoverPerfisInativosAD' = "Tarefa legada 'RemoverPerfisInativosAD' = RemoverPerfisAD9Meses (7.5: o logon no AD há mais de 9 meses basta, independente do uso local; SEM backup). 7.3.4: sem travas de configuração (PermitirPoliticaAD9Meses e PermitirRemoverPerfisInativosAD são legadas)."
}

# 7.4.0 — tarefas DESCONTINUADAS: recusadas com código 7 e orientação explícita,
# nunca convertidas em silêncio. 'ExclusaoUsuarios' significava AUDITORIA até a
# 7.2.x e EXCLUSÃO REAL na 7.3.0; qualquer mapeamento automático surpreenderia
# uma das duas bases de automações.
$Script:TarefasDescontinuadas = @{
    'ExclusaoUsuarios' = "'ExclusaoUsuarios' foi DESCONTINUADA na 7.4.0 (significava auditoria até a 7.2.x e exclusão real na 7.3.0). Use 'AuditoriaUsuarios' para listar ou 'RemoverPerfisLocal365' (legada: 'ExcluirInativos365') para excluir — SEM backup."
}

function Get-ModulosDaTarefa {
    <# Mapeia um valor de -Tarefas (ou opção de menu) para os módulos que ele deve executar. #>
    param([string]$Tarefa)
    switch ($Tarefa) {
        'Diagnostico'               { return @('Diagnóstico', 'TPM', 'Secure Boot', 'Certificados UEFI (inventário)') }
        'Hora'                      { return @('Data/hora') }
        'WindowsTemp'               { return @('Windows Temp') }
        'Prefetch'                  { return @('Prefetch') }
        'UserTemp'                  { return @('Temporários de perfis') }
        'Navegadores'               { return @(Get-CatalogoNavegadores | ForEach-Object { $_.Chave }) }
        'AuditoriaUsuarios'         { return @('Perfis de usuário') }
        'ExcluirInativos365'        { return @('Perfis inativos 365') }
        'Servicing'                 { return @('Volume (CHKDSK /scan)', 'Imagem (DISM RestoreHealth)', 'Arquivos do sistema (SFC)', 'Componentes (DISM)') }
        'ChkdskScan'                { return @('Volume (CHKDSK /scan)') }
        'DismRestoreHealth'         { return @('Imagem (DISM RestoreHealth)') }
        'Sfc'                       { return @('Arquivos do sistema (SFC)') }
        'DismComponentes'           { return @('Componentes (DISM)') }
        'AtualizarCertificadosUEFI' { return @('Certificados UEFI (atualização)') }
        'AvaliarInativosAD'         { return @($Script:NomeModuloInativosAD) }
        'RemoverPerfisInativosAD'   { return @($Script:NomeModuloInativosAD) }
        'AvaliarPerfisInativos'     { return @($Script:NomesModuloRegra['Todas']) }
        'RemoverPerfisLocal180'     { return @($Script:NomesModuloRegra['Local180']) }
        'RemoverPerfisAD9Meses'     { return @($Script:NomesModuloRegra['AD9Meses']) }
        'RemoverPerfisLocal365'     { return @($Script:NomesModuloRegra['Local365']) }
        default                     { return @() }
    }
}

function Start-CorporateRun {
    <#
      Não interativo e fail-closed. -Tarefas já foi validado em Invoke-Main,
      ANTES de qualquer mudança no relógio.
      Sem -Tarefas: Diagnostico + AuditoriaUsuarios.
      'Tudo' mantém o escopo da 7.2.x (Diagnostico, Hora, WindowsTemp,
      Prefetch, UserTemp, Navegadores, AuditoriaUsuarios) — NÃO inclui
      exclusão, servicing nem certificados, para não mudar automações antigas.
      7.4.0: 'ExclusaoUsuarios' é recusada (código 7) por Get-TarefasNormalizadas;
      a exclusão só ocorre com 'ExcluirInativos365' e as duas travas ligadas.
    #>
    Write-Titulo 'EXECUÇÃO CORPORATIVA (NÃO ASSISTIDA)'
    $norm = Get-TarefasNormalizadas -Entrada $Tarefas
    if ($norm.Erros.Count -gt 0) {
        foreach ($e in $norm.Erros) { Write-Log $e 'ERRO' }
        $Script:Estado.TarefasInvalidas = $true; Set-StatusModulo 'Tarefas' 'FALHOU' -Realizado $false; return
    }
    # 7.6 — expansão (padrão e 'Tudo') pela fonte única Get-TarefasEfetivas, a mesma do pré-voo
    $pedidas = @($norm.Lista)
    $lista = @(Get-TarefasEfetivas -Lista $pedidas)
    if ($pedidas.Count -eq 0) {
        Write-Log 'Nenhuma -Tarefas informada: apenas Diagnóstico e Auditoria (padrão conservador).' 'INFO'
    } elseif ($pedidas -contains 'Tudo') {
        Write-Log "'Tudo' = Diagnostico, Hora, WindowsTemp, Prefetch, UserTemp, Navegadores, AuditoriaUsuarios (sem exclusão, servicing ou certificados)." 'INFO'
    }
    $Script:Estado.TarefasExec = $lista
    $Script:Estado.TarefasSolicitadas = @($lista)
    Register-Solicitacao -Tarefas $lista -Origem 'Corporativo'
    Write-Log ('Tarefas: {0}' -f ($lista -join ', ')) 'INFO'

    foreach ($t in $lista) {
        switch ($t) {
            'Diagnostico'               { Invoke-ComProtecao { $null = Start-SystemDiagnostics -Origem 'Corporativo' } 'Diagnóstico' }
            'Hora'                      { Invoke-ComProtecao { Sync-SystemTime -Origem 'Corporativo' } 'Data/hora' }
            'WindowsTemp'               { Invoke-ComProtecao { Clear-WindowsTemp } 'Windows Temp' }
            'Prefetch'                  { Invoke-ComProtecao { Clear-Prefetch } 'Prefetch' }
            'UserTemp'                  { Invoke-ComProtecao { Clear-UserTemp } 'Temporários de perfis' }
            'Navegadores'               { Invoke-ComProtecao { Clear-BrowserCaches } 'Navegadores' }
            'AuditoriaUsuarios'         { Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário' }
            'ExcluirInativos365'        { Write-Log $Script:TarefasLegadasMapeadas['ExcluirInativos365'] 'AVISO'
                                          Invoke-ComProtecao { Invoke-PoliticaInativos365 -Origem 'Corporativo' } 'Perfis inativos 365' }
            'AvaliarInativosAD'         { Invoke-ComProtecao { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' -SomenteLevantamento } $Script:NomeModuloInativosAD }
            'RemoverPerfisInativosAD'   { Write-Log $Script:TarefasLegadasMapeadas['RemoverPerfisInativosAD'] 'AVISO'
                                          Invoke-ComProtecao { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } $Script:NomeModuloInativosAD }
            # 7.5 — decisão única: avaliar (somente leitura, com AD) e remover por regra
            'AvaliarPerfisInativos'     { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Avaliar' -Origem 'Corporativo' -ConsultarAD } $Script:NomesModuloRegra['Todas'] }
            'RemoverPerfisLocal180'     { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Local180' -Acao 'Remover' -Origem 'Corporativo' -ConsultarAD } $Script:NomesModuloRegra['Local180'] }
            'RemoverPerfisAD9Meses'     { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'AD9Meses' -Acao 'Remover' -Origem 'Corporativo' -ConsultarAD } $Script:NomesModuloRegra['AD9Meses'] }
            'RemoverPerfisLocal365'     { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Local365' -Acao 'Remover' -Origem 'Corporativo' -ConsultarAD } $Script:NomesModuloRegra['Local365'] }
            'Servicing'                 { Invoke-ComProtecao { Start-ServicingSistema -Origem 'Corporativo' } 'Servicing' }
            'ChkdskScan'                { Invoke-ComProtecao { $null = Invoke-DiagnosticoVolume } 'Volume (CHKDSK /scan)' }
            'DismRestoreHealth'         { Invoke-ComProtecao { $null = Invoke-ReparoImagemDism } 'Imagem (DISM RestoreHealth)' }
            'Sfc'                       { Invoke-ComProtecao { $null = Invoke-VerificacaoSfc } 'Arquivos do sistema (SFC)' }
            'DismComponentes'           { Invoke-ComProtecao { $null = Invoke-ComponentesDism } 'Componentes (DISM)' }
            'AtualizarCertificadosUEFI' { Invoke-ComProtecao { Invoke-AtualizacaoCertificadosUEFI -Origem 'Corporativo' } 'Certificados UEFI (atualização)' }
            default                     { Write-Log "Tarefa desconhecida ignorada: $t" 'AVISO' }
        }
    }
}

function Set-CodigoSaidaFinal {
    <# O código de saída vive no ESTADO — nunca no pipeline de saída. #>
    param([int]$Codigo)
    $Script:Estado.ExitCodeFinal = $Codigo
}

function Invoke-Main {
    <#
      7.3.0: nada é devolvido pelo pipeline. O código de saída fica em
      $Script:Estado.ExitCodeFinal — antes, texto do relatório (modo silencioso)
      e o inteiro de retorno se misturavam e iam juntos para 'exit'.
      Ordem: configuração -> tarefas corporativas -> elevação -> preparação
      -> menu/despacho -> relatório.
    #>
    $codigo = Initialize-Application
    if ($codigo -ne $Script:ExitCode.Sucesso) {
        $Script:Estado.StatusFinal = 'FALHA'
        Set-CodigoSaidaFinal $codigo
        Write-JsonReport
        return
    }

    # Tarefas corporativas validadas ANTES de qualquer mudança (relógio incluso).
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        $pre = Get-TarefasNormalizadas -Entrada $Tarefas
        if ($pre.Erros.Count -gt 0) {
            foreach ($e in $pre.Erros) { Write-Log $e 'ERRO' }
            Write-Log 'Tarefas inválidas: execução abortada antes de qualquer alteração (inclusive do relógio).' 'ERRO'
            $Script:Estado.TarefasInvalidas = $true
            Set-StatusModulo 'Tarefas' 'FALHOU' -Realizado $false -Motivo 'tarefa inválida'
            $null = Write-FinalReport
            return
        }
        # 7.6 — PRÉ-VOO por tarefa: requisitos das tarefas PEDIDAS antes de qualquer alteração
        # (relógio incluso). Aborta só quando uma tarefa depende do que falta: 2 sem admin, 10 sem AD/Secure Boot.
        $pv = Invoke-PreVoo -Tarefas @($pre.Lista)
        if ($pv.Resultado -ne 'Aprovado') {
            $Script:Estado.PreVooCodigo = [int]$pv.CodigoSaida
            Set-StatusModulo 'Pré-voo' 'FALHOU' -Realizado $false -Motivo $pv.Motivo
            $null = Write-FinalReport
            return
        }
    }

    if (-not $Script:Ambiente.Administrador) {
        Show-RequisitosAdministrador
        if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
            Write-Log 'Modo Corporativo sem elevação: operações que exigem administrador serão BLOQUEADAS e registradas.' 'AVISO'
        } elseif (-not $NaoPausar -and -not $Elevado) {
            if ((Read-Host '   Reiniciar como administrador agora? (S/N)') -match '^[SsYy]') {
                if (Request-Elevacao) {
                    $rc = if ($null -ne $Script:Estado.ExitCodeElevado) { [int]$Script:Estado.ExitCodeElevado } else { $Script:ExitCode.Sucesso }
                    Write-Log ('Encerrando a instância limitada; código da instância elevada: {0}.' -f $rc) 'INFO'
                    Set-CodigoSaidaFinal $rc
                    return
                }
                Write-Log 'Elevação não concluída — seguindo em modo limitado.' 'AVISO'
            }
        }
    }

    Invoke-PreparacaoInicial

    switch ($Script:Estado.ModoEfetivo) {
        'Corporativo' { Start-CorporateRun }
        'Auditoria'   { Invoke-ComProtecao { Start-Audit } 'Auditoria' }
        'Simulacao'   { Invoke-ComProtecao { Start-Simulation } 'Simulação' }
        default       { if ($Interface -eq 'Domestico') { Show-MenuDomestico } else { Show-MenuTecnico } }
    }
    # 7.3.2 — tema Azul: ao sair do menu as cores originais do console voltam e a tela é limpa ANTES do relatório final,
    # que sai nas cores do operador (sem o tema aplicado, nada é tocado; o finally do ponto de entrada repete, sem limpar)
    try { $null = Restore-CoresConsole -Limpar } catch { <# cores não restauradas aqui: o finally do ponto de entrada tenta de novo #> }
    # 7.6 — opção [ADM] do menu relançou a ferramenta ELEVADA: esta instância limitada só encerra, com o
    # código da elevada (mesma regra da elevação oferecida no início)
    if ($Script:Estado.EncerradoPorElevacao) {
        $rc = if ($null -ne $Script:Estado.ExitCodeElevado) { [int]$Script:Estado.ExitCodeElevado } else { $Script:ExitCode.Sucesso }
        Write-Log ('Encerrando a instância limitada; código da instância elevada: {0}.' -f $rc) 'INFO'
        Set-CodigoSaidaFinal $rc
        Exit-BloqueioManutencao
        return
    }
    $null = Write-FinalReport
    Exit-BloqueioManutencao
}

function Start-Audit {
    <#
      Somente leitura: só o log/relatório é criado.
      7.3.1 — o modo simulação forçado durante a auditoria volta ao estado
      anterior num finally: uma exceção no inventário (fora das proteções por
      módulo) deixava a SESSÃO inteira em simulação depois da opção 6.
    #>
    Write-Titulo 'AUDITORIA DO SISTEMA (SOMENTE LEITURA)'
    $anterior = $Script:Estado.Simulacao
    $Script:Estado.Simulacao = $true
    try {

    Invoke-ComProtecao { Start-SystemDiagnostics | Out-Null } 'Diagnóstico'

    Write-Titulo 'INVENTÁRIO DE TEMPORÁRIOS (enumeração segura, profundidade limitada)'
    foreach ($p in (Get-PerfisNoDisco)) {
        foreach ($sub in @('AppData\Local\Temp', 'AppData\Local\Microsoft\Windows\INetCache', 'AppData\Local\CrashDumps')) {
            $c = Join-Path $p.FullName $sub
            if (-not (Test-Path -LiteralPath $c)) { continue }
            $m = Measure-FolderSafely -Caminho $c -NivelMaximo 6
            Write-Log ('{0}\{1}: {2} arquivo(s), {3}{4}' -f $p.Name, $sub, $m.Arquivos, (Format-Bytes $m.Bytes),
                       $(if ($m.Inacessiveis -gt 0) { " ($($m.Inacessiveis) item(ns) inacessível(is))" } else { '' })) 'INFO'
        }
    }
    if ($Script:Ambiente.Administrador) {
        foreach ($c in @((Join-Path $env:SystemRoot 'Temp'), (Join-Path $env:SystemRoot 'Prefetch'))) {
            if (-not (Test-Path -LiteralPath $c)) { continue }
            $m = Measure-FolderSafely -Caminho $c -NivelMaximo 6
            Write-Log ('{0}: {1} arquivo(s), {2}' -f $c, $m.Arquivos, (Format-Bytes $m.Bytes)) 'INFO'
        }
    }

    Write-Titulo 'NAVEGADORES DETECTADOS'
    $navs = Get-NavegadoresInstalados
    if ($navs.Count -eq 0) { Write-Log 'Nenhum navegador suportado detectado.' 'INFO' }
    foreach ($n in $navs) {
        Write-Log ('{0} — perfil de usuário: {1} | em execução: {2}' -f $n.Navegador, $n.UsuarioPasta, (Test-NavegadorEmUso -Processo $n.Processo)) 'INFO'
    }

    # 7.5 — avaliação das TRÊS regras (decisão única), somente leitura e sem AD
    Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário'

    } finally { $Script:Estado.Simulacao = $anterior }   # 7.3.1 — restaurado também quando algo lança
    Set-StatusModulo 'Auditoria' 'CONCLUÍDO'
}

function Start-Simulation {
    <# 7.3.1 — o estado de simulação anterior volta num finally (antes, uma exceção fora das proteções por módulo deixava a sessão em simulação). #>
    $anterior = $Script:Estado.Simulacao
    $Script:Estado.Simulacao = $true
    try {
    # 7.8 (QA-03) — o resumo é o que ESTA simulação contou (contadores simulados), nunca os reais da sessão
    $sim0 = @{}; foreach ($k in @($Script:StatsSimulados.Keys)) { $sim0[$k] = $Script:StatsSimulados[$k] }

    Write-Titulo '[SIMULAÇÃO] NENHUMA ALTERAÇÃO SERÁ REALIZADA'
    Write-Log 'Arquivos, contas, perfis, registro, serviços e configurações permanecem intactos.' 'SIM'

    Invoke-ComProtecao { Sync-SystemTime } 'Data/hora'
    Invoke-ComProtecao { Start-SystemDiagnostics | Out-Null } 'Diagnóstico'
    Invoke-ComProtecao { Start-ServicingSistema -Origem 'Simulacao' } 'Servicing'
    Invoke-ComProtecao { Start-Cleanup } 'Limpeza'
    Invoke-ComProtecao { Invoke-AtualizacaoCertificadosUEFI -Origem 'Simulacao' } 'Certificados UEFI (atualização)'
    # 7.5 — políticas de perfis em WhatIf pela decisão única: todas as regras,
    # AD consultado (somente leitura); nada é copiado, removido ou gravado.
    if ($Interface -eq 'Domestico') {
        Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário'
    } else {
        Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Remover' -Origem 'Simulacao' -ConsultarAD } $Script:NomesModuloRegra['Todas']
    }

    Write-Titulo 'RESULTADO DA SIMULAÇÃO'
    $d = { param($k) $Script:StatsSimulados[$k] - $(if ($sim0.ContainsKey($k)) { $sim0[$k] } else { 0 }) }
    Write-Log ('Arquivos que seriam removidos: {0}' -f (& $d 'ArquivosRemovidos')) 'SIM'
    Write-Log ('Arquivos que seriam ignorados: {0}' -f (& $d 'ArquivosIgnorados')) 'SIM'
    Write-Log ('Espaço que seria liberado (soma dos arquivos): {0}' -f (Format-Bytes (& $d 'EspacoLiberado'))) 'SIM'
    Write-Log ('Perfis candidatos: {0} | selecionados na simulação: {1}' -f $Script:Stats.UsuariosElegiveis, $Script:StatsSimulados.UsuariosSelecionados) 'SIM'
    Write-Log 'Nenhuma alteração foi realizada; os valores acima NÃO entram nos totais realizados.' 'SIM'

    } finally { $Script:Estado.Simulacao = $anterior }   # 7.3.1 — restaurado também quando algo lança
}

<#
Status final da execução: CANCELADO, FALHA, SUCESSO PARCIAL ou SUCESSO. Tarefa pedida explicitamente que falhou ou ficou
parcial decide antes dos totais; erros com algo já removido contam como parcial.
#>
function Get-StatusFinal {
    if ($Script:Estado.Cancelado) { return 'CANCELADO' }
    if ($Script:Estado.JsonObrigatorioFalhou) { return 'SUCESSO PARCIAL' }

    # 7.2.2 — o resultado de uma tarefa EXPLICITAMENTE solicitada não pode ser
    # engolido pelo total. Ex.: -Tarefas Hora com /resync falhando => PARCIAL.
    $solicitadosFalhos = @($Script:ModulosDetalhe.Values | Where-Object { $_.Solicitado -and $_.Status -eq 'FALHOU' })
    if ($solicitadosFalhos.Count -gt 0) { return 'FALHA' }
    $solicitadosParciais = @($Script:ModulosDetalhe.Values | Where-Object {
        $_.Solicitado -and ($_.Status -in @('PARCIAL', 'IGNORADO', 'BLOQUEADO', 'NÃO EXECUTADO', 'PENDENTE REINICIALIZAÇÃO')) })
    if ($solicitadosParciais.Count -gt 0) { return 'SUCESSO PARCIAL' }
    if ($Script:Stats.Erros -gt 0 -and ($Script:Stats.ArquivosRemovidos -gt 0 -or $Script:Stats.UsuariosExcluidos -gt 0)) { return 'SUCESSO PARCIAL' }
    if ($Script:Stats.Erros -gt 0) { return 'FALHA' }
    if ($Script:Stats.ArquivosIgnorados -gt 0 -or $Script:Stats.UsuariosComFalha -gt 0 -or $Script:Stats.UsuariosAbortados -gt 0) { return 'SUCESSO PARCIAL' }
    return 'SUCESSO'
}

<#
Código de saída do processo a partir do status final e do estado da execução (tarefas inválidas, pré-voo abortado, JSON
obrigatório não gravado, cancelamento, falta de elevação, falha ao excluir usuário). Os valores estão em $Script:ExitCode.
#>
function Get-ExitCodeFinal {
    param([string]$Status)
    if ($Script:Estado.TarefasInvalidas) { return $Script:ExitCode.ConfiguracaoInvalida }
    if ($Script:Estado.PreVooCodigo) { return [int]$Script:Estado.PreVooCodigo }   # 7.6 — pré-voo abortou (2 ou 10)
    if ($Script:Estado.JsonObrigatorioFalhou) { return $Script:ExitCode.ErroParcial }
    if ($Script:Estado.Cancelado) { return $Script:ExitCode.OperacaoCancelada }
    if (-not $Script:Ambiente.Administrador -and $Script:Stats.OperacoesIgnoradas -gt 0 -and $Script:Stats.ArquivosRemovidos -eq 0) { return $Script:ExitCode.PrivilegioInsuf }
    if ($Script:Stats.UsuariosComFalha -gt 0) { return $Script:ExitCode.FalhaExclusaoUsuario }
    if ($Status -eq 'FALHA') { return $Script:ExitCode.FalhaLimpeza }
    if ($Status -eq 'SUCESSO PARCIAL') { return $Script:ExitCode.ErroParcial }
    return $Script:ExitCode.Sucesso
}

function Get-HashArquivo {
    <# SHA256 de um arquivo, para rastreabilidade em auditoria. #>
    param([string]$Caminho)
    if (-not $Caminho -or -not (Test-Path -LiteralPath $Caminho)) { return $null }
    try { return (Get-FileHash -LiteralPath $Caminho -Algorithm SHA256 -ErrorAction Stop).Hash } catch { return $null }
}

function Get-ConferenciaPublicacao {
    <#
      EFEITO (leitura; 7.12, R6): conferência do arquivo PUBLICADO contra o que
      foi gravado — o SHA-256 do .tmp (calculado ANTES de mover) × o do arquivo
      final. Iguais => Conferido; diferentes => Divergente (o publicado não é o
      gravado: o chamador trata como falha); qualquer um indisponível
      (Get-HashArquivo devolve nulo) => publicado SEM integridade verificada:
      Sha256 nulo e o motivo — nunca "conferido". Nada é alterado.
      Devolve {Conferido, Divergente, Sha256, Motivo}.
    #>
    param([string]$HashEsperado, [string]$Caminho)
    $final = Get-HashArquivo -Caminho $Caminho
    if ($HashEsperado -and $final) {
        if ($HashEsperado -ne $final) { return [pscustomobject]@{ Conferido = $false; Divergente = $true; Sha256 = $final; Motivo = ('o arquivo publicado difere do gravado (SHA-256 {0} -> {1})' -f $HashEsperado, $final) } }
        return [pscustomobject]@{ Conferido = $true; Divergente = $false; Sha256 = $final; Motivo = '' }
    }
    return [pscustomobject]@{ Conferido = $false; Divergente = $false; Sha256 = $null; Motivo = 'integridade NÃO verificada: SHA-256 indisponível' }
}

function Write-JsonReport {
    <#
      Relatório estruturado para RMM/Intune/SCCM.
      7.8 — montado a partir do SNAPSHOT da execução (o mesmo do console e do
      HTML; Close-SnapshotExecucao) — nada é consultado de novo. Os campos de
      sempre continuam (mesmos nomes e significado; Duration agora em
      [d.]hh:mm:ss e pelo relógio monotônico); o esquema 2 acrescenta Resultado,
      Tempo, MetricasSimuladas, MetricasSessao, Operacoes, HistoricoPoliticas,
      Backups, Privacidade e Artefatos. É um relatório de AUDITORIA LOCAL: contém
      identidades (contas, SIDs, caminhos) — ver o campo Privacidade.
      7.9 (R3) — TODOS os campos vêm do snapshot (ConvertTo-ObjetoRelatorioJson):
      o JSON nunca mistura números do snapshot com o estado vivo; gerar duas
      vezes do mesmo snapshot dá o mesmo conteúdo.
      7.12 (R6) — o publicado é conferido pelo SHA-256 contra o .tmp gravado
      (Get-ConferenciaPublicacao): diferente => falha da publicação (a mesma
      regra de sempre para o JSON obrigatório); hash indisponível => publicado
      com o hash NULO explícito e "integridade NÃO verificada".
    #>
    # 8.0.0 (E11) — com dados de atendimento (opção 19) o JSON sai mesmo sem pedido: é o registro do chamado
    if (-not ($Script:Config.GerarRelatorioJson -or $RelatorioJson -or $Script:Estado.ModoEfetivo -eq 'Corporativo' -or (Test-AtendimentoRegistrado))) { return }
    if (-not $Script:Estado.LogFile) { return }

    $pasta = Split-Path $Script:Estado.LogFile -Parent
    $arquivo = Join-Path $pasta ('Manutencao_Windows_{0}.json' -f $Script:Estado.RunId)

    # 7.9 (R3) — o JSON inteiro (campos legados e novos) vem SÓ do snapshot: o fechado (cópia conferida pelo SHA-256)
    # ou, fora do relatório final, um provisório destacado do estado. Nada é lido do estado vivo ao serializar.
    $etapa = 'snapshot'
    try {
        $snap = if ($Script:Estado.Fechamento) { Get-SnapshotFechado } else { Copy-ObjetoProfundo -Valor (New-SnapshotExecucao) }
        $rel = ConvertTo-ObjetoRelatorioJson -Snapshot $snap
    } catch {
        $nivel = 'AVISO'
        if ($Script:Config.ExigirRelatorioJsonNoCorporativo -and $Script:Estado.ModoEfetivo -eq 'Corporativo') { $Script:Estado.JsonObrigatorioFalhou = $true; $nivel = 'ERRO' }
        Write-Log ("Falha na etapa '{0}' do relatório JSON: {1}" -f $etapa, (Get-ErroDescricao $_)) $nivel
        Register-Publicacao -Artefato 'JSON' -Caminho $arquivo -Estado 'Falhou' -Motivo ("{0}: {1}" -f $etapa, (Get-ErroDescricao $_))
        return
    }

    # 7.2.2 — publicação TRANSACIONAL: serializa -> grava .tmp -> revalida o JSON
    # lendo de volta -> move atomicamente. Antes eram duas gravações diretas no
    # arquivo final, e uma falha na segunda deixava um JSON truncado no lugar de
    # um relatório válido.
    $tmpArq = "$arquivo.tmp"
    $etapa = 'serialização'
    try {
        $texto = $rel | ConvertTo-Json -Depth 10 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($texto)) { throw 'serialização vazia' }

        $etapa = 'gravação do arquivo temporário'
        Set-Content -LiteralPath $tmpArq -Value $texto -Encoding UTF8 -ErrorAction Stop

        $etapa = 'validação do JSON gravado'
        $conf = Get-Content -LiteralPath $tmpArq -Raw -Encoding UTF8 -ErrorAction Stop
        $obj = $conf | ConvertFrom-Json -ErrorAction Stop
        if (-not $obj.RunId -or $obj.RunId -ne $Script:Estado.RunId) { throw 'conteúdo relido não confere com a execução atual' }
        $hashTmp = Get-HashArquivo -Caminho $tmpArq   # 7.12 (R6) — o que foi gravado, antes de mover

        $etapa = 'publicação atômica'
        # 7.3.0 — Move-Item para um DESTINO que já é diretório move o .tmp para
        # DENTRO dele e "funciona". Destino existente precisa ser arquivo comum.
        if (Test-Path -LiteralPath $arquivo) {
            $existente = Get-Item -LiteralPath $arquivo -Force -ErrorAction Stop
            if ($existente.PSIsContainer -or (Test-EhReparsePoint $existente)) {
                throw "o destino '$arquivo' existe e é diretório ou link — publicação recusada"
            }
        }
        Move-Item -LiteralPath $tmpArq -Destination $arquivo -Force -ErrorAction Stop
        $final = Get-Item -LiteralPath $arquivo -Force -ErrorAction Stop
        if ($final.PSIsContainer -or (Test-EhReparsePoint $final)) { throw 'o relatório publicado não é um arquivo comum' }
        $null = (Get-Content -LiteralPath $arquivo -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop)

        $conf = Get-ConferenciaPublicacao -HashEsperado $hashTmp -Caminho $arquivo
        if ($conf.Divergente) { throw $conf.Motivo }

        $Script:Estado.JsonFile = $arquivo
        Register-Publicacao -Artefato 'JSON' -Caminho $arquivo -Estado 'Publicado' -Sha256 $conf.Sha256 -Motivo $conf.Motivo
        if ($conf.Conferido) { Write-Log "Relatório JSON publicado: $arquivo" 'OK' } else { Write-Log ("Relatório JSON publicado: {0} — {1}" -f $arquivo, $conf.Motivo) 'AVISO' }
    } catch {
        $nivel = 'AVISO'
        if ($Script:Config.ExigirRelatorioJsonNoCorporativo -and $Script:Estado.ModoEfetivo -eq 'Corporativo') {
            $Script:Estado.JsonObrigatorioFalhou = $true
            $nivel = 'ERRO'
        }
        Write-Log ("Falha na etapa '{0}' do relatório JSON: {1}" -f $etapa, (Get-ErroDescricao $_)) $nivel
        Register-Publicacao -Artefato 'JSON' -Caminho $arquivo -Estado 'Falhou' -Motivo ("{0}: {1}" -f $etapa, (Get-ErroDescricao $_))
        try { if (Test-Path -LiteralPath $tmpArq) { Remove-Item -LiteralPath $tmpArq -Force -ErrorAction Stop } } catch { <# temporário do JSON não removido: a falha já foi registrada acima #> }
    }
}

function Write-FinalReport {
    <#
      7.8 — fechamento ÚNICO: término civil + duração MONOTÔNICA, status e código
      preliminares, Close-SnapshotExecucao; daí o JSON (transacional; falha do
      obrigatório ainda muda status/código), o HTML opcional (falha só declarada)
      e o resumo do console — todos da MESMA base. Publicações acontecem depois
      do fechamento e aparecem com o estado CONFIRMADO.
    #>
    $Script:Estado.Termino = Get-Date
    $dur = Get-DuracaoExecucao

    # 7.2.1 — ORDEM: artefatos obrigatórios primeiro, status depois, exit code
    # por último. 7.2.2 — uma ÚNICA publicação do JSON; uma falha do relatório
    # obrigatório ainda influencia status e código de saída.
    $Script:Estado.StatusFinal   = Get-StatusFinal
    $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal -Status $Script:Estado.StatusFinal
    $snap = Close-SnapshotExecucao -Duracao $dur -TerminoCivil $Script:Estado.Termino
    Write-JsonReport
    $Script:Estado.StatusFinal   = Get-StatusFinal
    $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal -Status $Script:Estado.StatusFinal

    # o resultado VIGENTE: o do snapshot, salvo se a publicação obrigatória do JSON falhou (o JSON então não existe)
    $vis = $snap
    if ($Script:Estado.StatusFinal -ne $snap.Resultado.Status -or $Script:Estado.ExitCodeFinal -ne $snap.Resultado.CodigoSaida) {
        $res = [pscustomobject][ordered]@{ Status = $Script:Estado.StatusFinal; CodigoSaida = $Script:Estado.ExitCodeFinal
            Motivos = @(Get-MotivosResultado -Estado $Script:Estado -Stats $Script:Stats -ModulosDetalhe $Script:ModulosDetalhe); ReinicioPendente = $snap.Resultado.ReinicioPendente
            ReinicioPendenteModulos = @($snap.Resultado.ReinicioPendenteModulos); Cancelado = $snap.Resultado.Cancelado }
        $vis = $snap.PSObject.Copy(); $vis.Resultado = $res
    }
    # 7.10 — envelope (JSON) até aqui; 8.0.0 (E11) — com dados de atendimento o HTML também sai (é o que o técnico entrega)
    if ($Script:Config.GerarRelatorioHtml -or $RelatorioHtml -or (Test-AtendimentoRegistrado)) { Write-HtmlReport -Snapshot $vis -Publicacoes @($Script:Estado.Publicacoes) }

    $linhas = @(Get-LinhasRelatorioFinal -Snapshot $vis -Publicacoes @($Script:Estado.Publicacoes))
    $l = @($linhas | ForEach-Object { $_.Texto })

    # 7.3.0 — apresentação NUNCA vai para o success stream: antes o texto
    # silencioso se misturava ao inteiro de retorno e ambos chegavam a 'exit'.
    if ($Silencioso) { $l | ForEach-Object { Write-Host $_ } }
    else {
        Write-Host ''
        foreach ($x in $linhas) {
            $cor = switch ($x.Nivel) { 'Erro' { 'Red' } 'Atencao' { 'Yellow' } 'Ok' { 'Green' } default { $null } }
            if ($cor) { Write-Host "  $($x.Texto)" -ForegroundColor $cor } else { Write-Host "  $($x.Texto)" }   # rc3: texto comum na cor do tema
        }
    }
    if ($Script:Estado.LogFile) {
        try { Add-Content -LiteralPath $Script:Estado.LogFile -Value (($l | ForEach-Object { " $_" }) -join "`r`n") -Encoding UTF8 -ErrorAction Stop } catch { <# log não gravável: o resumo já saiu no console #> }
    }

    return $Script:Estado.ExitCodeFinal
}
