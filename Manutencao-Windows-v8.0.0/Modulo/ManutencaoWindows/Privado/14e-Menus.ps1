# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14e-Menus
# 7.9.1 — parte de 14-Interfaces da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 14e — MENUS INTERATIVOS (doméstico, técnico, políticas, navegadores) e explicações das opções
# =============================================================================

# Explicação completa exibida ANTES das operações avançadas (o menu mostra só
# o rótulo curto). Confirmações e bloqueios continuam nos executores.
$Script:ExplicacoesMenu = @{
    '2'  = @('Manutenção completa: servicing (CHKDSK /scan, DISM, SFC, componentes) + limpeza + levantamento de perfis inativos.',
             'NÃO exclui contas nem perfis. Pode levar muito tempo; a ferramenta nunca reinicia o computador.')
    '11' = @('Servicing: CHKDSK /scan -> DISM RestoreHealth -> SFC -> análise e limpeza de componentes (etapas sequenciais).',
             'Pode levar muito tempo. A ferramenta nunca reinicia o computador nem interrompe DISM/SFC por tempo.')
    '12' = @('Atualização dos certificados Secure Boot pelo procedimento oficial da Microsoft (AvailableUpdates=0x5944 + tarefa Secure-Boot-Update).',
             'Política, Secure Boot, BitLocker e estado atual são revalidados antes da escrita; estado desconhecido é recusado.',
             'Pode exigir REINÍCIO para concluir; a ferramenta não reinicia, não suspende o BitLocker e não altera o firmware.',
             'Solicitação registrada NÃO é atualização concluída: confirme depois com a opção 7.')
    # 7.9 — a opção 13 abre a SELEÇÃO SEM BACKUP (mesmo fluxo do item 3 da opção 5)
    '13' = @('Seleção de perfis SEM BACKUP: uso local há 364 dias ou mais, OU há 270 dias ou mais com a conta comprovadamente FORA do AD (ausência completa e recente no domínio do SID, ou conta local da máquina). Mesmo fluxo do item 3 da opção 5.',
             'A lista mostra os perfis do computador (administradores, contas de serviço e perfis de sistema são omitidos e contados); os elegíveis vêm pré-selecionados e podem ser desmarcados; os demais aparecem [bloq] com o motivo. ESC cancela a consulta ao AD.',
             'SEM BACKUP. Remove só o PERFIL local (pasta e ProfileList): a conta — local ou do AD — é PRESERVADA (nenhuma conta é removida) e nenhum processo é encerrado. Sem travas de configuração (7.3.4): perfis de domínio e de contas locais podem ser removidos; Entra ID fica sempre preservado; modo Auditoria ou configuração inválida só avaliam.',
             'A pré-seleção nunca executa sozinha: plano final, "EXCLUIR <quantidade>" e revalidação de cada alvo (uso local, relógio, privilégio, sessão, processos, caminho e presença no AD) imediatamente antes. AD >9 meses e Local >365 dias continuam só por CLI/RMM (-Tarefas).')
}

function Show-ExplicacaoOpcao {
    <# rc2 — explicação completa antes de uma operação avançada (o menu só mostra o rótulo curto). #>
    param([string]$Numero)
    if ($Silencioso) { return }
    $t = $Script:ExplicacoesMenu[$Numero]
    if (-not $t) { return }
    $l = New-Object System.Collections.ArrayList
    Add-LinhasExplicacao -Destino $l -Linhas $t -Largura (Get-DimensoesConsole).Largura
    Write-LinhasTela -Linhas $l
}

function Read-OpcaoOperador {
    <#
      7.11 — UMA leitura do operador: o texto sem espaços nas pontas. FIM DA
      ENTRADA (EOF: o Read-Host devolve $null nos dois motores — entrada
      redirecionada que terminou, console fechado) => $null, que quem chama trata
      como CANCELAR: nunca repete a pergunta em laço nem altera nada. Antes,
      "$(Read-Host)".Trim() transformava o EOF em "" e os menus redesenhavam sem
      fim; (Read-Host).Trim() lançava. -Prompt vazio: lê sem texto (o prompt já
      foi escrito, com cor).
    #>
    param([string]$Prompt = '')
    $v = if ($Prompt) { Read-Host $Prompt } else { Read-Host }
    if ($null -eq $v) { return $null }
    return "$v".Trim()
}

function Read-OpcaoSubmenu {
    <#
      EFEITO (console e leitura do operador; 8.0.0): o passo comum dos submenus das opções 5, 15, 16 e 19 — mostra as
      linhas já montadas (Write-LinhasTela), pergunta "Escolha (0 volta)" e lê UMA opção (Read-OpcaoOperador). Devolve
      o texto digitado, sem espaços nas pontas, ou $null no fim da entrada (EOF), que o submenu trata como voltar.
    #>
    param($Linhas)
    Write-LinhasTela -Linhas $Linhas
    Write-Host ' Escolha (0 volta): ' -ForegroundColor Cyan -NoNewline
    return (Read-OpcaoOperador)
}

function Invoke-OpcaoAnalista {
    <#
      TELA (8.0.0): despacho, no menu Técnico, das opções do atendimento do analista — 17 (Análise de problemas) e 18
      (Programas e inicialização) só leem (a 18 grava só os CSV na pasta de logs), cada uma no seu Invoke-ComProtecao,
      com o cabeçalho antes e o ENTER no fim; 19 = submenu do atendimento; "?" mostra o guia de todas as opções e "?N"
      (ou "? N") só o da opção N (o que faz, o que não faz, risco e tempo). Outro texto: nada.
    #>
    param([string]$Opcao)
    switch -Regex ($Opcao) {
        '^17$' { Show-Cabecalho; Invoke-ComProtecao { $null = Update-IdentidadeSessao; $null = Start-AnaliseProblemas } 'Análise de problemas'; Show-AnaliseProblemas; Wait-Enter }
        '^18$' { Show-Cabecalho; Invoke-ComProtecao { $null = Update-IdentidadeSessao; $null = Start-ProgramasInicializacao } 'Programas e inicialização'; Show-ProgramasInicializacao; Wait-Enter }
        '^19$' { Invoke-ComProtecao { Show-MenuAtendimento } 'Atendimento' }
        '^\?\s*\d{0,2}$' { Show-GuiaOpcoes -Numero ("$Opcao" -replace '[^\d]', ''); Wait-Enter }
    }
}

function Show-MenuDomestico {
    <#
      Interface simples, SEM qualquer exclusão de contas/perfis. A política de
      exclusão de inativos >365 dias existe apenas na interface Técnica.
      rc2: mesmas opções e despachos; opção inválida mostra uma mensagem curta.
      7.3.1 — estilo do painel de referência do usuário: seções "--- TÍTULO ---"
      e opções "[ n] Rótulo"; números e despachos inalterados.
    #>
    $msg = $null
    while ($true) {
        Show-Cabecalho
        Write-Host (' {0}' -f (Format-TituloSecaoTela 'Limpeza')) -ForegroundColor Cyan
        Write-Host '  [ 1] Limpeza rápida'
        Write-Host '  [ 2] Limpeza completa'
        Write-Host ''
        Write-Host (' {0}' -f (Format-TituloSecaoTela 'Verificações')) -ForegroundColor Cyan
        Write-Host '  [ 3] Verificar usuários antigos (somente listagem)'
        Write-Host '  [ 4] Diagnóstico (TPM / Secure Boot / certificados)'
        Write-Host '  [ 5] Simulação (nada é alterado)'
        Write-Host ''
        Write-Host '  [ 6] Sair  (a tecla 0 também sai)'
        Write-Host ''
        Write-Host '  Aqui usuários antigos são apenas LISTADOS; excluir só na interface Técnica.'
        if ($msg) { Write-Host ('  {0}' -f $msg) -ForegroundColor Yellow }
        $msg = $null
        $op = Read-OpcaoOperador '   Escolha uma opção'
        if ($null -eq $op) { Write-Log 'Menu: fim da entrada do operador (EOF) — menu fechado sem executar opção.' 'AVISO'; return }   # 7.11
        switch ($op) {
            '1' { Register-Solicitacao -Tarefas @('WindowsTemp', 'UserTemp', 'Navegadores') -Origem 'Menu'; Invoke-ComProtecao { Start-Cleanup -Rapida } 'Limpeza'; Wait-Enter }
            '2' { Register-Solicitacao -Tarefas @('WindowsTemp', 'Prefetch', 'UserTemp', 'Navegadores') -Origem 'Menu'; Invoke-ComProtecao { Start-Cleanup } 'Limpeza'; Wait-Enter }
            '3' { Register-Solicitacao -Tarefas @('AuditoriaUsuarios') -Origem 'Menu'; Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário'; Wait-Enter }
            '4' { Register-Solicitacao -Tarefas @('Diagnostico') -Origem 'Menu'; Invoke-ComProtecao { $null = Start-SystemDiagnostics -Forcar } 'Diagnóstico'; Wait-Enter }
            '5' { Invoke-ComProtecao { Start-Simulation } 'Simulação'; Wait-Enter }
            '6' { return }
            '0' { return }
            ''  { }
            default { $msg = ("Opção inválida: '{0}'. Digite um número de 0 a 6." -f (Format-OpcaoDigitada $op)) }
        }
    }
}

function Show-MenuTecnico {
    <#
      rc2 — tela principal com painel de segurança persistente (SEÇÃO 14):
        - redesenhar o menu NUNCA consulta o Windows; o painel vem do estado
          coletado pela opção 7 ou pela preparação inicial;
        - numeração 0–14 e despachos iguais aos da rc1 (7.3.6: +15 Rede, +16 Impressão; 8.0.0: +17 Análise de
          problemas, +18 Programas e inicialização, +19 Atendimento e "?" / "?N" para o guia das opções); a opção 7 continua
          sendo só uma NOVA CONSULTA (nunca atualiza certificados) e agora
          mostra também os detalhes;
        - operações avançadas (2, 11, 12, 13) mostram a explicação completa
          (7.9: a 13 abre a seleção de perfis SEM BACKUP, o mesmo fluxo do item 3 da opção 5)
          antes do executor, que mantém as confirmações e bloqueios próprios;
        - opção inválida: mensagem curta na próxima tela.
    #>
    $msg = $null
    while ($true) {
        Show-TelaPrincipal -Mensagem $msg
        $msg = $null
        # rc7 — proposta visual: prompt em ciano, alinhado à margem das demais linhas
        Write-Host ' Escolha uma opção (? = guia): ' -ForegroundColor Cyan -NoNewline   # 8.0.0 — "?" abre o guia das opções
        $op = Read-OpcaoOperador
        if ($null -eq $op) { Write-Log 'Menu: fim da entrada do operador (EOF) — menu fechado sem executar opção.' 'AVISO'; return }   # 7.11
        # rc6 — navegação entre páginas (só quando a tela não coube na janela)
        if ($op -match '^[Pp]$' -and @($Script:UltimaTela.Paginas).Count -gt 1) { $Script:PaginaTela++; continue }
        if ($op -match '^[Aa]$' -and @($Script:UltimaTela.Paginas).Count -gt 1) { $Script:PaginaTela = [Math]::Max(0, $Script:PaginaTela - 1 + @($Script:UltimaTela.Paginas).Count) % @($Script:UltimaTela.Paginas).Count; continue }   # 7.5 — página anterior
        $Script:PaginaTela = 0
        # 7.6 — opção [ADM] (modelo do menu) sem elevação: oferece o UAC. Recusou ou falhou => a opção é
        # CANCELADA (nada roda parcialmente). Elevou => a instância elevada já rodou; esta encerra.
        if (-not $Script:Ambiente.Administrador) {
            $modeloMenu = Get-ModeloMenuAtual
            if (Test-OpcaoExigeAdmin -Opcao $op -Modelo $modeloMenu) {
                $itemMenu = @(@($modeloMenu.Grupos) | ForEach-Object { @($_.Itens) } | Where-Object { "$($_.Numero)" -eq $op }) | Select-Object -First 1
                # 7.3.1 — opção bloqueada pela CONFIGURAÇÃO (ex.: 12 com PermitirAtualizacaoCertificadosUEFI=false): elevar
                # não a libera — antes o UAC era oferecido e a janela elevada só repetia o bloqueio. Nada é executado.
                if ($itemMenu -and $itemMenu.PSObject.Properties['BloqueioConfig'] -and $itemMenu.BloqueioConfig) {
                    $msg = ('Opção {0} bloqueada na configuração: {1}=false no Config\config.json (a opção 10 só mostra o valor). Elevar não muda isso.' -f $op, $itemMenu.BloqueioConfig)
                    Write-Log ('Opção {0} não executada: bloqueada por {1}=false (sem oferta de UAC).' -f $op, $itemMenu.BloqueioConfig) 'INFO'
                    continue
                }
                $el = Confirm-ElevacaoOpcao -Opcao $op -Texto "$($itemMenu.Texto)"
                if ($el -eq 'Elevou') { return }
                $msg = ('Opção {0} cancelada: exige administrador ({1}).' -f $op, $(if ($el -eq 'Recusou') { 'elevação recusada' } else { 'a elevação não foi concluída' }))
                continue
            }
        }
        switch ($op) {
            '1'  { Register-Solicitacao -Tarefas @('WindowsTemp', 'UserTemp', 'Navegadores') -Origem 'Menu'; Invoke-ComProtecao { Start-Cleanup -Rapida } 'Limpeza'; Wait-Enter }
            '2'  { Show-ExplicacaoOpcao '2'; Invoke-ComProtecao { Start-FullMaintenance -Origem 'Menu' } 'Manutenção completa'; Wait-Enter }
            '3'  { Register-Solicitacao -Tarefas @('WindowsTemp', 'Prefetch', 'UserTemp') -Origem 'Menu'; Invoke-ComProtecao { Clear-WindowsTemp; Clear-Prefetch; Clear-UserTemp } 'Limpeza de temporários'; Wait-Enter }
            '4'  { Register-Solicitacao -Tarefas @('Navegadores') -Origem 'Menu'; Invoke-ComProtecao { Show-NavegadoresDetectados; Clear-BrowserCaches } 'Navegadores'; Wait-Enter }
            '5'  { Invoke-ComProtecao { Show-MenuPoliticas } $Script:NomesModuloRegra['Todas'] }   # 7.5 — submenu das políticas (avaliar/remover por regra)
            '6'  { Invoke-ComProtecao { Start-Audit } 'Auditoria'; Wait-Enter }
            '7'  { Register-Solicitacao -Tarefas @('Diagnostico') -Origem 'Menu'; Invoke-ComProtecao { $null = Update-IdentidadeSessao; $null = Update-EnderecosAmbiente; $null = Start-SystemDiagnostics -Forcar -Origem 'Menu' -SemResumo } 'Diagnóstico'; Invoke-ComProtecao { $null = Start-DiagnosticoEquipamento } 'Diagnóstico do equipamento'; Show-DetalhesDiagnostico; Wait-Enter }   # rc8 — IP renovado; 7.3.7 — equipamento (só leitura)
            '8'  { Register-Solicitacao -Tarefas @('Hora') -Origem 'Menu'; Invoke-ComProtecao { Sync-SystemTime -Origem 'Menu' -ForcarNovaTentativa } 'Data/hora'; Wait-Enter }
            '9'  { Invoke-ComProtecao { Start-Simulation } 'Simulação'; Wait-Enter }
            '10' { Invoke-ComProtecao { Show-Configuracoes } 'Configurações' }   # rc5 — exceção não encerra mais a ferramenta
            '11' { Show-ExplicacaoOpcao '11'; Invoke-ComProtecao { Start-ServicingSistema -Origem 'Menu' } 'Servicing'; Wait-Enter }
            '12' { Show-ExplicacaoOpcao '12'; Register-Solicitacao -Tarefas @('AtualizarCertificadosUEFI') -Origem 'Menu'; Invoke-ComProtecao { Invoke-AtualizacaoCertificadosUEFI -Origem 'Menu' } 'Certificados UEFI (atualização)'; Wait-Enter }
            '13' { Show-ExplicacaoOpcao '13'; Invoke-ComProtecao { Invoke-SelecaoSemBackup -Origem 'Menu' } $Script:NomeModuloSelecaoSemBackup; Wait-Enter }   # 7.9 — seleção sem backup (= item 3 da opção 5)
            '14' { Invoke-ComProtecao { Request-ReparoOfflineVolume } 'Volume (reparo offline agendado)'; Wait-Enter }
            '15' { Invoke-ComProtecao { Show-MenuRede } $Script:NomesModuloRede['Inventario'] }   # 7.3.6 — submenu da rede (cada item tem a sua proteção)
            '16' { Invoke-ComProtecao { Show-MenuImpressao } 'Impressão (diagnóstico)' }   # 7.3.6 — submenu da impressão (cada item tem a sua proteção)
            # 8.0.0 — atendimento do analista (17, 18 e 19) e o guia das opções ("?" ou "?N"): despacho em Invoke-OpcaoAnalista
            { "$_" -match '^(1[789]|\?\s*\d{0,2})$' } { Invoke-OpcaoAnalista -Opcao $op }
            '0'  { return }
            ''   { }
            default { $msg = ("Opção inválida: '{0}'. Digite um número de 0 a 19 (ou ? para o guia das opções)." -f (Format-OpcaoDigitada $op)) }
        }
    }
}

function Show-MenuPoliticas {
    <# 7.5 — submenu da opção 5 (despacho documentado em Add-LinhasMenuPoliticas; 7.9: item 3 = opção 13 = seleção sem backup). #>
    $msg = $null
    while ($true) {
        if (-not $Silencioso) { try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> } }
        $l = New-Object System.Collections.ArrayList
        Add-LinhasMenuPoliticas -Destino $l -Modelo (Get-ModeloPoliticasAtual) -Largura (Get-DimensoesConsole).Largura -Mensagem $msg
        $op = Read-OpcaoSubmenu -Linhas $l   # 8.0.0 — mostra, pergunta e lê como os outros submenus
        $msg = $null
        if ($null -eq $op) { return }   # 7.11 — fim da entrada: volta, como ENTER
        switch ($op) {
            '1' { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Avaliar' -Origem 'Menu' -ConsultarAD } $Script:NomesModuloRegra['Todas']; Wait-Enter }
            '2' { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Local180' -Acao 'Remover' -Origem 'Menu' -ConsultarAD } $Script:NomesModuloRegra['Local180']; Wait-Enter }
            '3' { Invoke-ComProtecao { Invoke-SelecaoSemBackup -Origem 'Menu' } $Script:NomeModuloSelecaoSemBackup; Wait-Enter }   # 7.9 — o mesmo fluxo da opção 13
            # 7.9 — 4 (Local >365) e 5 (todas) podiam remover SEM backup um perfil que o seletor bloqueia: saíram
            { $_ -in @('4', '5') } { $msg = ('O item {0} da 7.8 saiu do menu: pelo menu, a exclusão é a Local >180 dias (item 2) ou a seleção (item 3 ou opção 13), todas SEM BACKUP. AD >9 meses e Local >365 dias continuam só por CLI/RMM (-Tarefas).' -f $op) }
            '0' { return }
            ''  { return }
            default { $msg = ("Opção inválida: '{0}'. Digite 0 a 3." -f (Format-OpcaoDigitada $op)) }
        }
    }
}

function Show-MenuRede {
    <#
      EFEITO (console: laço do submenu; 7.3.6): submenu da opção 15 (despacho documentado em
      Add-LinhasMenuRede; padrão de Show-MenuPoliticas; as funções que ele chama estão na 25b).
      Cada item registra a solicitação do seu módulo e roda protegido (Invoke-ComProtecao). "0",
      ENTER vazio e o fim da entrada (EOF) voltam; outra opção mostra "Opção inválida" na próxima
      tela. Abrir o submenu não exige administrador.
    #>
    $msg = $null
    while ($true) {
        if (-not $Silencioso) { try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> } }
        $l = New-Object System.Collections.ArrayList
        Add-LinhasMenuRede -Destino $l -Administrador ([bool]$Script:Ambiente.Administrador) -Modo "$($Script:Estado.ModoEfetivo)" -Simulacao ([bool]$Script:Estado.Simulacao) `
                           -TestarExternos ($Script:Config.TestarConectividadeExterna -ne $false) -Largura (Get-DimensoesConsole).Largura -Mensagem $msg
        $op = Read-OpcaoSubmenu -Linhas $l   # 8.0.0 — mostra, pergunta e lê como os outros submenus
        $msg = $null
        if ($null -eq $op) { return }   # fim da entrada: volta, como ENTER
        switch ($op) {
            '1' { $m = $Script:NomesModuloRede['Inventario']; Register-Solicitacao -Modulos @($m) -Origem 'Menu'; Invoke-ComProtecao { $null = Show-ConfiguracaoRede } $m; Wait-Enter }
            '2' { $m = $Script:NomesModuloRede['Conectividade']; Register-Solicitacao -Modulos @($m) -Origem 'Menu'; Invoke-ComProtecao { $null = Invoke-TesteConectividade } $m; Wait-Enter }
            '3' { $m = $Script:NomesModuloRede['CacheDns']; Register-Solicitacao -Modulos @($m) -Origem 'Menu'; Invoke-ComProtecao { $null = Clear-CacheDns } $m; Wait-Enter }
            '0' { return }
            ''  { return }
            default { $msg = ("Opção inválida: '{0}'. Digite 0 a 3." -f (Format-OpcaoDigitada $op)) }
        }
    }
}

function Show-MenuImpressao {
    <#
      EFEITO (tela e leitura do operador; 7.3.6) — laço do submenu da opção 16 (ao lado de Show-MenuPoliticas e de
      Show-MenuRede; as funções que ele chama estão na 26/26b; despacho no menu Técnico, como o da 5: '16' { Invoke-ComProtecao { Show-MenuImpressao }
      'Impressão (diagnóstico)' }, sem Wait-Enter — cada item do submenu já espera o ENTER).
      Mesmo padrão de Show-MenuPoliticas:
      redesenha (Add-LinhasMenuImpressao) e lê UMA opção (Read-OpcaoOperador): 1 diagnóstico, 2 remover os travados,
      3 reiniciar o Spooler; 0 ou ENTER voltam; fim da entrada (EOF) volta sem executar nada; opção inválida = mensagem
      na próxima tela. Cada item roda em Invoke-ComProtecao com o módulo dele; as ações têm as próprias travas.
    #>
    $msg = $null
    while ($true) {
        if (-not $Silencioso) { try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> } }
        $l = New-Object System.Collections.ArrayList
        Add-LinhasMenuImpressao -Destino $l -Largura (Get-DimensoesConsole).Largura -Administrador ([bool]$Script:Ambiente.Administrador) -Simulacao ([bool]$Script:Estado.Simulacao) `
                                -Auditoria ($Script:Estado.ModoEfetivo -eq 'Auditoria') -MinutosTravado ([int]$Script:Config.MinutosTrabalhoTravado) -Mensagem $msg `
                                -DestrutivoBloqueado ([bool]$Script:Estado.DestrutivoBloqueado)
        $op = Read-OpcaoSubmenu -Linhas $l   # 8.0.0 — mostra, pergunta e lê como os outros submenus
        $msg = $null
        if ($null -eq $op) { return }   # fim da entrada: volta, como ENTER (nada é executado)
        switch ($op) {
            '1' { Invoke-ComProtecao { $null = Show-EstadoImpressao } 'Impressão (diagnóstico)'; Wait-Enter }
            '2' { Invoke-ComProtecao { Invoke-RemocaoTrabalhosTravados } 'Impressão (trabalhos travados)'; Wait-Enter }
            '3' { Invoke-ComProtecao { Invoke-ReinicioSpooler } 'Impressão (Spooler)'; Wait-Enter }
            '0' { return }
            ''  { return }
            default { $msg = ("Opção inválida: '{0}'. Digite 0 a 3." -f (Format-OpcaoDigitada $op)) }
        }
    }
}

function Show-NavegadoresDetectados {
    <# Tela informativa do menu Técnico: o que foi detectado e o que será feito. #>
    if ($Silencioso) { return }
    Write-Titulo 'NAVEGADORES DETECTADOS'
    $alvos = Get-NavegadoresInstalados
    if ($alvos.Count -eq 0) {
        Write-Host '   Nenhuma raiz de dados de navegador reconhecida nos perfis analisados.' -ForegroundColor Yellow
        return
    }
    $fmt = ' {0,-22} {1,-9} {2,-14} {3,-10} {4,-12} {5}'
    Write-Host ''
    Write-Host ($fmt -f 'NAVEGADOR', 'FAMÍLIA', 'PERFIL WINDOWS', 'CANAL', 'PROCESSO', 'SITUAÇÃO') -ForegroundColor White
    Write-Host (' ' + ('-' * 104)) -ForegroundColor DarkGray
    foreach ($a in $alvos) {
        $donos = Get-SidsDonosDeProcessos -Processos @($a.Processos)
        $estado = if ($donos.AlgumAberto) { 'em execução' } else { 'fechado' }
        $sit = if ($donos.AlgumAberto -and $Script:Config.IgnorarNavegadoresEmUso) { 'cache do dono será poupado' } else { 'cache será limpo' }
        Write-Host ($fmt -f (Limit-Texto $a.NomeExibicao 22), $a.Familia, (Limit-Texto $a.UsuarioPasta 14),
                    (Limit-Texto $a.Canal 10), $estado, $sit) -ForegroundColor $(if ($donos.AlgumAberto) { 'Yellow' } else { 'Green' })
    }
    Write-Host (' ' + ('-' * 104)) -ForegroundColor DarkGray
    Write-Host '   Somente caches são removidos. Senhas, cookies, favoritos, histórico,' -ForegroundColor DarkGray
    Write-Host '   extensões e sessões são preservados em todos os navegadores.' -ForegroundColor DarkGray
    Write-Host ''
}
