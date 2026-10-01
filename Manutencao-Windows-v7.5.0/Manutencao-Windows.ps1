<#
.SYNOPSIS
    Manutenção Windows Unificada — limpeza, diagnóstico, horário, servicing,
    certificados UEFI e gestão de perfis de usuário inativos (a versão fica em
    $Script:Versao, fonte única verificada no empacotamento).

.DESCRIPTION
    Prioridade obrigatória do projeto:
      Segurança > Integridade do Windows > Integridade dos dados >
      Confiabilidade > Auditabilidade > Performance > Conveniência.

    Regra final: limpeza é tolerante a falhas; exclusão de contas/perfis é
    FAIL-CLOSED. Havendo qualquer dúvida sobre identidade, SID, privilégios,
    sessão, processo, perfil, caminho, domínio, Entra ID, configuração ou
    backup — NÃO EXCLUIR.

.PARAMETER Modo
    Interativo  - menu (padrão)
    Auditoria   - somente leitura; só grava o próprio log/relatório
    Simulacao   - WhatIf completo
    Corporativo - não interativo, fail-closed, para RMM/Intune/SCCM/PDQ

.PARAMETER Interface
    Domestico - menu simplificado, sem qualquer acesso a exclusão de perfis
    Tecnico   - menu completo (padrão)

.PARAMETER Tarefas
    Modo Corporativo. Sem -Tarefas executa apenas Diagnostico + AuditoriaUsuarios.
    Valores: Diagnostico, AuditoriaUsuarios, Hora, WindowsTemp, Prefetch,
             UserTemp, Navegadores, Servicing, ChkdskScan, DismRestoreHealth,
             Sfc, DismComponentes, AtualizarCertificadosUEFI, Tudo,
             AvaliarPerfisInativos, RemoverPerfisLocal180,
             RemoverPerfisAD9Meses, RemoverPerfisLocal365,
             AvaliarInativosAD, RemoverPerfisInativosAD, ExcluirInativos365
    'Tudo' NÃO inclui exclusão, servicing nem atualização UEFI.
    7.5 — perfis inativos por DECISÃO ÚNICA (precedência Local >365 dias >
    AD >9 meses > Local >180 dias; o backup é o da regra):
      AvaliarPerfisInativos  avalia as três regras (somente leitura);
      RemoverPerfisLocal180  remove COM backup verificado (DestinoBackup);
      RemoverPerfisAD9Meses  remove SEM backup (conta no AD preservada);
      RemoverPerfisLocal365  remove SEM backup.
    Remover exige VersaoConfig=2, ExcluirContasLocais=true e a chave da regra
    (PermitirPoliticaLocal180/AD9Meses/Local365), todas desligadas por padrão;
    sem elas a tarefa fica BLOQUEADA (nada é removido). Legadas, com a
    semântica 7.5 registrada no log: ExcluirInativos365 = RemoverPerfisLocal365,
    RemoverPerfisInativosAD = RemoverPerfisAD9Meses, AvaliarInativosAD =
    avaliação só da regra AD >9 meses. As chaves antigas não autorizam nada.
    'ExclusaoUsuarios' foi DESCONTINUADA (7.4.0): seu significado mudou entre
    versões (auditoria na 7.2.x, exclusão na 7.3.0) e agora é recusada com
    código 7 — use AuditoriaUsuarios ou AvaliarPerfisInativos (listar).

.PARAMETER DiasInatividade
    LEGADO (7.5). A regra Local >180 dias tem período FIXO; um valor diferente
    de 180 bloqueia a regra nesta execução ([MIGRACAO]) em vez de mudá-la.

.NOTES
    Versão .....: 7.5.0 (políticas de perfis por DECISÃO ÚNICA: Local365 > AD9Meses > Local180; backup pela regra; AD independente do uso local; privilégio no AD por associação transitiva; cobertura AD separada da atividade; contraste validado; tela 7.5)
    Compat .....: Windows 10 1809+ / Windows 11 | PowerShell 5.1 e 7.x | x64/ARM64
    Encoding ...: UTF-8 com BOM (obrigatório)
    Dependências: nenhuma externa
#>

#Requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateSet('Interativo', 'Auditoria', 'Simulacao', 'Corporativo')]
    [string]$Modo = 'Interativo',

    [ValidateSet('Domestico', 'Tecnico')]
    [string]$Interface = 'Tecnico',

    # 7.2.0 — sem ValidateSet para aceitar também "A;B" e "A,B" vindos de CMD/BAT.
    # A validação real acontece em Get-TarefasNormalizadas (fail-closed no Corporativo).
    [string[]]$Tarefas,

    [ValidateRange(1, 3650)]
    [int]$DiasInatividade,

    [string]$ConfigPath,

    [string]$LogPath,

    [switch]$Simular,

    [switch]$Silencioso,

    [switch]$NaoPausar,

    [switch]$RelatorioJson,

    # Uso interno: marca a instância criada por auto-elevação.
    [switch]$Elevado,

    # Uso exclusivo dos testes do launcher: mostra como cada parâmetro chegou
    # ao PowerShell e encerra com 0, sem executar nada.
    [switch]$DiagnosticoLauncher,

    # 7.4.0 — só com -DiagnosticoLauncher: código de saída devolvido pelo
    # diagnóstico, para testar a propagação pelo .bat SEM executar manutenção.
    [ValidateRange(0, 255)]
    [int]$DiagnosticoCodigoSaida = 0
)

# =============================================================================
#  SEÇÃO 1 — IDENTIDADE, CÓDIGOS DE SAÍDA E ESTADO
# =============================================================================

# FONTE ÚNICA DA VERSÃO. Tools\Test-Pacote.ps1 recusa empacotar se .NOTES,
# launcher, config.json, README ou o nome do CHANGELOG divergirem deste valor.
$Script:Versao  = '7.5.0'
$Script:AppNome = 'Manutenção Windows Unificada'
$Script:TituloTela = 'Manutenção Windows'   # 7.5 — título da tela: "Manutenção Windows 7.5"
$Script:RaizApp = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }

$Script:ExitCode = @{
    Sucesso              = 0
    ErroGeral            = 1
    PrivilegioInsuf      = 2
    OperacaoCancelada    = 3
    ErroParcial          = 4
    FalhaLimpeza         = 5
    FalhaExclusaoUsuario = 6
    ConfiguracaoInvalida = 7
    AmbienteNaoSuportado = 8
    AssinaturaInvalida   = 9   # novo na 7.2.0; códigos 0-8 inalterados
}

$Script:Estado = [ordered]@{
    RunId        = ([guid]::NewGuid()).ToString('N').Substring(0, 12).ToUpper()
    Inicio       = Get-Date
    Termino      = $null
    LogFile      = $null
    JsonFile     = $null
    Simulacao    = $false
    Cancelado    = $false
    ModoEfetivo  = $Modo
    TarefasExec  = @()
    ConfigOrigem = ''
    ConfigDegradada = $false      # rodando com padrões internos após config inválida
    TarefasInvalidas = $false     # -Tarefas com valor desconhecido (Corporativo)
    LogIndisponivel = $false      # nenhum destino seguro de log disponível
    PastaLogEfetiva = $null       # pasta onde o log foi realmente criado
    JsonObrigatorioFalhou = $false # relatório JSON exigido não pôde ser gravado
    NavegadoresDetectados = @()    # snapshot para o relatório (sem redescoberta)
    ModulosSolicitados = $null     # nome do módulo -> origem (Menu/Preparacao/Corporativo)
    PoliticaAtiva = 'Manual'       # 'Manual' (seleção assistida), 'Inativos365' (depreciada) ou 'Inativos9MesesAD' (rc6)
    PoliticaInativosAD = $null     # rc6 — última avaliação com consulta AD (alvos, contadores, status da consulta AD)
    PoliticasPerfis = $null        # 7.5 — último plano das políticas de perfis (decisão única)
    TemaCores = $null              # 7.5 — mapa de cores efetivo (Initialize-TemaCores)
    ReferenciaTemporalConfiavel = $false
    MotivoReferenciaTemporal = 'relógio ainda não validado nesta execução'
    # 7.4.0 — evidência temporal: validade medida em relógio MONOTÔNICO
    # (segundos desde o início do processo), imune a ajustes do relógio civil.
    ReferenciaTemporalValidaAteSeg = $null
    EvidenciaTemporal = $null
    PastaLogControlada = $null     # $true/$false/$null (não verificado)
    Hora = $null                   # resultado da sincronização (flag por RunId)
    Seguranca = $null              # TPM / Secure Boot / certificados UEFI (rc2: + metadados da coleta)
    DiagnosticoTentativa = $null   # rc2 — última tentativa de coleta (Concluida/Erro): falha visível no painel
    DiagnosticoRodadas = 0         # rc2 — rodadas de coleta concluídas nesta execução
    SolicitacaoUEFI = $null        # rc2 — escrita da opção 12 (tentada/registrada): invalida o item UEFI do painel
    Identidade = $null             # rc4 — identidade da sessão e de execução (cache da última coleta; SÓ exibição)
    Servicing = $null              # DISM / SFC / CHKDSK
    PreparacaoConcluida = $false
    TarefasSolicitadas = @()       # tarefas explicitamente pedidas pelo operador
    ExitCodeElevado = $null       # código real devolvido pela instância elevada
    AssinaturaOk = $null          # resultado de Test-AssinaturaScript
    DestrutivoBloqueado = $false  # trava geral de operações destrutivas
    StatusFinal  = 'INDETERMINADO'
    ExitCodeFinal = 1
}

$Script:Stats = @{
    ArquivosAnalisados   = 0
    ArquivosRemovidos    = 0
    ArquivosIgnorados    = 0
    PastasAnalisadas     = 0
    EspacoLiberado       = 0.0
    UsuariosAnalisados   = 0
    UsuariosElegiveis    = 0
    UsuariosSelecionados = 0
    UsuariosExcluidos    = 0
    UsuariosComFalha     = 0
    UsuariosAbortados    = 0
    Erros                = 0
    Avisos               = 0
    PermissoesNegadas    = 0
    OperacoesIgnoradas   = 0
    BackupsCriados       = 0
}

# Relógio monotônico do processo: idade de evidências e durações.
$Script:RelogioMonotonico = [Diagnostics.Stopwatch]::StartNew()

$Script:Modulos        = [ordered]@{}   # status textual (compatibilidade)
$Script:ModulosDetalhe = [ordered]@{}   # registro estruturado (7.2.2; contrato ampliado na 7.3.0)
$Script:Mensagens  = @{ Erros = @(); Avisos = @() }   # para o relatório JSON

# Defesa adicional (a proteção primária é sempre SID + grupo Administradores)
$Script:ContasProtegidasNome = @(
    'Administrator', 'Administrador', 'Admin', 'Guest', 'Convidado', 'Public', 'Público',
    'Default', 'Default User', 'defaultuser0', 'defaultuser100', 'DefaultAccount',
    'All Users', 'SYSTEM', 'LOCAL SERVICE', 'NETWORK SERVICE', 'LocalService',
    'NetworkService', 'WDAGUtilityAccount', 'krbtgt', 'sshd', 'MSSQLSERVER'
)

# Raízes críticas — nunca podem ser alvo de exclusão, em nenhum contexto.
#
# ATENÇÃO (bug corrigido na 7.2.0): em PowerShell o operador vírgula tem
# precedência MAIOR que o '+'. Escrito sem parênteses, o primeiro elemento
#     $env:SystemDrive + '\', $env:SystemRoot, ...
# era interpretado como  $env:SystemDrive + @('\', $env:SystemRoot, ...)  =>
# concatenação de STRING. A variável virava uma única string e a barreira de
# caminhos críticos nunca casava com nada. O parêntese explícito é obrigatório.
$Script:CaminhosCriticos = @(
    ($env:SystemDrive + '\'),
    $env:SystemRoot,
    (Join-Path $env:SystemRoot 'System32'),
    (Join-Path $env:SystemRoot 'SysWOW64'),
    (Join-Path $env:SystemDrive 'Users'),
    (Join-Path $env:SystemDrive 'ProgramData'),
    ${env:ProgramFiles},
    ${env:ProgramFiles(x86)},
    $env:USERPROFILE
) | Where-Object { $_ -and ($_ -is [string]) -and $_.Trim() }
$Script:CaminhosCriticos = @($Script:CaminhosCriticos)   # garante array real

# Pastas pessoais — jamais tocadas pelo motor de limpeza
$Script:PastasPessoais = @(
    'Documents', 'Documentos', 'Desktop', 'Área de Trabalho', 'Downloads',
    'Pictures', 'Imagens', 'Videos', 'Vídeos', 'Music', 'Músicas',
    'Favorites', 'Favoritos', 'Contacts', 'Links', 'Saved Games', 'OneDrive'
)

$Script:RaizesTemporarias = @()   # lista branca do motor de limpeza
$Script:CachesNavegadorAutorizados = @()   # subconjunto gerado pelo catálogo
$Script:RaizesPortateisEfetivas = @()      # raízes portáteis validadas nesta execução
$Script:RaizPerfis        = (Join-Path $env:SystemDrive 'Users')

# =============================================================================
#  SEÇÃO 2 — CONFIGURAÇÃO (esquema único: config.json ↔ código ↔ menu ↔ README)
# =============================================================================

<#
  Cada chave declarada aqui É efetivamente consumida pelo código. O esquema é a
  única fonte de verdade: gera os padrões, valida tipos/faixas e rejeita chaves
  desconhecidas. Se uma chave deixar de ser usada, ela sai daqui e do JSON.
#>
$Script:Schema = [ordered]@{
    # 7.5 — VERSÃO DO FORMATO. Ausente no arquivo = 1 (configuração anterior à
    # 7.5): tudo continua funcionando, mas as políticas de exclusão ficam
    # BLOQUEADAS ([MIGRACAO]) — configuração antiga não é consentimento para as
    # regras novas (AD independente do uso local, backup decidido pela regra).
    VersaoConfig               = @{ Tipo = 'int';  Padrao = 2;     Min = 1; Max = 2; Destrutiva = $false }
    # LEGADA (7.5): a política Local180 tem período FIXO de 180 dias. Valor
    # diferente de 180 bloqueia a Local180 até a migração ([MIGRACAO]).
    DiasInatividade            = @{ Tipo = 'int';  Padrao = 180;   Min = 1; Max = 3650; Destrutiva = $false; Legada = 'a política Local >180 dias tem período FIXO (180); remova a chave ou use 180' }
    LimparWindowsTemp          = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    # 7.4.0: Prefetch volta a ser FALSE por padrão (era true desde a 7.2.0).
    # Não é recomendado como rotina: o Windows recria o cache e a primeira
    # abertura de cada aplicativo fica mais lenta. Continua disponível (opt-in).
    LimparPrefetch             = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }
    LimparUserTemp             = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    LimparChrome               = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    LimparEdge                 = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    LimparFirefox              = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    IgnorarNavegadoresEmUso    = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }

    # --- 7.2.0: catálogo de navegadores adicionais (somente cache) ---
    LimparOutrosNavegadores    = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    NavegadoresAdicionaisHabilitados = @{ Tipo = 'array<string>'; Padrao = @('Brave','Opera','OperaGX','Vivaldi','Chromium','Yandex','Waterfox','LibreWolf','PaleMoon','TorBrowser','AvastSecure','AVGSecure'); Destrutiva = $false }
    # Portáteis: NUNCA descobertos por varredura. Só raízes explícitas e validadas.
    # Formato legado (7.2.0): identifica o navegador pelo nome da pasta.
    RaizesNavegadoresPortateis = @{ Tipo = 'array<path>'; Padrao = @(); Destrutiva = $true }
    # Formato estruturado (7.2.1): { "Navegador": "TorBrowser", "Raiz": "D:\..." }
    NavegadoresPortateisConfigurados = @{ Tipo = 'array<objeto>'; Padrao = @(); Destrutiva = $true }
    IdadeMinimaArquivoHoras    = @{ Tipo = 'int';  Padrao = 0; Min = 0; Max = 8760; Destrutiva = $false }
    ProfundidadeMaxima         = @{ Tipo = 'int';  Padrao = 12; Min = 1; Max = 64;   Destrutiva = $false }

    # --- Avançado: dados pessoais (Firefox) ---
    LimparDadosPessoaisFirefox = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }

    # --- Avançado: perfis e contas ---
    ExcluirContasLocais        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    PermitirRemoverPerfilDominio = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    PermitirRemoverPerfilEntraID = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    ForcarEncerramentoProcessos  = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    # 7.5 — identidade LOCAL: a exclusão remove a CONTA e o perfil (contrato
    # conta+perfil). Só com esta autorização explícita; sem ela o alvo local
    # fica bloqueado ([CONTA_LOCAL]) — nunca vira "só o perfil".
    PermitirRemoverContaLocal  = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    # LEGADA (7.5): o backup é decidido pela REGRA efetiva (Local180 sempre,
    # AD9Meses e Local365 nunca); esta chave não liga nem desliga nada.
    CriarBackupPerfil          = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false; Legada = 'o backup é decidido pela regra efetiva (Local >180 dias sempre com backup; AD >9 meses e Local >365 dias nunca)' }
    # Destino do backup verificado da Local180 (obrigatório para ela).
    DestinoBackup              = @{ Tipo = 'path'; Padrao = '';      Destrutiva = $false }

    # --- Execução e log ---
    ModoSimulacao              = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }
    PastaLogs                  = @{ Tipo = 'path'; Padrao = '';      Destrutiva = $false }
    DetalharItensNoLog         = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    GerarRelatorioJson         = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }
    # 7.2.1 — quando true, falhar ao gravar o JSON deixa de ser cosmético:
    # o status vira SUCESSO PARCIAL/FALHA e o código de saída não fica 0.
    ExigirRelatorioJsonNoCorporativo = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }
    RetencaoLogsDias           = @{ Tipo = 'int';  Padrao = 30; Min = 0; Max = 3650; Destrutiva = $false }
    # Nome canônico a partir da 7.1.1. O valor NÃO trunca nem rotaciona o log:
    # ao ser atingido, apenas o detalhamento item a item é desligado.
    LimiteDetalhamentoLogMB    = @{ Tipo = 'int';  Padrao = 10; Min = 0; Max = 1024; Destrutiva = $false }
    # Alias legado (7.1.0). Continua aceito; se informado sozinho, alimenta
    # LimiteDetalhamentoLogMB. Mantido para não quebrar config.json existentes.
    TamanhoMaximoLogMB         = @{ Tipo = 'int';  Padrao = 10; Min = 0; Max = 1024; Destrutiva = $false; Alias = 'LimiteDetalhamentoLogMB' }

    # --- Horário ---
    # --- 7.2.0: integridade e assinatura ---
    ExigirAssinaturaValida         = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }
    VerificarIntegridadeBackupPorHash = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }

    ServidoresNTP              = @{ Tipo = 'ntp';  Padrao = 'pool.ntp.org,0x8 time.windows.com,0x8'; Destrutiva = $false }

    # --- 7.3.0: preparação, servicing, certificados e política de inativos ---
    SincronizarHoraNoInicio    = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    VerificarSegurancaNoInicio = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $false }
    # Peers só são reescritos com esta opção explícita (e nunca sob GPO).
    ReconfigurarPeersNTP       = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    ExecutarServicingNaManutencaoCompleta = @{ Tipo = 'bool'; Padrao = $true; Destrutiva = $false }
    LimparComponentesSomenteSeRecomendado = @{ Tipo = 'bool'; Padrao = $true; Destrutiva = $false }
    # 7.4.0: atualização UEFI é OPT-IN (era true na 7.3.0).
    PermitirAtualizacaoCertificadosUEFI   = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    # 7.4.0: com BitLocker ATIVO, o modo Corporativo (sem operador) só solicita
    # a atualização UEFI se o administrador ATESTAR que a senha de recuperação
    # está custodiada fora da máquina (AD/Entra/cofre). A ferramenta não
    # consegue comprovar custódia externa; existência de protetor não basta.
    AtestarRecuperacaoBitLockerExterna    = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    # LEGADA (7.5): substituída por PermitirPoliticaLocal365. Não autoriza nada.
    ExcluirInativos365SemBackup = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'substituída por PermitirPoliticaLocal365 (VersaoConfig 2)' }
    # 7.4.0: evidência temporal exigida para qualquer exclusão por idade.
    LimiteDesvioRelogioSegundos      = @{ Tipo = 'int'; Padrao = 300; Min = 1;  Max = 3600; Destrutiva = $false }
    ValidadeEvidenciaTemporalMinutos = @{ Tipo = 'int'; Padrao = 60;  Min = 5;  Max = 1440; Destrutiva = $false }
    ConfigurarNTPEmDominio     = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    MarcarComoFonteConfiavel   = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }

    # --- 7.5: POLÍTICAS DE PERFIS (decisão única Get-DecisaoPoliticaPerfil) ---
    # Precedência: Local365 > AD9Meses > Local180 > preservar. Cada regra tem a
    # SUA autorização (cumulativa com a trava global ExcluirContasLocais e com
    # as permissões por tipo de identidade). Backup decidido pela regra.
    #   Local180 : uso local há mais de 180 dias (fixo) — backup verificado obrigatório
    #   AD9Meses : último logon no AD há mais de 9 meses de calendário, independente
    #              do uso local; remove só o perfil local — SEM backup
    #   Local365 : uso local há mais de 365 dias — SEM backup; precede as demais
    PermitirPoliticaLocal180        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    PermitirPoliticaAD9Meses        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    PermitirPoliticaLocal365        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    # SIDs protegidos ADICIONAIS (contas ou grupos): conta com esse SID, membro
    # (transitivo) de grupo local com esse SID ou com o SID nos grupos do token
    # do AD (tokenGroups) nunca é removida.
    SidsProtegidosAdicionais        = @{ Tipo = 'array<sid>'; Padrao = @(); Destrutiva = $false }
    # Cores da tela: Auto valida a paleta EFETIVA do console (contraste WCAG
    # >= 4,5:1) e, sem paleta verificável (ex.: Windows Terminal), usa a cor
    # padrão do tema; Claro/Escuro forçam o mapa validado para esse fundo;
    # SemCores desliga as cores. Nunca altera o terminal.
    TemaCores                       = @{ Tipo = 'enum'; Padrao = 'Auto'; Valores = @('Auto', 'Claro', 'Escuro', 'SemCores'); Destrutiva = $false }
    # LEGADAS (7.5) — aceitas para migração, não autorizam nada:
    PermitirRemoverPerfisInativosAD = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'substituída por PermitirPoliticaAD9Meses (VersaoConfig 2; AD independente do uso local)' }
    # false explícito (pedia backup na política AD) CONFLITA com a AD9Meses, que
    # nunca faz backup: a AD9Meses fica bloqueada ([MIGRACAO]) até a revisão.
    PerfisInativosADSemBackup       = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $true; Legada = 'a AD >9 meses nunca faz backup; false explícito bloqueia a regra até a revisão' }
    # Condição ADICIONAL da AD9Meses (nunca substitui a verificação de tempo).
    ExigirContaADDesabilitada       = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }
    TimeoutConsultaADSegundos       = @{ Tipo = 'int'; Padrao = 15; Min = 1; Max = 120; Destrutiva = $false }
    MaxControladoresConsultaAD      = @{ Tipo = 'int'; Padrao = 50; Min = 1; Max = 500; Destrutiva = $false }
    TempoMaximoAvaliacaoADMinutos   = @{ Tipo = 'int'; Padrao = 30; Min = 1; Max = 240; Destrutiva = $false }
}

function Get-DefaultConfig {
    $c = [ordered]@{}
    foreach ($k in $Script:Schema.Keys) { $c[$k] = $Script:Schema[$k].Padrao }
    return $c
}

function Test-CaminhoSintaxeValida {
    param([string]$Caminho)
    if ([string]::IsNullOrWhiteSpace($Caminho)) { return $true }   # vazio = "não definido"
    if ($Caminho.IndexOfAny([IO.Path]::GetInvalidPathChars()) -ge 0) { return $false }
    try { [void][IO.Path]::GetFullPath($Caminho); return $true } catch { return $false }
}

function Test-ListaNTPValida {
    <# Formato aceito: "host[,0xN]" separados por espaço. #>
    param([string]$Lista)
    if ([string]::IsNullOrWhiteSpace($Lista)) { return $false }
    foreach ($peer in ($Lista -split '\s+' | Where-Object { $_ })) {
        if ($peer -notmatch '^[A-Za-z0-9][A-Za-z0-9\.\-]{1,253}(,0x[0-9a-fA-F]{1,2})?$') { return $false }
    }
    return $true
}

function Import-AppConfig {
    <#
      Carregamento FAIL-CLOSED. Retorna:
        Config    - configuração efetiva (ou padrões, se degradada)
        Erros     - lista de problemas bloqueantes
        Avisos    - lista de observações não bloqueantes
        Origem    - de onde veio
        Explicito - o usuário passou -ConfigPath
      Nenhuma coerção implícita: "false" (string) é ERRO, não $true.
    #>
    param([string]$Caminho)

    $cfg    = Get-DefaultConfig
    $erros  = @()
    $avisos = @()
    $explicito = [bool]$Caminho
    $arquivo = if ($Caminho) { $Caminho } else { Join-Path $Script:RaizApp 'Config\config.json' }

    if (-not (Test-Path -LiteralPath $arquivo)) {
        if ($explicito) { $erros += "Arquivo de configuração informado em -ConfigPath não existe: $arquivo" }
        return [pscustomobject]@{ Config = $cfg; Erros = $erros; Avisos = $avisos
                                  Origem = '(padrões internos — config.json ausente)'; Explicito = $explicito }
    }

    $json = $null
    try {
        $texto = Get-Content -LiteralPath $arquivo -Raw -Encoding UTF8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($texto)) { throw 'arquivo vazio' }
        $json = $texto | ConvertFrom-Json -ErrorAction Stop
    } catch {
        $erros += "JSON inválido ou ilegível em '$arquivo': $($_.Exception.Message)"
        return [pscustomobject]@{ Config = $cfg; Erros = $erros; Avisos = $avisos
                                  Origem = $arquivo; Explicito = $explicito }
    }

    $vistos = @{}
    $brutos = @{}      # valores brutos por chave, para regras cruzadas (alias)
    foreach ($p in $json.PSObject.Properties) {
        $nome = $p.Name
        if ($nome.StartsWith('_')) { continue }                     # comentários

        if (-not $Script:Schema.Contains($nome)) {
            # Política: em Corporativo um erro de digitação NUNCA passa silencioso
            # (fail-closed). Nos demais modos vira aviso e o padrão seguro vale.
            $msg = "Propriedade desconhecida em config.json: '$nome'. Verifique se não é erro de digitação."
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg }
            else { $avisos += ($msg + ' Ignorada; o padrão interno seguro será usado.') }
            continue
        }

        $def = $Script:Schema[$nome]
        $v   = $p.Value
        $tipoRecebido = if ($null -eq $v) { 'null' } else { $v.GetType().Name }
        $destino = if ($def.Contains('Alias')) { $def.Alias } else { $nome }
        $vistos[$nome] = $true
        $brutos[$nome] = $v

        if ($null -eq $v) {
            $erros += "'$nome' está null. Informe um valor do tipo '$($def.Tipo)' ou remova a chave para usar o padrão."
            continue
        }
        $ehArray = ($v -is [array]) -or (($v -is [System.Collections.IEnumerable]) -and ($v -isnot [string]))
        if ($ehArray -and ($def.Tipo -notlike 'array<*')) {
            $erros += "'$nome' recebeu uma lista; o tipo esperado é '$($def.Tipo)'."
            continue
        }
        if (-not $ehArray -and ($def.Tipo -like 'array<*')) {
            # 7.3.0 - a versao anterior usava barra+aspas dentro de string PowerShell,
            # o que e invalido (barra invertida nao escapa aspas em PowerShell) e
            # impedia o script inteiro de carregar. Formatacao com -f e aspas simples.
            $erros += ('''{0}'' deve ser uma lista JSON (ex.: ["A","B"]). Recebido: {1}.' -f $nome, $tipoRecebido)
            continue
        }
        if ($v -is [System.Management.Automation.PSCustomObject]) {
            $erros += "'$nome' recebeu um objeto JSON; o tipo esperado é '$($def.Tipo)'."
            continue
        }

        switch ($def.Tipo) {
            'bool' {
                if ($v -is [bool]) { $cfg[$destino] = $v }
                else { $erros += "'$nome' deve ser booleano JSON (true/false, sem aspas). Recebido: '$v' ($tipoRecebido)." }
            }
            'int' {
                if (($v -is [int]) -or ($v -is [long]) -or ($v -is [int16]) -or ($v -is [byte])) {
                    # rc5 — faixa conferida como [long] ANTES do cast: um [int]
                    # direto de 99999999999 (Int64 no PowerShell 7) lançava
                    # exceção e a execução morria com erro geral (1) em vez de
                    # erro de configuração fail-closed (7).
                    $n = [long]$v
                    if ($n -lt $def.Min -or $n -gt $def.Max) { $erros += "'$nome' deve estar entre $($def.Min) e $($def.Max). Recebido: $n." }
                    else { $cfg[$destino] = [int]$n }
                } elseif (($v.GetType().FullName -eq 'System.Numerics.BigInteger') -or
                          (($v -is [double] -or $v -is [decimal]) -and [Math]::Abs([double]$v) -gt [double][long]::MaxValue)) {
                    # Inteiro JSON além de Int64: BigInteger no PowerShell 7,
                    # decimal/double no 5.1 — fora da faixa, não "fracionário".
                    $erros += "'$nome' deve estar entre $($def.Min) e $($def.Max). Recebido: $v."
                } elseif ($v -is [double] -or $v -is [decimal]) {
                    $erros += "'$nome' deve ser inteiro, não fracionário. Recebido: $v."
                } else { $erros += "'$nome' deve ser um número inteiro JSON (sem aspas). Recebido: '$v' ($tipoRecebido)." }
            }
            'path' {
                if ($v -isnot [string]) { $erros += "'$nome' deve ser uma string de caminho. Recebido: $tipoRecebido." }
                elseif (-not (Test-CaminhoSintaxeValida $v)) { $erros += "'$nome' não é um caminho válido: '$v'." }
                else { $cfg[$destino] = $v.Trim() }
            }
            'ntp' {
                if ($v -isnot [string]) { $erros += "'$nome' deve ser uma string. Recebido: $tipoRecebido." }
                elseif (-not (Test-ListaNTPValida $v)) { $erros += "'$nome' inválido. Formato esperado: 'host,0x8 host2,0x8'. Recebido: '$v'." }
                else { $cfg[$destino] = $v.Trim() }
            }
            'array<string>' {
                $itens = @($v)
                $limpos = @()
                foreach ($i in $itens) {
                    if ($i -isnot [string]) { $erros += "'$nome': todos os itens devem ser strings. Item inválido: '$i'."; continue }
                    $t = $i.Trim()
                    if (-not $t) { $erros += "'$nome': item vazio não é permitido."; continue }
                    if ($limpos -contains $t) { $erros += "'$nome': item duplicado '$t'."; continue }
                    $limpos += $t
                }
                if ($erros.Count -eq 0 -or -not ($erros -match [regex]::Escape("'$nome'"))) { $cfg[$destino] = @($limpos) }
            }
            'array<objeto>' {
                $itens = @($v)
                $limpos = @(); $vistosRaiz = @()
                foreach ($i in $itens) {
                    if ($null -eq $i) { $erros += "'$nome': item nulo."; continue }
                    # 16 — só as propriedades documentadas são aceitas
                    $props = @($i.PSObject.Properties.Name)
                    $desconhecidas = @($props | Where-Object { $_ -notin @('Navegador', 'Raiz') })
                    if ($desconhecidas.Count -gt 0) {
                        $msg = "'$nome': propriedade desconhecida em um item: $($desconhecidas -join ', '). Aceitas: Navegador, Raiz."
                        if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg; continue }
                        else { $avisos += ($msg + ' Item ignorado.'); continue }
                    }

                    $nav = $null; $raiz = $null
                    try { $nav = "$($i.Navegador)"; $raiz = "$($i.Raiz)" } catch { }
                    if (-not $nav -or -not $raiz) { $erros += "'$nome': cada item precisa ter 'Navegador' e 'Raiz'."; continue }

                    # 15 — o nome precisa existir no catálogo (TorBrower => erro)
                    $chavesCat = @(Get-CatalogoNavegadores | ForEach-Object { $_.Chave })
                    $chaveOk = $chavesCat | Where-Object { $_ -ieq $nav.Trim() } | Select-Object -First 1
                    if (-not $chaveOk) {
                        $msg = "'$nome': navegador '$nav' não existe no catálogo. Valores aceitos: $($chavesCat -join ', ')."
                        if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg; continue }
                        else { $avisos += ($msg + ' Item ignorado.'); continue }
                    }

                    if (-not (Test-CaminhoSintaxeValida $raiz)) { $erros += "'$nome': raiz inválida '$raiz'."; continue }
                    if (-not (Test-CaminhoTotalmenteQualificado $raiz)) { $erros += "'$nome': a raiz '$raiz' precisa ser totalmente qualificada (ex.: D:\Apps\... ou \\servidor\share\...)."; continue }

                    # 17 — deduplicar DEPOIS de normalizar: 'D:\A\Tor', 'D:\A\Tor\'
                    # e 'D:\A\X\..\Tor' são a mesma raiz.
                    $raizNorm = Get-CaminhoNormalizado $raiz
                    if (-not $raizNorm) { $erros += "'$nome': raiz não normalizável '$raiz'."; continue }
                    if ($vistosRaiz -contains $raizNorm) {
                        $msg = "'$nome': raiz duplicada após normalização ('$raiz' resolve para '$raizNorm')."
                        if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg } else { $avisos += ($msg + ' Duplicata ignorada.') }
                        continue
                    }
                    $vistosRaiz += $raizNorm
                    $limpos += [pscustomobject]@{ Navegador = $chaveOk; Raiz = $raizNorm }
                }
                if (-not ($erros -match [regex]::Escape("'$nome'"))) { $cfg[$destino] = @($limpos) }
            }
            'enum' {
                # 7.5 — texto de um conjunto fechado (caixa ignorada; grava a forma canônica)
                if ($v -isnot [string]) { $erros += ("'{0}' deve ser um texto entre: {1}. Recebido: {2}." -f $nome, ($def.Valores -join ', '), $tipoRecebido) }
                else {
                    $canon = @($def.Valores | Where-Object { $_ -ieq $v.Trim() }) | Select-Object -First 1
                    if (-not $canon) { $erros += ("'{0}' inválido: '{1}'. Valores aceitos: {2}." -f $nome, $v, ($def.Valores -join ', ')) }
                    else { $cfg[$destino] = $canon }
                }
            }
            'array<sid>' {
                # 7.5 — lista de SIDs (contas ou grupos) protegidos adicionalmente
                $limpos = @()
                foreach ($i in @($v)) {
                    if ($i -isnot [string]) { $erros += "'$nome': todos os itens devem ser SIDs em texto."; continue }
                    $t = $i.Trim().ToUpperInvariant()
                    if ($t -notmatch '^S-1-\d+(-\d+)+$') { $erros += "'$nome': SID inválido '$i'."; continue }
                    if ($limpos -contains $t) { $erros += "'$nome': SID duplicado '$t'."; continue }
                    $limpos += $t
                }
                if (-not ($erros -match [regex]::Escape("'$nome'"))) { $cfg[$destino] = @($limpos) }
            }
            'array<path>' {
                $itens = @($v)
                $limpos = @()
                foreach ($i in $itens) {
                    if ($i -isnot [string]) { $erros += "'$nome': todos os itens devem ser caminhos em string."; continue }
                    $t = $i.Trim()
                    if (-not $t) { $erros += "'$nome': caminho vazio não é permitido."; continue }
                    if (-not (Test-CaminhoSintaxeValida $t)) { $erros += "'$nome': caminho inválido '$t'."; continue }
                    if (-not (Test-CaminhoTotalmenteQualificado $t)) { $erros += "'$nome': o caminho '$t' precisa ser totalmente qualificado (ex.: D:\Apps\... ou \\servidor\share\...)."; continue }
                    if ($limpos -contains $t) { $erros += "'$nome': caminho duplicado '$t'."; continue }
                    $limpos += $t
                }
                if (-not ($erros -match [regex]::Escape("'$nome'"))) { $cfg[$destino] = @($limpos) }
            }
            default { $erros += "'$nome' possui tipo de esquema não reconhecido ('$($def.Tipo)')." }
        }
    }

    # ---- Alias legado 'TamanhoMaximoLogMB' -> 'LimiteDetalhamentoLogMB' ----
    # Resolvido pelos VALORES BRUTOS lidos do JSON, nunca pela ordem em que as
    # propriedades aparecem no arquivo.
    $temAlias    = $vistos.Contains('TamanhoMaximoLogMB')
    $temCanonico = $vistos.Contains('LimiteDetalhamentoLogMB')

    if ($temAlias -and $temCanonico) {
        $vAlias    = $brutos['TamanhoMaximoLogMB']
        $vCanonico = $brutos['LimiteDetalhamentoLogMB']
        if ($vAlias -ne $vCanonico) {
            $msg = "'TamanhoMaximoLogMB' ($vAlias) e 'LimiteDetalhamentoLogMB' ($vCanonico) foram informados com valores diferentes."
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
                $erros += ($msg + ' Em modo Corporativo isso é ambíguo demais para prosseguir.')
            } else {
                $avisos += ($msg + " A chave canônica 'LimiteDetalhamentoLogMB' prevalece (valor aplicado: $vCanonico MB).")
                $cfg['LimiteDetalhamentoLogMB'] = $vCanonico
            }
        }
    } elseif ($temAlias) {
        $cfg['LimiteDetalhamentoLogMB'] = $brutos['TamanhoMaximoLogMB']
        $avisos += "'TamanhoMaximoLogMB' é alias legado de 'LimiteDetalhamentoLogMB' (valor aplicado: $($cfg['LimiteDetalhamentoLogMB']) MB). O limite desliga o detalhamento item a item; não trunca nem rotaciona o log."
    }
    # A chave legada sempre reflete o valor efetivo, para transparência no log.
    $cfg['TamanhoMaximoLogMB'] = $cfg['LimiteDetalhamentoLogMB']

    # ---- 7.5: versão do formato e chaves legadas ----
    # Arquivo SEM VersaoConfig = formato anterior à 7.5 (versão 1). Nada é
    # convertido em silêncio: as chaves antigas não viram as novas autorizações.
    if (-not $vistos.Contains('VersaoConfig')) {
        $cfg['VersaoConfig'] = 1
        $avisos += 'config.json sem VersaoConfig (formato anterior à 7.5): diagnóstico, limpeza e avaliação funcionam, mas as políticas de exclusão de perfis ficam BLOQUEADAS [MIGRACAO] — configuração antiga não é consentimento para as regras da 7.5. Para migrar: "VersaoConfig": 2 e as chaves PermitirPoliticaLocal180 / PermitirPoliticaAD9Meses / PermitirPoliticaLocal365 (README, seção 0).'
    }
    $legadasPadrao = @()
    foreach ($k in @($vistos.Keys)) {
        $d = $Script:Schema[$k]
        if (-not $d -or -not $d.Contains('Legada')) { continue }
        $valor = $cfg[$k]
        $igual = if ($valor -is [bool] -or $d.Padrao -is [bool]) { [bool]$valor -eq [bool]$d.Padrao } else { "$valor" -eq "$($d.Padrao)" }
        if ($igual) { $legadasPadrao += $k }
        else { $avisos += ("Chave LEGADA '{0}' = {1}: {2}." -f $k, $valor, $d.Legada) }
    }
    if ($legadasPadrao.Count) { $avisos += ('Chaves legadas sem efeito (valor padrão), podem ser removidas: {0}.' -f ($legadasPadrao -join ', ')) }

    return [pscustomobject]@{ Config = $cfg; Erros = $erros; Avisos = $avisos
                              Origem = $arquivo; Explicito = $explicito }
}

function Test-ConfigCoerencia {
    <# Regras cruzadas, avaliadas depois da validação de tipos. #>
    param($Config, $Ambiente)
    $erros  = @()
    $avisos = @()

    if ($Config.CriarBackupPerfil -and [string]::IsNullOrWhiteSpace($Config.DestinoBackup)) {
        $erros += 'CriarBackupPerfil=true exige DestinoBackup preenchido.'
    }
    # 7.2.1 — em modo Corporativo, caminho cujo significado depende do diretório
    # de trabalho é recusado: o RMM não garante qual working directory usará.
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        foreach ($par in @(
            @{ N = 'DestinoBackup'; V = $Config.DestinoBackup },
            @{ N = 'PastaLogs';     V = $Config.PastaLogs },
            @{ N = '-LogPath';      V = $LogPath },
            @{ N = '-ConfigPath';   V = $ConfigPath })) {
            if ($par.V -and -not (Test-CaminhoTotalmenteQualificado $par.V)) {
                $erros += "$($par.N) precisa ser um caminho totalmente qualificado em modo Corporativo. Recebido: '$($par.V)'."
            }
        }
    } else {
        foreach ($par in @(
            @{ N = 'DestinoBackup'; V = $Config.DestinoBackup },
            @{ N = 'PastaLogs';     V = $Config.PastaLogs })) {
            if ($par.V -and -not (Test-CaminhoTotalmenteQualificado $par.V)) {
                $avisos += "$($par.N) não é totalmente qualificado ('$($par.V)'): será resolvido a partir do diretório atual."
            }
        }
    }

    if ($Config.DestinoBackup) {
        $d = try { [IO.Path]::GetFullPath($Config.DestinoBackup).TrimEnd('\') } catch { $null }
        if (-not $d) { $erros += "DestinoBackup não é um caminho absoluto válido: '$($Config.DestinoBackup)'." }
        elseif ($d -ieq $Script:RaizPerfis.TrimEnd('\')) { $erros += 'DestinoBackup não pode ser a raiz de perfis (C:\Users).' }
        elseif ($d.Length -le 3) { $erros += 'DestinoBackup não pode ser a raiz de um volume.' }
    }
    if ($Config.MarcarComoFonteConfiavel -and $Ambiente -and $Ambiente.PapelMaquina -lt 4) {
        $erros += "MarcarComoFonteConfiavel=true só é aceitável em controlador de domínio. Papel detectado: $($Ambiente.PapelMaquinaTexto)."
    }
    if ($Config.ConfigurarNTPEmDominio -and $Ambiente -and -not $Ambiente.PartOfDomain) {
        $avisos += 'ConfigurarNTPEmDominio=true não tem efeito: a máquina não pertence a um domínio.'
    }
    # 7.2.0 — nomes de navegador e raízes portáteis
    $chavesValidas = @(Get-CatalogoNavegadores | ForEach-Object { $_.Chave })
    $vistosNav = @()
    foreach ($n in @($Config.NavegadoresAdicionaisHabilitados)) {
        if (-not $n) { continue }
        if ($chavesValidas -notcontains $n) {
            $msg = "NavegadoresAdicionaisHabilitados: '$n' não existe no catálogo. Valores aceitos: $($chavesValidas -join ', ')."
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg }
            else { $avisos += ($msg + ' Item ignorado.') }
            continue
        }
        if ($vistosNav -contains $n) {
            $msg = "NavegadoresAdicionaisHabilitados: '$n' duplicado."
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg } else { $avisos += ($msg + ' Duplicata ignorada.') }
            continue
        }
        $vistosNav += $n
    }
    if ($Script:Estado.ModoEfetivo -ne 'Corporativo') { $Config.NavegadoresAdicionaisHabilitados = @($vistosNav) }

    # item 14 — deixar explícito que habilitar TorBrowser não basta.
    if ((@($Config.NavegadoresAdicionaisHabilitados) -contains 'TorBrowser') -and
        (@($Config.RaizesNavegadoresPortateis).Count -eq 0) -and
        (@($Config.NavegadoresPortateisConfigurados).Count -eq 0)) {
        $avisos += "TorBrowser está habilitado, mas nenhuma raiz portátil foi configurada: ele NÃO será procurado nem limpo. A raiz explícita (NavegadoresPortateisConfigurados ou RaizesNavegadoresPortateis) é a verdadeira trava de ativação."
    }

    $vistosRaiz = @()
    foreach ($r in @($Config.RaizesNavegadoresPortateis)) {
        if (-not $r) { continue }
        $rn = Get-CaminhoNormalizado $r
        $problema = $null
        if (-not $rn) { $problema = "caminho inválido '$r'" }
        elseif ($rn.Length -le 3) { $problema = "'$rn' é raiz de volume" }
        elseif ($vistosRaiz -contains $rn) { $problema = "'$rn' duplicado" }
        elseif ($Script:PastasPessoais -icontains (Split-Path $rn -Leaf)) { $problema = "'$rn' é pasta pessoal genérica" }
        if ($problema) {
            $msg = "RaizesNavegadoresPortateis: $problema."
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg } else { $avisos += ($msg + ' Item ignorado.') }
            continue
        }
        $vistosRaiz += $rn
    }
    if ($Script:Estado.ModoEfetivo -ne 'Corporativo') { $Config.RaizesNavegadoresPortateis = @($vistosRaiz) }
    if ($vistosRaiz.Count -gt 0) { $avisos += "Navegadores portáteis habilitados por raiz explícita: $($vistosRaiz.Count) caminho(s)." }

    if ($Config.LimparPrefetch) {
        $avisos += 'LimparPrefetch=true (o padrão é false desde a 7.4.0): o Windows recria esse cache automaticamente; a primeira abertura de cada aplicativo pode ficar temporariamente mais lenta.'
    }
    if ($Config.ExigirAssinaturaValida) {
        $avisos += 'ExigirAssinaturaValida=true: execução exigirá assinatura Authenticode válida (código 9 se ausente/ inválida).'
    }

    if ($Config.LimparDadosPessoaisFirefox) {
        $avisos += 'ATENÇÃO: LimparDadosPessoaisFirefox=true remove cookies.sqlite e places.sqlite (HISTÓRICO e FAVORITOS do Firefox).'
    }
    if ($Config.ExcluirContasLocais) {
        $avisos += 'ATENÇÃO: ExcluirContasLocais=true destrava a exclusão de perfis locais. Todas as demais proteções continuam ativas.'
    }
    if ($Config.ForcarEncerramentoProcessos) {
        $avisos += 'ATENÇÃO: ForcarEncerramentoProcessos=true. Ainda exige confirmação digitada e nunca atua em modo Corporativo.'
    }
    if ($Config.PermitirAtualizacaoCertificadosUEFI) {
        $avisos += 'PermitirAtualizacaoCertificadosUEFI=true: a atualização dos certificados UEFI pode ser solicitada pela opção/tarefa explícita (nunca reinicia a máquina).'
    }
    # 7.5 — políticas de perfis: cada regra tem autorização PRÓPRIA, cumulativa
    # com a trava global e com as permissões por tipo de identidade. O backup
    # é da REGRA (Local180 sempre; AD9Meses e Local365 nunca).
    $regrasLigadas = @()
    if ($Config.PermitirPoliticaLocal180) { $regrasLigadas += 'Local >180 dias (backup obrigatório)' }
    if ($Config.PermitirPoliticaAD9Meses) { $regrasLigadas += 'AD >9 meses (SEM BACKUP)' }
    if ($Config.PermitirPoliticaLocal365) { $regrasLigadas += 'Local >365 dias (SEM BACKUP)' }
    if ($regrasLigadas.Count) {
        if (-not $Config.ExcluirContasLocais) { $avisos += ('Políticas ligadas ({0}) NÃO têm efeito enquanto a trava global ExcluirContasLocais=false: só a avaliação funciona.' -f ($regrasLigadas -join '; ')) }
        else { $avisos += ('ATENÇÃO: exclusão de perfis HABILITADA para: {0} — somente por opção/tarefa explícita, com plano, confirmação e revalidação por alvo; a manutenção completa nunca exclui.' -f ($regrasLigadas -join '; ')) }
    }
    if ($Config.PermitirPoliticaLocal180 -and [string]::IsNullOrWhiteSpace($Config.DestinoBackup)) {
        $avisos += 'PermitirPoliticaLocal180=true sem DestinoBackup: a Local >180 dias fica BLOQUEADA [BACKUP] — ela SEMPRE exige backup verificado.'
    }
    if ($Config.PermitirPoliticaAD9Meses -and -not $Config.PermitirRemoverPerfilDominio) {
        $avisos += 'PermitirPoliticaAD9Meses=true sem PermitirRemoverPerfilDominio=true: nenhum perfil de domínio será removido.'
    }
    if ($Config.PermitirPoliticaAD9Meses -and $Config.PerfisInativosADSemBackup -eq $false) {
        $avisos += 'CONFLITO: PerfisInativosADSemBackup=false (legada) pedia backup na política AD, mas a AD >9 meses remove SEM backup: a regra fica BLOQUEADA [MIGRACAO] até a chave legada ser removida.'
    }
    if ([int]$Config.DiasInatividade -ne 180) {
        $avisos += ('DiasInatividade={0}: a Local >180 dias tem período FIXO; ela fica BLOQUEADA [MIGRACAO] até a chave ser removida ou voltar a 180 (os demais fluxos não usam o valor).' -f $Config.DiasInatividade)
    }
    if ($Config.PermitirRemoverContaLocal) {
        $avisos += 'ATENÇÃO: PermitirRemoverContaLocal=true — para identidades LOCAIS a exclusão remove a CONTA e o perfil (as duas ações aparecem no plano).'
    }
    if ($Config.PermitirRemoverPerfilEntraID) {
        $avisos += 'PermitirRemoverPerfilEntraID=true não basta: papéis do Microsoft Entra não são verificáveis localmente, então perfis Entra ID ficam sempre preservados [ENTRA_PRIVILEGIO_INDET].'
    }
    if (@($Config.SidsProtegidosAdicionais).Count) {
        $avisos += ('SidsProtegidosAdicionais: {0} SID(s) protegidos além dos grupos privilegiados internos.' -f @($Config.SidsProtegidosAdicionais).Count)
    }
    if ($Config.AtestarRecuperacaoBitLockerExterna) {
        $avisos += 'AtestarRecuperacaoBitLockerExterna=true: o administrador declara que as senhas de recuperação do BitLocker estão custodiadas fora das máquinas.'
    }
    return [pscustomobject]@{ Erros = $erros; Avisos = $avisos }
}

function Disable-OperacoesDestrutivas {
    <# Usado quando a configuração é degradada: zera toda flag destrutiva. #>
    param($Config, [string]$Motivo)
    foreach ($k in $Script:Schema.Keys) {
        if ($Script:Schema[$k].Destrutiva -and $Config[$k] -ne $Script:Schema[$k].Padrao) {
            $Config[$k] = $Script:Schema[$k].Padrao
        }
    }
    foreach ($k in @('ExcluirContasLocais', 'PermitirRemoverPerfilDominio', 'PermitirRemoverPerfilEntraID',
                     'LimparDadosPessoaisFirefox', 'ForcarEncerramentoProcessos', 'MarcarComoFonteConfiavel',
                     'ExcluirInativos365SemBackup', 'PermitirAtualizacaoCertificadosUEFI', 'ReconfigurarPeersNTP',
                     'AtestarRecuperacaoBitLockerExterna', 'PermitirRemoverPerfisInativosAD',
                     # 7.5 — PerfisInativosADSemBackup é LEGADA (volta ao padrão no laço acima):
                     # false forçado aqui criaria um conflito [MIGRACAO] sem sentido
                     'PermitirPoliticaLocal180', 'PermitirPoliticaAD9Meses', 'PermitirPoliticaLocal365', 'PermitirRemoverContaLocal')) {
        $Config[$k] = $false
    }
    $Script:Estado.DestrutivoBloqueado = $true
    $Script:Estado.ConfigDegradada = $true
    return $Config
}

# =============================================================================
#  SEÇÃO 3 — LOG E RELATÓRIO
# =============================================================================

function Get-DownloadsFolder {
    $chave = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $guid  = '{374DE290-123F-4565-9164-39C4925E467B}'
    try {
        $raw = (Get-ItemProperty -Path $chave -Name $guid -ErrorAction Stop).$guid
        $p = [Environment]::ExpandEnvironmentVariables($raw)
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    } catch { }
    # 7.2.2 — função puramente de RESOLUÇÃO: devolve um candidato e nunca cria
    # diretório. Toda criação passa por New-DiretorioSeguro, que valida os
    # ancestrais ANTES do New-Item.
    return (Join-Path $env:USERPROFILE 'Downloads')
}

function Get-PastaLogPadrao {
    <#
      Interativo/Simulação/Auditoria -> Downloads do usuário atual (dinâmico).
      Corporativo -> %ProgramData%\Manutencao-Windows\Logs (persistente, legível
      por RMM e independente do perfil que executou).
    #>
    param($Config)
    if ($LogPath)          { return $LogPath }
    if ($Config.PastaLogs) { return $Config.PastaLogs }
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        return (Join-Path $env:ProgramData 'Manutencao-Windows\Logs')
    }
    return (Get-DownloadsFolder)
}

function Invoke-RetencaoLogs {
    <#
      Remove logs/relatórios antigos da própria pasta de log.
      7.2.0:
        - NUNCA executa em Auditoria ou Simulação (nesses modos apenas relata);
        - valida a pasta e toda a cadeia de ancestrais (nenhum link);
        - não é recursiva;
        - só remove arquivos com o padrão de nome gerado por esta aplicação.
    #>
    param([string]$Pasta, [int]$Dias)
    if ($Dias -le 0 -or -not $Pasta -or -not (Test-Path -LiteralPath $Pasta)) { return }

    # 7.2.2 — a raiz precisa passar por Get-CaminhoNormalizado: GetPathRoot +
    # TrimEnd devolvia "C:" (drive-relative) e a cadeia nunca validava.
    $ancora = try { (Get-CaminhoNormalizado ([IO.Path]::GetPathRoot((Get-CaminhoNormalizado $Pasta)))) } catch { $null }
    if (-not $ancora -or -not (Assert-NoUnsafeReparsePointChain -Caminho $Pasta -Ancora $ancora -Rotulo 'Pasta de logs' -ConfirmarResolucao -Silenciosa)) {
        Write-Log 'Retenção de logs ignorada: cadeia de caminho da pasta de logs não é segura.' 'SKIP' -SemConsole
        return
    }

    $limite = (Get-Date).AddDays(-$Dias)
    $candidatos = @()
    try {
        $candidatos = @(Get-ChildItem -LiteralPath $Pasta -File -Force -ErrorAction Stop |
            Where-Object { $_.Name -match '^Manutencao_Windows_.+\.(log|json)$' -and $_.LastWriteTime -lt $limite })
    } catch { return }

    if ($candidatos.Count -eq 0) { return }

    if ($Script:Estado.Simulacao -or $Script:Estado.ModoEfetivo -in @('Auditoria', 'Simulacao')) {
        Write-Log ("[SIMULAÇÃO] Retenção: {0} log(s)/relatório(s) com mais de {1} dias seriam removidos (nada foi apagado)." -f $candidatos.Count, $Dias) 'SIM' -SemConsole
        return
    }

    $removidos = 0
    foreach ($c in $candidatos) {
        try { Remove-Item -LiteralPath $c.FullName -Force -ErrorAction Stop; $removidos++ } catch { }
    }
    if ($removidos -gt 0) { Write-Log ("Retenção: {0} log(s)/relatório(s) com mais de {1} dias removidos." -f $removidos, $Dias) 'INFO' -SemConsole }
}

$Script:SidsAmplos = @('S-1-1-0', 'S-1-5-11', 'S-1-5-32-545', 'S-1-5-4', 'S-1-5-2')   # Todos, Usuários autenticados, Usuários, INTERATIVO, REDE

function Get-DecisaoPastaControlada {
    <#
      Função PURA (7.4.0). Pasta "controlada" = dono SYSTEM ou Administradores
      E nenhum grupo amplo (Todos, Usuários, Usuários autenticados, INTERATIVO,
      REDE) com direito de gravar, criar, apagar ou mudar permissões.
      Entradas: SID do dono e regras como objetos { Sid; Direitos (int); Tipo }.
    #>
    param([string]$DonoSid, [object[]]$Regras = @())
    $motivos = @()
    if ($DonoSid -notin @('S-1-5-18', 'S-1-5-32-544')) { $motivos += "dono não administrativo ($DonoSid)" }
    # WriteData/CreateFiles 0x2, AppendData/CreateDirectories 0x4, WriteExtendedAttributes 0x10,
    # DeleteSubdirectoriesAndFiles 0x40, WriteAttributes 0x100, Delete 0x10000,
    # ChangePermissions 0x40000, TakeOwnership 0x80000, GENERIC_WRITE/ALL 0x40000000/0x10000000.
    $mascaraEscrita = 0x2 -bor 0x4 -bor 0x10 -bor 0x40 -bor 0x100 -bor 0x10000 -bor 0x40000 -bor 0x80000 -bor 0x40000000 -bor 0x10000000
    foreach ($r in @($Regras)) {
        if ("$($r.Tipo)" -ne 'Allow') { continue }
        if ($Script:SidsAmplos -contains "$($r.Sid)" -and (([int64]$r.Direitos) -band $mascaraEscrita)) {
            $motivos += ('grupo amplo {0} com direito de gravação (0x{1:X})' -f $r.Sid, [int64]$r.Direitos)
        }
    }
    return [pscustomobject]@{ Controlada = ($motivos.Count -eq 0); Motivos = $motivos }
}

function Test-PastaControlada {
    <# Lê dono e ACL (por SID, independente de idioma) e delega a decisão. $null = não verificável. #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    try {
        $acl = Get-Acl -LiteralPath $Caminho -ErrorAction Stop
        $dono = $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
        $regras = @($acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | ForEach-Object {
            [pscustomobject]@{ Sid = $_.IdentityReference.Value; Direitos = [int64]$_.FileSystemRights; Tipo = "$($_.AccessControlType)" } })
        return (Get-DecisaoPastaControlada -DonoSid $dono -Regras $regras)
    } catch {
        return [pscustomobject]@{ Controlada = $null; Motivos = @("ACL não verificável: $($_.Exception.Message)") }
    }
}

function Set-AclPastaControlada {
    <#
      7.4.0 — aplica ACL protegida (sem herança) numa pasta RECÉM-CRIADA pela
      própria ferramenta em %ProgramData%: SYSTEM e Administradores controle
      total, Usuários somente leitura. Só é chamada em processo elevado.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $heranca = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $prop = [System.Security.AccessControl.PropagationFlags]::None
    foreach ($par in @(@('S-1-5-18', 'FullControl'), @('S-1-5-32-544', 'FullControl'), @('S-1-5-32-545', 'ReadAndExecute'))) {
        $sid = New-Object System.Security.Principal.SecurityIdentifier($par[0])
        $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($sid, $par[1], $heranca, $prop, 'Allow')))
    }
    $acl.SetOwner((New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')))
    Set-Acl -LiteralPath $Caminho -AclObject $acl -ErrorAction Stop
}

function Initialize-PastaProgramData {
    <#
      Cria %ProgramData%\Manutencao-Windows\<Subpasta> com validação de cadeia
      (New-DiretorioSeguro). Pastas criadas AGORA por processo elevado recebem
      ACL protegida; pastas preexistentes não são alteradas, só verificadas.
      Retorna o caminho ou $null.
    #>
    param([Parameter(Mandatory = $true)][string]$Subpasta)
    $raiz = Join-Path $env:ProgramData 'Manutencao-Windows'
    $alvo = Join-Path $raiz $Subpasta
    foreach ($p in @($raiz, $alvo)) {
        $existia = Test-Path -LiteralPath $p
        if (-not (New-DiretorioSeguro -Caminho $p -Rotulo 'Pasta da ferramenta em ProgramData')) { return $null }
        if (-not $existia -and (Test-Administrator)) {
            try { Set-AclPastaControlada -Caminho $p; Write-Log "ACL protegida aplicada (SYSTEM/Administradores; Usuários leitura): $p" 'DETAL' -SemConsole }
            catch { Write-Log ("Não foi possível proteger a ACL de {0}: {1}" -f $p, (Get-ErroDescricao $_)) 'AVISO' }
        }
    }
    return $alvo
}

function Start-Logging {
    param($Config, $Ambiente)

    $stamp = $Script:Estado.Inicio.ToString('yyyy-MM-dd_HHmmss')
    $nome  = 'Manutencao_Windows_{0}_{1}.log' -f $stamp, $Script:Estado.RunId

    $candidatos = @((Get-PastaLogPadrao -Config $Config),
                    (Join-Path $env:ProgramData 'Manutencao-Windows\Logs'),
                    $env:TEMP) | Where-Object { $_ } | Select-Object -Unique

    $primeiro = $true
    foreach ($destino in $candidatos) {
        try {
            $dn = Get-CaminhoNormalizado $destino
            if (-not $dn -or (Test-CaminhoCritico $dn)) { $primeiro = $false; continue }
            $folha = Split-Path $dn -Leaf
            if (($Script:PastasPessoais -icontains $folha) -and ($folha -inotin @('Downloads'))) { $primeiro = $false; continue }

            # Ancestrais validados ANTES de criar (item 10). A pasta padrão em
            # ProgramData é criada com ACL protegida quando o processo é elevado.
            $pdLogs = Get-CaminhoNormalizado (Join-Path $env:ProgramData 'Manutencao-Windows\Logs')
            if ($pdLogs -and ($dn -ieq $pdLogs)) {
                if (-not (Initialize-PastaProgramData -Subpasta 'Logs')) { $primeiro = $false; continue }
            } elseif (-not (New-DiretorioSeguro -Caminho $dn -Rotulo 'Pasta de logs')) { $primeiro = $false; continue }

            $arquivo = Join-Path $dn $nome
            New-Item -ItemType File -Path $arquivo -Force -ErrorAction Stop | Out-Null
            $Script:Estado.LogFile = $arquivo
            $Script:Estado.PastaLogEfetiva = $dn
            break
        } catch { $primeiro = $false; continue }
        finally { }
    }

    # 7.2.1 — -LogPath explícito em Corporativo é contrato, não sugestão: se o
    # caminho pedido não pôde ser usado, o administrador precisa saber, em vez
    # de o log aparecer silenciosamente em outro lugar.
    if ($LogPath -and $Script:Estado.ModoEfetivo -eq 'Corporativo') {
        $pedido = Get-CaminhoNormalizado $LogPath
        if (-not $Script:Estado.PastaLogEfetiva -or ($Script:Estado.PastaLogEfetiva -ine $pedido)) {
            Write-Host ("  [ERRO] -LogPath '{0}' não pôde ser usado com segurança e o modo Corporativo não troca de destino silenciosamente." -f $LogPath) -ForegroundColor Red
            $Script:Estado.LogIndisponivel = $true
        }
    }

    if (-not $Script:Estado.LogFile -and $Script:Estado.ModoEfetivo -eq 'Corporativo') {
        # Fail-closed: sem log não há auditoria, e sem auditoria não se opera.
        Write-Host '  [ERRO] Não foi possível criar o log em nenhum destino seguro. Execução abortada (modo Corporativo).' -ForegroundColor Red
        $Script:Estado.LogIndisponivel = $true
    }

    # 7.4.0 — local controlado: registra se a pasta do log está sob controle
    # administrativo. Interativo usa Downloads do próprio operador (documentado);
    # no Corporativo, pasta gravável por usuários comuns vira AVISO e evidência.
    $controle = $null
    if ($Script:Estado.PastaLogEfetiva) {
        $controle = Test-PastaControlada -Caminho $Script:Estado.PastaLogEfetiva
        $Script:Estado.PastaLogControlada = $controle.Controlada
    }

    $cab = @(
        '=============================================================================='
        (' {0} v{1} — RELATÓRIO DE EXECUÇÃO' -f $Script:AppNome, $Script:Versao)
        '=============================================================================='
        (' RunId ..............: {0}' -f $Script:Estado.RunId)
        (' Versão .............: {0}' -f $Script:Versao)
        (' Início .............: {0}' -f $Script:Estado.Inicio.ToString('dd/MM/yyyy HH:mm:ss'))
        (' Modo ...............: {0}{1}' -f $Script:Estado.ModoEfetivo, $(if ($Script:Estado.Simulacao) { ' + SIMULAÇÃO (nada será alterado)' } else { '' }))
        (' Interface ..........: {0}' -f $Interface)
        (' Computador .........: {0}' -f $Ambiente.Computador)
        (' Contexto execução ..: {0}' -f $(if ("$($Ambiente.ContaExecucao)") { $Ambiente.ContaExecucao } else { 'não identificado (token do processo indisponível)' }))
        (' SID do contexto ....: {0}' -f $Ambiente.UsuarioSID)
        (' Windows ............: {0}' -f $Ambiente.SO)
        (' Versão do SO .......: {0} (build {1}) — {2}' -f $Ambiente.Versao, $Ambiente.Build, $Ambiente.Arquitetura)
        (' Geração ............: {0}' -f $Ambiente.Geracao)
        (' Ingresso ...........: {0}' -f $Ambiente.TipoIngresso)
        (' Papel da máquina ...: {0}' -f $Ambiente.PapelMaquinaTexto)
        (' Ambiente provável ..: {0}' -f $Ambiente.PerfilAmbiente)
        (' PowerShell .........: {0} ({1})' -f $Ambiente.PSVersao, $Ambiente.PSEdicao)
        (' Privilégios ........: {0}' -f $(if ($Ambiente.Administrador) { 'Administrador (elevado)' } else { 'Padrão — SEM elevação' }))
        (' Sessões ativas .....: {0}' -f $Ambiente.SessoesResumo)
        (' Configuração .......: {0}' -f $Script:Estado.ConfigOrigem)
        (' Config degradada ...: {0}' -f $Script:Estado.ConfigDegradada)
        (' Destrutivo travado .: {0}' -f $Script:Estado.DestrutivoBloqueado)
        (' Dias de inatividade : {0}' -f $Config.DiasInatividade)
        (' Exclusão de contas .: {0}' -f $(if (-not $Config.ExcluirContasLocais) { 'BLOQUEADA (trava global ExcluirContasLocais=false — vale para TODAS as políticas)' }
                                           elseif ($Config.ExcluirInativos365SemBackup) { 'DESTRAVADA: seleção assistida E política automática >365 dias sem backup' }
                                           else { 'DESTRAVADA somente para seleção assistida (política automática desligada)' }))
        (' Log ................: {0}' -f $Script:Estado.LogFile)
        (' Pasta controlada ...: {0}' -f $(if ($null -eq $Script:Estado.PastaLogControlada) { 'não verificada' }
                                           elseif ($Script:Estado.PastaLogControlada) { 'SIM (dono administrativo, sem gravação por grupos amplos)' }
                                           else { 'NÃO — ' + (@($controle.Motivos) -join '; ') }))
        '=============================================================================='
        ' Privacidade: registra caminhos, operações, status, tamanhos, SIDs e erros.'
        ' Não registra senhas, cookies, tokens, histórico ou conteúdo de arquivos.'
        '=============================================================================='
    )
    if ($Script:Estado.LogFile) {
        # 1) cabeçalho grava com Set-Content...
        try { Set-Content -LiteralPath $Script:Estado.LogFile -Value ($cab -join "`r`n") -Encoding UTF8 -ErrorAction Stop } catch { }
        # 2) ...e SÓ ENTÃO a retenção roda, para que suas mensagens (que usam
        #    Add-Content) não sejam sobrescritas pelo cabeçalho.
        if ($Script:Estado.PastaLogEfetiva) {
            Invoke-RetencaoLogs -Pasta $Script:Estado.PastaLogEfetiva -Dias $Config.RetencaoLogsDias
        }
        if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -and $Script:Estado.PastaLogControlada -ne $true) {
            Write-Log ('Pasta de log NÃO controlada (usuários comuns podem gravar ou o dono não é administrativo): {0}. Ajuste a ACL ou use -LogPath para uma pasta protegida.' -f $Script:Estado.PastaLogEfetiva) 'AVISO' -SemConsole
        }
    }
}

function Get-CorParaFundo {
    <#
      PURA (rc3): ajusta uma cor de texto ao FUNDO do console. Só age em fundo
      CLARO (luminância relativa > 0,4 na paleta Campbell, padrão do conhost:
      White, Gray, Yellow, Cyan, Green). Regra (WCAG 2.x, texto normal):
      a cor final precisa de 4,5:1 contra o fundo — mantém a cor se já
      atinge; senão tenta a variante escura (Green->DarkGreen, Red->DarkRed...;
      para Cyan, também DarkBlue); senão usa a cor PADRÃO do tema ('Padrao' =
      sem -ForegroundColor). Ex.: Yellow sobre White (1,03:1) -> 'Padrao';
      Red sobre White (3,44:1) -> DarkRed (5,42:1); Cyan -> DarkBlue (7,33:1).
      Fundo escuro: nada muda. O estado continua no marcador textual ([OK],
      [AVISO], [FALHA]...): a cor só reforça.
      Limites: calculado com a paleta Campbell (paleta personalizada pode
      diferir); no Windows Terminal o fundo do esquema não é exposto ao
      console (o índice de fundo continua Black) e vale a paleta do terminal.
    #>
    param([string]$Cor, [string]$Fundo)
    if (-not $Cor -or $Cor -eq 'Padrao') { return $Cor }
    # paleta Campbell (RGB)
    $pal = @{ Black = @(12, 12, 12); DarkBlue = @(0, 55, 218); DarkGreen = @(19, 161, 14); DarkCyan = @(58, 150, 221); DarkRed = @(197, 15, 31); DarkMagenta = @(136, 23, 152); DarkYellow = @(193, 156, 0); Gray = @(204, 204, 204)
              DarkGray = @(118, 118, 118); Blue = @(59, 120, 255); Green = @(22, 198, 12); Cyan = @(97, 214, 214); Red = @(231, 72, 86); Magenta = @(180, 0, 158); Yellow = @(249, 241, 165); White = @(242, 242, 242) }
    if (-not $Fundo -or -not $pal.ContainsKey($Fundo) -or -not $pal.ContainsKey($Cor)) { return $Cor }
    $lum = { param($rgb) $v = foreach ($x in $rgb) { $c = $x / 255.0; if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }
             0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
    $lf = & $lum $pal[$Fundo]
    if ($lf -le 0.4) { return $Cor }
    $escura = @{ Green = @('DarkGreen'); Yellow = @('DarkYellow'); Red = @('DarkRed'); Cyan = @('DarkCyan', 'DarkBlue'); DarkCyan = @('DarkBlue')
                 Blue = @('DarkBlue'); Magenta = @('DarkMagenta'); White = @('Gray', 'DarkGray'); Gray = @('DarkGray') }
    $candidatas = @($Cor) + @($(if ($escura.ContainsKey($Cor)) { $escura[$Cor] }))
    foreach ($k in $candidatas) {
        $lc = & $lum $pal[$k]
        if ((([Math]::Max($lc, $lf) + 0.05) / ([Math]::Min($lc, $lf) + 0.05)) -ge 4.5) { return $k }
    }
    return 'Padrao'
}

function Get-FundoConsole {
    <# Cor de fundo atual do console ('' quando não há console: saída redirecionada, ISE, serviço). #>
    try { return "$($Host.UI.RawUI.BackgroundColor)" } catch { return '' }
}

# 7.5 — paletas CONHECIDAS (RGB por nome de cor do console) usadas para validar
# o contraste nos modos Claro/Escuro. Nomes do Windows Terminal mapeados para os
# do console: black->Black, red->DarkRed, green->DarkGreen, yellow->DarkYellow,
# blue->DarkBlue, purple->DarkMagenta, cyan->DarkCyan, white->Gray,
# brightBlack->DarkGray, bright*->Red/Green/Yellow/Blue/Magenta/Cyan/White.
$Script:PaletasConhecidas = @{
    Campbell = @{ Tipo = 'Escuro'; Fundo = @(12, 12, 12); Cores = @{ Black = @(12, 12, 12); DarkBlue = @(0, 55, 218); DarkGreen = @(19, 161, 14); DarkCyan = @(58, 150, 221); DarkRed = @(197, 15, 31); DarkMagenta = @(136, 23, 152); DarkYellow = @(193, 156, 0); Gray = @(204, 204, 204)
                                                           DarkGray = @(118, 118, 118); Blue = @(59, 120, 255); Green = @(22, 198, 12); Cyan = @(97, 214, 214); Red = @(231, 72, 86); Magenta = @(180, 0, 158); Yellow = @(249, 241, 165); White = @(242, 242, 242) } }
    CampbellPowershell = @{ Tipo = 'Escuro'; Fundo = @(1, 36, 86); Cores = $null }   # mesma paleta Campbell, fundo azul do PowerShell
    OneHalfDark = @{ Tipo = 'Escuro'; Fundo = @(40, 44, 52); Cores = @{ Black = @(40, 44, 52); DarkRed = @(224, 108, 117); DarkGreen = @(152, 195, 121); DarkYellow = @(229, 192, 123); DarkBlue = @(97, 175, 239); DarkMagenta = @(198, 120, 221); DarkCyan = @(86, 182, 194); Gray = @(220, 223, 228)
                                                              DarkGray = @(90, 99, 116); Red = @(224, 108, 117); Green = @(152, 195, 121); Yellow = @(229, 192, 123); Blue = @(97, 175, 239); Magenta = @(198, 120, 221); Cyan = @(86, 182, 194); White = @(220, 223, 228) } }
    TangoDark = @{ Tipo = 'Escuro'; Fundo = @(0, 0, 0); Cores = @{ Black = @(0, 0, 0); DarkRed = @(204, 0, 0); DarkGreen = @(78, 154, 6); DarkYellow = @(196, 160, 0); DarkBlue = @(52, 101, 164); DarkMagenta = @(117, 80, 123); DarkCyan = @(6, 152, 154); Gray = @(211, 215, 207)
                                                        DarkGray = @(85, 87, 83); Red = @(239, 41, 41); Green = @(138, 226, 52); Yellow = @(252, 233, 79); Blue = @(114, 159, 207); Magenta = @(173, 127, 168); Cyan = @(52, 226, 226); White = @(238, 238, 236) } }
    Vintage = @{ Tipo = 'Escuro'; Fundo = @(0, 0, 0); Cores = @{ Black = @(0, 0, 0); DarkRed = @(128, 0, 0); DarkGreen = @(0, 128, 0); DarkYellow = @(128, 128, 0); DarkBlue = @(0, 0, 128); DarkMagenta = @(128, 0, 128); DarkCyan = @(0, 128, 128); Gray = @(192, 192, 192)
                                                     DarkGray = @(128, 128, 128); Red = @(255, 0, 0); Green = @(0, 255, 0); Yellow = @(255, 255, 0); Blue = @(0, 0, 255); Magenta = @(255, 0, 255); Cyan = @(0, 255, 255); White = @(255, 255, 255) } }
    OneHalfLight = @{ Tipo = 'Claro'; Fundo = @(250, 250, 250); Cores = @{ Black = @(56, 58, 66); DarkRed = @(228, 86, 73); DarkGreen = @(80, 161, 79); DarkYellow = @(193, 131, 1); DarkBlue = @(1, 132, 188); DarkMagenta = @(166, 38, 164); DarkCyan = @(9, 151, 179); Gray = @(250, 250, 250)
                                                               DarkGray = @(79, 82, 93); Red = @(223, 108, 117); Green = @(152, 195, 121); Yellow = @(228, 192, 122); Blue = @(97, 175, 239); Magenta = @(197, 119, 221); Cyan = @(86, 181, 193); White = @(255, 255, 255) } }
    TangoLight = @{ Tipo = 'Claro'; Fundo = @(255, 255, 255); Cores = $null }      # mesma paleta Tango, fundo branco
    CampbellClaro = @{ Tipo = 'Claro'; Fundo = @(242, 242, 242); Cores = $null }   # conhost Campbell com fundo White
}

function Get-RazaoContraste {
    <# PURA (7.5): razão de contraste WCAG 2.x entre duas cores RGB (1:1 a 21:1). #>
    param([int[]]$Rgb1, [int[]]$Rgb2)
    $lum = { param($rgb) $v = foreach ($x in $rgb) { $c = $x / 255.0; if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }
             0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
    $a = & $lum $Rgb1; $b = & $lum $Rgb2
    return (([Math]::Max($a, $b) + 0.05) / ([Math]::Min($a, $b) + 0.05))
}

function Get-MapaCores {
    <#
      PURA (7.5): cor pedida -> cor com contraste >= 4,5:1 (WCAG 1.4.3) ou a cor
      PADRÃO do tema ('Padrao'). Nunca altera o terminal: só escolhe qual cor
      pedir ao Write-Host.
        Auto      com a paleta EFETIVA lida do console (-Paleta e -Fundo): valida
                  contra ela; sem paleta verificável (ex.: Windows Terminal) =>
                  sem cores (a cor padrão do tema; os marcadores textuais
                  indicam o estado);
        Escuro    valida contra TODAS as paletas escuras conhecidas (e a efetiva,
                  se houver);
        Claro     idem com as paletas claras (ex.: One Half Light, #FAFAFA);
        SemCores  nenhuma cor.
      Para cada cor tenta ela mesma e variantes (mais escuras/claras); nenhuma
      passa em todas as paletas-alvo => 'Padrao'.
    #>
    param([ValidateSet('Auto', 'Claro', 'Escuro', 'SemCores')][string]$Modo = 'Auto', [hashtable]$Paleta = $null, [string]$Fundo = '',
          [hashtable]$Paletas = $Script:PaletasConhecidas, [double]$Minimo = 4.5)
    $nomes = @('Black', 'DarkBlue', 'DarkGreen', 'DarkCyan', 'DarkRed', 'DarkMagenta', 'DarkYellow', 'Gray', 'DarkGray', 'Blue', 'Green', 'Cyan', 'Red', 'Magenta', 'Yellow', 'White')
    $variantes = @{ Green = @('DarkGreen'); Yellow = @('DarkYellow'); Red = @('DarkRed'); Cyan = @('DarkCyan', 'DarkBlue'); Blue = @('DarkBlue', 'Cyan'); Magenta = @('DarkMagenta')
                    White = @('Gray', 'DarkGray', 'Black'); Gray = @('White', 'DarkGray', 'Black'); DarkGray = @('Gray', 'Black'); DarkGreen = @('Green'); DarkYellow = @('Yellow'); DarkRed = @('Red')
                    DarkCyan = @('Cyan', 'DarkBlue'); DarkBlue = @('Blue', 'Cyan'); DarkMagenta = @('Magenta'); Black = @('DarkGray', 'Gray') }
    $mapa = @{}
    $sem = { param($Motivo) foreach ($n in $nomes) { $mapa[$n] = 'Padrao' }; [pscustomobject]@{ Modo = $Modo; Efetivo = 'SemCores'; Mapa = $mapa; Motivo = $Motivo; Alvos = @() } }
    if ($Modo -eq 'SemCores') { return (& $sem 'TemaCores=SemCores: nenhuma cor aplicada') }
    $alvos = New-Object System.Collections.ArrayList
    $temReal = ($Paleta -and $Fundo -and $Paleta.ContainsKey($Fundo) -and $Paleta.Count -ge 16)
    if ($temReal) { [void]$alvos.Add([pscustomobject]@{ Nome = 'paleta efetiva do console'; Cores = $Paleta; Fundo = $Paleta[$Fundo] }) }
    if ($Modo -eq 'Auto' -and -not $temReal) { return (& $sem 'paleta do terminal não verificável (ex.: Windows Terminal, saída redirecionada): cor padrão do tema; o estado está nos marcadores textuais — use TemaCores=Claro/Escuro para forçar') }
    if ($Modo -in @('Claro', 'Escuro')) {
        foreach ($k in @($Paletas.Keys | Sort-Object)) {
            $p = $Paletas[$k]
            if ($p.Tipo -ne $Modo) { continue }
            $cores = $p.Cores
            if (-not $cores) { $cores = $(if ($k -like 'Tango*') { $Paletas['TangoDark'].Cores } else { $Paletas['Campbell'].Cores }) }
            [void]$alvos.Add([pscustomobject]@{ Nome = $k; Cores = $cores; Fundo = $p.Fundo })
        }
    }
    foreach ($n in $nomes) {
        $escolha = 'Padrao'
        foreach ($cand in @($n) + @($variantes[$n])) {
            $ok = $true
            foreach ($a in $alvos) {
                $rgb = $a.Cores[$cand]
                if (-not $rgb -or (Get-RazaoContraste -Rgb1 $rgb -Rgb2 $a.Fundo) -lt $Minimo) { $ok = $false; break }
            }
            if ($ok) { $escolha = $cand; break }
        }
        $mapa[$n] = $escolha
    }
    $mot = if ($Modo -eq 'Auto') { 'paleta efetiva do console verificada (fundo {0}); cores com contraste >= {1}:1' -f $Fundo, $Minimo }
           else { 'modo {0}: cores válidas (>= {1}:1) em todas as paletas {2} conhecidas{3}' -f $Modo, $Minimo, $Modo.ToLowerInvariant(), $(if ($temReal) { ' e na efetiva' } else { '' }) }
    return [pscustomobject]@{ Modo = $Modo; Efetivo = $(if ($Modo -eq 'Auto') { 'Paleta' } else { $Modo }); Mapa = $mapa; Motivo = $mot; Alvos = @($alvos | ForEach-Object { $_.Nome }) }
}

function Read-PaletaConsole {
    <#
      EFEITO (LEITURA; 7.5): paleta EFETIVA do console clássico (conhost) via
      GetConsoleScreenBufferInfoEx — só leitura; nunca SetConsole*, nunca muda
      cor, fonte ou Registro. Windows Terminal/VS Code não expõem o esquema ao
      console (a API devolve a tabela interna do ConPTY): => $null.
    #>
    if ($env:WT_SESSION -or $env:TERM_PROGRAM) { return $null }
    try {
        if (-not ('MW75.PaletaConsole' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System; using System.Runtime.InteropServices;
namespace MW75 { public static class PaletaConsole {
  [StructLayout(LayoutKind.Sequential)] public struct COORD { public short X; public short Y; }
  [StructLayout(LayoutKind.Sequential)] public struct SMALL_RECT { public short Left; public short Top; public short Right; public short Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct INFOEX { public int cbSize; public COORD dwSize; public COORD dwCursorPosition; public ushort wAttributes; public SMALL_RECT srWindow; public COORD dwMaximumWindowSize; public ushort wPopupAttributes; [MarshalAs(UnmanagedType.Bool)] public bool bFullscreenSupported; [MarshalAs(UnmanagedType.ByValArray, SizeConst = 16)] public uint[] ColorTable; }
  [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr GetStdHandle(int n);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetConsoleScreenBufferInfoEx(IntPtr h, ref INFOEX i);
  public static uint[] Ler(out int atributos) { INFOEX i = new INFOEX(); i.cbSize = Marshal.SizeOf(typeof(INFOEX)); atributos = -1; if (!GetConsoleScreenBufferInfoEx(GetStdHandle(-11), ref i)) return null; atributos = i.wAttributes; return i.ColorTable; }
} }
'@
        }
        $at = 0
        $tab = [MW75.PaletaConsole]::Ler([ref]$at)
        if (-not $tab -or $tab.Count -ne 16 -or $at -lt 0) { return $null }
        $pal = @{}
        for ($i = 0; $i -lt 16; $i++) { $v = [uint32]$tab[$i]; $pal["$([ConsoleColor]$i)"] = @([int]($v -band 0xFF), [int](($v -shr 8) -band 0xFF), [int](($v -shr 16) -band 0xFF)) }
        return [pscustomobject]@{ Paleta = $pal; Fundo = "$([ConsoleColor](($at -shr 4) -band 0xF))"; Origem = 'conhost (GetConsoleScreenBufferInfoEx, leitura)' }
    } catch { return $null }
}

function Initialize-TemaCores {
    <# 7.5 — mapa de cores da execução (na inicialização e ao trocar o tema em Configurações). NO_COLOR vence. Nunca altera o terminal. #>
    $modo = if ($Script:Config -and $Script:Config.TemaCores) { "$($Script:Config.TemaCores)" } else { 'Auto' }
    if ($env:NO_COLOR) { $modo = 'SemCores' }
    $p = $null
    if ($modo -ne 'SemCores' -and -not $Silencioso) { $p = Read-PaletaConsole }
    $Script:Estado.TemaCores = Get-MapaCores -Modo $modo -Paleta $(if ($p) { $p.Paleta } else { $null }) -Fundo $(if ($p) { $p.Fundo } else { '' })
    Write-Log ('Cores da tela: {0} — {1}' -f $Script:Estado.TemaCores.Efetivo, $Script:Estado.TemaCores.Motivo) 'DETAL' -SemConsole
}

function Write-Host {
    <#
      rc3 — ADAPTADOR DE COR do console. Encaminha tudo para o cmdlet
      Microsoft.PowerShell.Utility\Write-Host; só troca -ForegroundColor pela
      cor legível no fundo atual (Get-CorParaFundo): em fundo claro, a
      variante escura com contraste >= 3:1 ou a cor padrão do tema; em fundo
      escuro nada muda. Cobre todas as telas (painel, confirmações, tabelas,
      relatórios) sem mudar cada chamada. Não altera paleta, Registro nem
      configurações do console.
      NO_COLOR (convenção no-color.org): com a variável de ambiente definida e
      não vazia, NENHUMA cor é aplicada — todo texto sai na cor do tema. Útil
      onde o fundo não é visível ao script (ex.: Windows Terminal com esquema
      claro). O estado continua nos marcadores textuais.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromPipeline = $true)][object]$Object,
        [switch]$NoNewline,
        [object]$Separator,
        [System.ConsoleColor]$ForegroundColor,
        [System.ConsoleColor]$BackgroundColor
    )
    begin { $fundo = Get-FundoConsole; $tema = $Script:Estado.TemaCores }
    process {
        $p = @{}; foreach ($k in $PSBoundParameters.Keys) { $p[$k] = $PSBoundParameters[$k] }
        if ($env:NO_COLOR) { [void]$p.Remove('ForegroundColor'); [void]$p.Remove('BackgroundColor') }
        # 7.5 — mapa validado (Initialize-TemaCores): contraste >= 4,5:1 contra a paleta
        # EFETIVA ou a cor padrão do tema; paleta não verificável => sem cores.
        if ($tema -and $tema.Mapa) {
            if ($tema.Efetivo -eq 'SemCores') { [void]$p.Remove('BackgroundColor') }
            if ($p.ContainsKey('ForegroundColor')) {
                $c = $tema.Mapa["$ForegroundColor"]
                if (-not $c -or $c -eq 'Padrao') { [void]$p.Remove('ForegroundColor') } else { $p['ForegroundColor'] = [System.ConsoleColor]$c }
            }
            Microsoft.PowerShell.Utility\Write-Host @p
            return
        }
        if ($p.ContainsKey('ForegroundColor')) {
            $c = Get-CorParaFundo -Cor "$ForegroundColor" -Fundo $(if ($p.ContainsKey('BackgroundColor')) { "$BackgroundColor" } else { $fundo })
            if (-not $c -or $c -eq 'Padrao') { [void]$p.Remove('ForegroundColor') } else { $p['ForegroundColor'] = [System.ConsoleColor]$c }
        }
        Microsoft.PowerShell.Utility\Write-Host @p
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory = $true)][string]$Mensagem,
        [ValidateSet('DETAL', 'INFO', 'OK', 'AVISO', 'ERRO', 'SKIP', 'SIM')][string]$Nivel = 'INFO',
        [switch]$SemConsole
    )
    $linha = '{0} [{1,-5}] {2}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Nivel, $Mensagem

    if ($Script:Estado.LogFile) {
        $gravar = ($Nivel -ne 'DETAL') -or ($Script:Config -and $Script:Config.DetalharItensNoLog)
        if ($gravar) {
            try {
                Add-Content -LiteralPath $Script:Estado.LogFile -Value $linha -Encoding UTF8 -ErrorAction Stop
                $limiteMB = if ($Script:Config) { $Script:Config.LimiteDetalhamentoLogMB } else { 0 }
                if ($limiteMB -gt 0 -and (($Script:Stats.ArquivosAnalisados % 500) -eq 0)) {
                    $tam = (Get-Item -LiteralPath $Script:Estado.LogFile -ErrorAction SilentlyContinue).Length
                    if ($tam -gt ($limiteMB * 1MB) -and $Script:Config.DetalharItensNoLog) {
                        $Script:Config.DetalharItensNoLog = $false
                        Add-Content -LiteralPath $Script:Estado.LogFile -Encoding UTF8 -ErrorAction SilentlyContinue `
                            -Value '*** Limite de tamanho atingido: detalhamento item a item desativado; totais e erros continuam sendo registrados. ***'
                    }
                }
            } catch { }
        }
    }

    switch ($Nivel) {
        'ERRO'  { $Script:Stats.Erros++;  if ($Script:Mensagens.Erros.Count  -lt 50) { $Script:Mensagens.Erros  += $Mensagem } }
        'AVISO' { $Script:Stats.Avisos++; if ($Script:Mensagens.Avisos.Count -lt 50) { $Script:Mensagens.Avisos += $Mensagem } }
        'SKIP'  { $Script:Stats.OperacoesIgnoradas++ }
    }

    if (-not $SemConsole -and -not $Silencioso -and $Nivel -ne 'DETAL') {
        $cor = switch ($Nivel) {
            'OK'    { 'Green' }  'AVISO' { 'Yellow' } 'ERRO' { 'Red' }
            'SKIP'  { 'DarkGray' } 'SIM' { 'Cyan' }   default { $null }   # rc3: INFO na cor do tema (legível em tema claro)
        }
        if ($cor) { Write-Host ('  [{0}] {1}' -f $Nivel, $Mensagem) -ForegroundColor $cor } else { Write-Host ('  [{0}] {1}' -f $Nivel, $Mensagem) }
    }
}

function Write-Titulo {
    param([string]$Texto)
    $linha = '=' * 74
    if (-not $Silencioso) {
        Write-Host ''
        Write-Host "  $linha" -ForegroundColor Cyan
        Write-Host "   $Texto"  -ForegroundColor Cyan
        Write-Host "  $linha" -ForegroundColor Cyan
    }
    if ($Script:Estado.LogFile) {
        try { Add-Content -LiteralPath $Script:Estado.LogFile -Value ("`r`n$linha`r`n  $Texto`r`n$linha") -Encoding UTF8 -ErrorAction Stop } catch { }
    }
}

function Set-StatusModulo {
    <#
      Contrato de estado por módulo (7.3.0). O status textual antigo continua em
      $Script:Modulos (compatibilidade); o registro estruturado ganhou:
        RunId, Solicitado, OrigemDaSolicitacao, Tentado, Realizado, Simulado,
        Executado, Status, Resultado, Motivo, Inicio, Fim, DuracaoSegundos,
        CodigoNativo, Evidencias e contadores.

      Semântica:
        Executado  = houve execução REAL (simulação NÃO conta — antes contava).
        Realizado  = pós-condição confirmada (ações) / consulta concluída
                     (verificações). Tentativa, falha, simulação, bloqueio e
                     agendamento NÃO são realização.
        Resultado  = achado da verificação (ex.: 'Conforme', 'SecureBootDesativado'),
                     independente de a consulta ter sido realizada.
      Módulos legados que não informam -Realizado usam Realizado = (CONCLUÍDO).
    #>
    param(
        [string]$Nome,
        [ValidateSet('CONCLUÍDO', 'PARCIAL', 'IGNORADO', 'FALHOU', 'SIMULADO', 'NÃO EXECUTADO', 'BLOQUEADO',
                     'EM EXECUÇÃO', 'NÃO APLICÁVEL', 'PENDENTE REINICIALIZAÇÃO')][string]$Status,
        [string]$Motivo = '',
        [int]$ItensProcessados = 0,
        [int]$ItensIgnorados = 0,
        [double]$BytesLiberados = 0,
        [object]$Realizado = $null,
        [string]$Resultado = '',
        [object]$CodigoNativo = $null,
        [string[]]$Evidencias = @(),
        [object]$Inicio = $null,
        [object]$Fim = $null,
        [double]$DuracaoSegundos = 0,
        [object]$Tentado = $null
    )
    $Script:Modulos[$Nome] = $Status      # compatível com v7.2.x e anteriores

    $origem = $null
    if ($Script:Estado.ModulosSolicitados -and $Script:Estado.ModulosSolicitados.Contains($Nome)) {
        $origem = $Script:Estado.ModulosSolicitados[$Nome]
    }
    if (-not $origem) {
        foreach ($t in @($Script:Estado.TarefasSolicitadas)) {
            if ($t -and ((Get-ModulosDaTarefa -Tarefa $t) -contains $Nome)) { $origem = 'Corporativo'; break }
        }
    }

    $simulado  = ($Status -eq 'SIMULADO')
    $executado = ($Status -in @('CONCLUÍDO', 'PARCIAL', 'PENDENTE REINICIALIZAÇÃO', 'FALHOU')) -and -not $simulado
    $tentadoEf = if ($null -ne $Tentado) { [bool]$Tentado } else { $executado -or ($Status -eq 'EM EXECUÇÃO') }
    $realEf    = if ($null -ne $Realizado) { [bool]$Realizado -and -not $simulado } else { ($Status -eq 'CONCLUÍDO') }

    $Script:ModulosDetalhe[$Nome] = [ordered]@{
        Modulo              = $Nome
        RunId               = $Script:Estado.RunId
        Solicitado          = [bool]$origem
        OrigemDaSolicitacao = $origem
        Tentado             = $tentadoEf
        Executado           = $executado
        Realizado           = $realEf
        Simulado            = $simulado
        Status              = $Status
        Resultado           = $Resultado
        Motivo              = $Motivo
        Inicio              = $(if ($Inicio) { ([datetime]$Inicio).ToString('o') } else { $null })
        Fim                 = $(if ($Fim) { ([datetime]$Fim).ToString('o') } else { $null })
        DuracaoSegundos     = [Math]::Round($DuracaoSegundos, 1)
        CodigoNativo        = $CodigoNativo
        Evidencias          = @($Evidencias)
        ItensProcessados    = $ItensProcessados
        ItensIgnorados      = $ItensIgnorados
        BytesLiberados      = [long]$BytesLiberados
    }
}

function Register-Solicitacao {
    <#
      Registra que módulos foram EXPLICITAMENTE pedidos, de qualquer origem
      (Menu, Preparacao, Corporativo). Antes só o corporativo alimentava a
      agregação e um módulo interativo PARCIAL podia terminar como sucesso.
    #>
    param([string[]]$Tarefas = @(), [string[]]$Modulos = @(), [string]$Origem = 'Menu')
    if (-not $Script:Estado.ModulosSolicitados) { $Script:Estado.ModulosSolicitados = [ordered]@{} }
    foreach ($t in $Tarefas) { foreach ($m in (Get-ModulosDaTarefa -Tarefa $t)) { if (-not $Script:Estado.ModulosSolicitados.Contains($m)) { $Script:Estado.ModulosSolicitados[$m] = $Origem } } }
    foreach ($m in $Modulos) { if (-not $Script:Estado.ModulosSolicitados.Contains($m)) { $Script:Estado.ModulosSolicitados[$m] = $Origem } }
}

function Resolve-ExecutavelSistema {
    <#
      Caminho confiável de um executável do Windows (System32 real, também em
      processo de 32 bits via Sysnative). Nunca depende de PATH ou do diretório
      de trabalho.
    #>
    param([Parameter(Mandatory = $true)][string]$Nome)
    if ([IO.Path]::IsPathRooted($Nome) -and (Test-Path -LiteralPath $Nome)) { return $Nome }
    $base = $env:SystemRoot
    if (-not $base) { return $null }
    foreach ($dir in @((Join-Path $base 'Sysnative'), (Join-Path $base 'System32'))) {
        $c = Join-Path $dir $Nome
        if (Test-Path -LiteralPath $c) { return $c }
    }
    return $null
}

function Read-SaidaNativa {
    <# Lê arquivo de saída redirecionada, detectando UTF-16 (o SFC escreve assim). #>
    param([string]$Caminho)
    if (-not $Caminho -or -not (Test-Path -LiteralPath $Caminho)) { return '' }
    try {
        $b = [IO.File]::ReadAllBytes($Caminho)
        if ($b.Length -eq 0) { return '' }
        $nulos = @($b | Where-Object { $_ -eq 0 }).Count
        if ($nulos -gt ($b.Length / 4)) { return [Text.Encoding]::Unicode.GetString($b) }
        return [Text.Encoding]::Default.GetString($b)
    } catch { return '' }
}

function Invoke-OperacaoLonga {
    <#
      Executa operação de servicing longa (DISM/SFC/CHKDSK):
        - executável resolvido de System32, argumentos estruturados (sem
          Invoke-Expression);
        - andamento registrado periodicamente — nada de parecer travado;
        - SEM timeout: servicing nunca é encerrado à força;
        - separa erro de inicialização de código de retorno do processo;
        - duração medida por Stopwatch (imune a ajuste de relógio).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Arquivo,
        [string[]]$Argumentos = @(),
        [string]$Rotulo = $Arquivo,
        [int]$IntervaloProgressoSeg = 30
    )
    $exe = Resolve-ExecutavelSistema -Nome $Arquivo
    $res = [ordered]@{
        Arquivo = $exe; Argumentos = ($Argumentos -join ' '); Codigo = $null
        Saida = ''; Linhas = @(); ErroInicializacao = $null
        Inicio = (Get-Date); Fim = $null; DuracaoSegundos = 0.0
    }
    if (-not $exe) { $res.ErroInicializacao = "executável não encontrado em System32: $Arquivo"; return [pscustomobject]$res }

    $out = [IO.Path]::GetTempFileName()
    $err = [IO.Path]::GetTempFileName()
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $linha = ($Argumentos | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
        Write-Log ("{0}: iniciando {1} {2}" -f $Rotulo, $exe, $linha) 'INFO'
        $p = Start-Process -FilePath $exe -ArgumentList $linha -NoNewWindow -PassThru `
                           -RedirectStandardOutput $out -RedirectStandardError $err -ErrorAction Stop
        $null = $p.Handle   # necessário no Windows PowerShell 5.1 para ExitCode confiável
        while (-not $p.WaitForExit([Math]::Max(5, $IntervaloProgressoSeg) * 1000)) {
            Write-Log ("{0}: em andamento há {1:N0}s — sem limite de tempo (servicing não é interrompido)." -f $Rotulo, $sw.Elapsed.TotalSeconds) 'INFO'
            if (-not $Silencioso) { Write-Progress -Activity $Rotulo -Status ("em andamento há {0:N0}s" -f $sw.Elapsed.TotalSeconds) }
        }
        $p.WaitForExit()
        $res.Codigo = $p.ExitCode
    } catch {
        $res.ErroInicializacao = $_.Exception.Message
    } finally {
        $sw.Stop()
        $res.Fim = Get-Date
        $res.DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        if (-not $Silencioso) { Write-Progress -Activity $Rotulo -Completed }
        $txt = (Read-SaidaNativa $out) + [Environment]::NewLine + (Read-SaidaNativa $err)
        $res.Saida = $txt.Trim()
        $res.Linhas = @($txt -split "`r?`n" | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
        foreach ($t in @($out, $err)) { try { Remove-Item -LiteralPath $t -Force -ErrorAction Stop } catch { } }
    }
    Write-Log ("{0}: fim — código {1}, {2:N1}s{3}" -f $Rotulo, $res.Codigo, $res.DuracaoSegundos,
               $(if ($res.ErroInicializacao) { " | erro de inicialização: $($res.ErroInicializacao)" } else { '' })) 'INFO'
    return [pscustomobject]$res
}

$Script:MutexManutencao = $null

function Enter-BloqueioManutencao {
    <#
      Impede duas instâncias concorrentes de manutenção MUTANTE (servicing,
      exclusão de perfis, certificados). Mutex nomeado global; se outra
      instância o detém, as operações mutantes são recusadas nesta execução.
    #>
    if ($Script:MutexManutencao) { return $true }
    try {
        $m = New-Object System.Threading.Mutex($false, 'Global\ManutencaoWindowsUnificada')
        $obtido = $false
        try { $obtido = $m.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $obtido = $true }
        if (-not $obtido) { $m.Dispose(); Write-Log 'Outra instância de manutenção está em execução — operações mutantes recusadas.' 'AVISO'; return $false }
        $Script:MutexManutencao = $m
        return $true
    } catch {
        Write-Log ('Não foi possível criar a trava de instância única: {0}. Operações mutantes recusadas.' -f (Get-ErroDescricao $_)) 'AVISO'
        return $false
    }
}

function Exit-BloqueioManutencao {
    if ($Script:MutexManutencao) {
        try { $Script:MutexManutencao.ReleaseMutex() } catch { }
        try { $Script:MutexManutencao.Dispose() } catch { }
        $Script:MutexManutencao = $null
    }
}


function Get-ErroDescricao {
    param($Registro)
    $tipo = $Registro.Exception.GetType().Name
    switch -Regex ($tipo) {
        'UnauthorizedAccessException' { $Script:Stats.PermissoesNegadas++; return 'permissão negada' }
        'SecurityException'           { $Script:Stats.PermissoesNegadas++; return 'acesso negado pela segurança do sistema' }
        'IOException'                 { return 'arquivo em uso ou bloqueado' }
        'FileNotFoundException'       { return 'arquivo inexistente' }
        'DirectoryNotFoundException'  { return 'diretório inexistente' }
        'PathTooLongException'        { return 'caminho excede o limite do sistema' }
        'ItemNotFoundException'       { return 'item inexistente' }
        default                       { return ('{0}: {1}' -f $tipo, $Registro.Exception.Message) }
    }
}

function Format-Bytes {
    param([double]$Bytes)
    $s = ''
    if ($Bytes -lt 0) { $s = '-'; $Bytes = [Math]::Abs($Bytes) }
    if     ($Bytes -ge 1TB) { return ('{0}{1:N2} TB' -f $s, ($Bytes / 1TB)) }
    elseif ($Bytes -ge 1GB) { return ('{0}{1:N2} GB' -f $s, ($Bytes / 1GB)) }
    elseif ($Bytes -ge 1MB) { return ('{0}{1:N2} MB' -f $s, ($Bytes / 1MB)) }
    elseif ($Bytes -ge 1KB) { return ('{0}{1:N2} KB' -f $s, ($Bytes / 1KB)) }
    else                    { return ('{0}{1:N0} bytes' -f $s, $Bytes) }
}

function Invoke-NativeCommand {
    <#
      Comandos nativos CURTOS. 7.3.0: executável resolvido de System32 quando
      for um nome simples, início/fim/duração (Stopwatch), erro de
      inicialização separado do código de retorno.
      'Sucesso' é mantido por compatibilidade e significa apenas "retorno 0";
      a interpretação semântica é de cada módulo.
    #>
    param([Parameter(Mandatory = $true)][string]$Arquivo, [string[]]$Argumentos = @())
    $anterior = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $exe = $Arquivo
    if (-not [IO.Path]::IsPathRooted($Arquivo)) {
        $r = Resolve-ExecutavelSistema -Nome $Arquivo
        if ($r) { $exe = $r }
    }
    $inicio = Get-Date
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # 7.4.0 — ferramentas nativas (w32tm, net, query, chkdsk) escrevem na página
    # de código OEM (850 em pt-BR). Com [Console]::OutputEncoding em UTF-8 os
    # acentos viravam "�" e regex localizadas deixavam de casar. A decodificação
    # usa a página OEM durante a chamada e restaura a codificação depois.
    $encAnterior = $null
    try {
        $encAnterior = [Console]::OutputEncoding
        $oem = [Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage
        if ($oem -and $oem -ne $encAnterior.CodePage) { [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($oem) }
    } catch { }
    try {
        $saida = & $exe @Argumentos 2>&1
        $codigo = $LASTEXITCODE
        return [pscustomobject]@{
            Codigo = $codigo; CodigoBruto = $codigo
            Saida  = (@($saida) | ForEach-Object { "$_" }) -join "`n"
            Linhas = @($saida | ForEach-Object { "$_" })
            Sucesso = ($codigo -eq 0)
            ErroInicializacao = $null
            Arquivo = $exe; Inicio = $inicio; Fim = (Get-Date); DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 2)
        }
    } catch {
        return [pscustomobject]@{
            Codigo = -1; CodigoBruto = $null; Saida = $_.Exception.Message; Linhas = @(); Sucesso = $false
            ErroInicializacao = $_.Exception.Message
            Arquivo = $exe; Inicio = $inicio; Fim = (Get-Date); DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 2)
        }
    } finally {
        $sw.Stop(); $ErrorActionPreference = $anterior
        if ($encAnterior) { try { [Console]::OutputEncoding = $encAnterior } catch { } }
    }
}

function Test-ComandoDisponivel {
    <# 7.4.0 — ponto único (simulável) para "o cmdlet existe nesta edição?". #>
    param([Parameter(Mandatory = $true)][string]$Nome)
    return [bool](Get-Command -Name $Nome -ErrorAction SilentlyContinue)
}

function Get-SegundosMonotonicos {
    <# Segundos desde o início do processo (Stopwatch) — idade de evidências. #>
    return $Script:RelogioMonotonico.Elapsed.TotalSeconds
}

function Remove-VinculoSeguro {
    <#
      7.4.0 — remove SÓ o vínculo (junction/symlink), nunca o destino. Era uma
      chamada .NET direta dentro dos motores; ficou isolada para ser auditável e
      para a sandbox de testes poder interceptá-la.
    #>
    param([Parameter(Mandatory = $true)]$Item)
    if ($Item.PSIsContainer) { [IO.Directory]::Delete($Item.FullName, $false) } else { [IO.File]::Delete($Item.FullName) }
}

# =============================================================================
#  SEÇÃO 4 — AMBIENTE, PRIVILÉGIOS E ELEVAÇÃO
# =============================================================================

function Test-Administrator {
    <# Token real do processo — nunca deduz privilégio pelo nome da conta. #>
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Get-SessionIdProcessoAtual {
    <#
      rc4 — sessão (Terminal Services) À QUAL ESTE PROCESSO PERTENCE. Não lista
      sessões nem escolhe a "física": a identidade da sessão é sempre a do
      processo. $null quando não for possível determinar.
    #>
    try { return [int][Diagnostics.Process]::GetCurrentProcess().SessionId } catch { return $null }
}

function Read-SessaoWts {
    <#
      rc4 — consulta WTS (WTSQuerySessionInformationW, servidor local) SÓ da
      sessão indicada: usuário, domínio/autoridade, estação, estado de conexão
      e protocolo do cliente. Os buffers nativos são liberados com
      WTSFreeMemory em "finally" dentro do tipo auxiliar. Erro de consulta é
      devolvido em Erro (código Win32) — nunca se inventa identidade.
      Referência: learn.microsoft.com/windows/win32/api/wtsapi32/nf-wtsapi32-wtsquerysessioninformationw
    #>
    param([Parameter(Mandatory = $true)][int]$SessionId)
    try {
        if (-not ('MwWtsSessao' -as [type])) {
            Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class MwWtsSessao {
    [DllImport("wtsapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool WTSQuerySessionInformationW(IntPtr hServer, int sessionId, int infoClass, out IntPtr buffer, out int bytes);
    [DllImport("wtsapi32.dll")] static extern void WTSFreeMemory(IntPtr memory);
    public static string Texto(int sessionId, int infoClass, out int erro) {
        IntPtr buf = IntPtr.Zero; int bytes; erro = 0;
        try {
            if (!WTSQuerySessionInformationW(IntPtr.Zero, sessionId, infoClass, out buf, out bytes)) { erro = Marshal.GetLastWin32Error(); return null; }
            return buf == IntPtr.Zero ? null : Marshal.PtrToStringUni(buf);
        } finally { if (buf != IntPtr.Zero) WTSFreeMemory(buf); }
    }
    public static int Inteiro(int sessionId, int infoClass, int tamanho, out int erro) {
        IntPtr buf = IntPtr.Zero; int bytes; erro = 0;
        try {
            if (!WTSQuerySessionInformationW(IntPtr.Zero, sessionId, infoClass, out buf, out bytes)) { erro = Marshal.GetLastWin32Error(); return -1; }
            if (buf == IntPtr.Zero || bytes < tamanho) { erro = -1; return -1; }
            return tamanho == 2 ? (int)(ushort)Marshal.ReadInt16(buf) : Marshal.ReadInt32(buf);
        } finally { if (buf != IntPtr.Zero) WTSFreeMemory(buf); }
    }
}
'@ -ErrorAction Stop
        }
        # WTS_INFO_CLASS: WTSUserName=5, WTSWinStationName=6, WTSDomainName=7, WTSConnectState=8, WTSClientProtocolType=16
        $e1 = 0; $e2 = 0; $e3 = 0; $e4 = 0; $e5 = 0
        $usuario = [MwWtsSessao]::Texto($SessionId, 5, [ref]$e1)
        $dominio = [MwWtsSessao]::Texto($SessionId, 7, [ref]$e2)
        $estacao = [MwWtsSessao]::Texto($SessionId, 6, [ref]$e3)
        $estado  = [MwWtsSessao]::Inteiro($SessionId, 8, 4, [ref]$e4)
        $proto   = [MwWtsSessao]::Inteiro($SessionId, 16, 2, [ref]$e5)
        $erro = if ($e1 -ne 0) { 'WTSUserName: erro {0}' -f $e1 } elseif ($e2 -ne 0) { 'WTSDomainName: erro {0}' -f $e2 } else { $null }
        return [pscustomobject]@{ SessionId = $SessionId; Usuario = $usuario; Dominio = $dominio; Estacao = $estacao
                                  EstadoConexao = $(if ($e4 -eq 0) { $estado } else { $null }); Protocolo = $(if ($e5 -eq 0) { $proto } else { $null }); Erro = $erro }
    } catch {
        return [pscustomobject]@{ SessionId = $SessionId; Usuario = $null; Dominio = $null; Estacao = $null; EstadoConexao = $null; Protocolo = $null; Erro = ('consulta WTS indisponível: {0}' -f $_.Exception.Message) }
    }
}

function Read-IdentidadeTokenAtual {
    <#
      rc4 — identidade de EXECUÇÃO: o token efetivo (WindowsIdentity). Se a
      thread estiver representando outra conta (impersonação), o token da
      thread é o efetivo e Representacao = $true. É a mesma fonte usada nas
      autorizações ($Script:Ambiente.UsuarioSID); a exibição nunca a substitui.
    #>
    $id = $null; $imp = $null
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        $imp = [Security.Principal.WindowsIdentity]::GetCurrent($true)
        return [pscustomobject]@{ Conta = $id.Name; Sid = $(if ($id.User) { $id.User.Value } else { $null }); EhSistema = [bool]$id.IsSystem
                                  Representacao = ($null -ne $imp); Erro = $null }
    } catch {
        return [pscustomobject]@{ Conta = $null; Sid = $null; EhSistema = $false; Representacao = $false; Erro = $_.Exception.Message }
    } finally {
        if ($imp) { $imp.Dispose() }
        if ($id) { $id.Dispose() }
    }
}

function Update-IdentidadeSessao {
    <#
      rc4 — coleta EXPLÍCITA da identidade (início da execução interativa e
      opção 7). O resultado substitui o anterior por inteiro (nunca mistura
      dados de coletas ou sessões diferentes) e fica em cache em
      $Script:Estado.Identidade: redesenhar a tela não consulta nada.
      Somente exibição: autorizações continuam no token/SID.
    #>
    $sid = Get-SessionIdProcessoAtual
    $wts = if ($null -ne $sid -and $sid -gt 0) { Read-SessaoWts -SessionId $sid } else { $null }
    $tok = Read-IdentidadeTokenAtual
    $Script:Estado.Identidade = ConvertTo-IdentidadeSessao -SessionId $sid -Wts $wts -Token $tok -ColetadaEmSeg (Get-SegundosMonotonicos) -ColetadaEmUtc ([DateTime]::UtcNow)
    return $Script:Estado.Identidade
}

function Get-InventarioSessoes {
    <#
      7.4.0 — inventário de sessões com COMPLETUDE explícita. Antes, falha ou
      ausência do query.exe (inexistente nas edições Home) resultava em lista
      vazia, lida como "nenhuma sessão".
        Fonte primária : Win32_LogonSession (tipos 2, 10, 11, 12, 13) associada
                         a Win32_Account (SID) — independe de idioma;
        Fonte auxiliar : query.exe user (quando existir), só acrescenta.
      Completo = a fonte primária foi consultada e TODA sessão teve a conta
      resolvida. Incompleto nunca equivale a ausência de sessão.
    #>
    $sessoes = @(); $completo = $true; $falhas = @()
    try {
        $ls = @(Get-CimInstance -ClassName Win32_LogonSession -Filter 'LogonType=2 OR LogonType=10 OR LogonType=11 OR LogonType=12 OR LogonType=13' -ErrorAction Stop)
        foreach ($s in $ls) {
            try {
                $contas = @(Get-CimAssociatedInstance -InputObject $s -ResultClassName Win32_Account -ErrorAction Stop)
                if ($contas.Count -eq 0) { $completo = $false; $falhas += "sessão $($s.LogonId) sem conta associada"; continue }
                foreach ($c in $contas) {
                    if (-not $c.SID) { $completo = $false; $falhas += "sessão $($s.LogonId): conta sem SID"; continue }
                    $sessoes += [pscustomobject]@{ Usuario = $c.Name; SID = $c.SID; Sessao = "LogonId $($s.LogonId)"; Estado = "LogonType $($s.LogonType)"; Fonte = 'CIM' }
                }
            } catch { $completo = $false; $falhas += ("sessão {0}: {1}" -f $s.LogonId, (Get-ErroDescricao $_)) }
        }
    } catch { $completo = $false; $falhas += ('Win32_LogonSession: {0}' -f (Get-ErroDescricao $_)) }

    $aux = @()
    try { $aux = @(Get-SessoesQueryUser) } catch { }
    foreach ($a in $aux) {
        if (-not ($sessoes | Where-Object { $_.SID -and $a.SID -and $_.SID -eq $a.SID })) { $sessoes += $a }
    }
    return [pscustomobject]@{ Sessoes = @($sessoes); Completo = $completo; Falhas = @($falhas) }
}

function Get-SessoesAtivas {
    <# Compatibilidade: devolve só a lista (use Get-InventarioSessoes para a completude). #>
    return @((Get-InventarioSessoes).Sessoes)
}

function Update-SessoesAmbiente {
    <# Relê sessões para o estado do ambiente, preservando a completude. #>
    $inv = Get-InventarioSessoes
    $Script:Ambiente | Add-Member -NotePropertyName Sessoes -NotePropertyValue @($inv.Sessoes) -Force
    $Script:Ambiente | Add-Member -NotePropertyName SessoesCompleto -NotePropertyValue ([bool]$inv.Completo) -Force
    return $inv
}

function Get-SessoesQueryUser {
    <#
      Sessões interativas (inclusive RDP desconectadas, que continuam com o
      perfil carregado) segundo o query.exe. Fonte AUXILIAR desde a 7.4.0.
    #>
    $sessoes = @()
    $r = Invoke-NativeCommand -Arquivo 'query.exe' -Argumentos @('user')
    if ($r.Linhas.Count -gt 1) {
        foreach ($l in ($r.Linhas | Select-Object -Skip 1)) {
            $t = ($l -replace '^\s*>?\s*', '') -split '\s{2,}'
            if ($t.Count -ge 3 -and $t[0]) {
                $nome = $t[0].Trim()
                $sid = $null
                try { $sid = (New-Object Security.Principal.NTAccount($env:COMPUTERNAME, $nome)).Translate([Security.Principal.SecurityIdentifier]).Value } catch { }
                if (-not $sid) { try { $sid = (New-Object Security.Principal.NTAccount($nome)).Translate([Security.Principal.SecurityIdentifier]).Value } catch { } }
                # rc5 — sessão desconectada não tem SESSIONNAME: a 2ª coluna já é
                # o ID e o estado vem uma coluna antes (antes o "estado" exibido
                # era o tempo ocioso).
                $semNome = ($t[1].Trim() -match '^\d+$')
                $iEstado = if ($semNome) { 2 } else { 3 }
                $sessoes += [pscustomobject]@{
                    Usuario = $nome
                    SID     = $sid
                    Sessao  = $t[1].Trim()
                    Estado  = $(if ($t.Count -gt $iEstado) { $t[$iEstado].Trim() } else { 'desconhecido' })
                }
            }
        }
    }
    return $sessoes
}

function Get-EnderecosIP {
    <#
      EFEITO (leitura LOCAL; rc8): endereços IPv4 das interfaces ATIVAS da
      máquina pela API .NET (NetworkInterface) — nenhum pacote é enviado.
      Loopback e túnel ficam de fora. Ordem: interface com gateway padrão
      primeiro; APIPA (169.254.x.x) por último. Falha => Consultado=$false.
    #>
    $lista = New-Object System.Collections.ArrayList
    try {
        foreach ($ni in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ("$($ni.OperationalStatus)" -ne 'Up') { continue }
            if ("$($ni.NetworkInterfaceType)" -in @('Loopback', 'Tunnel')) { continue }
            $props = $ni.GetIPProperties()
            $gw = @(@($props.GatewayAddresses) | Where-Object { $_.Address -and "$($_.Address.AddressFamily)" -eq 'InterNetwork' -and "$($_.Address)" -ne '0.0.0.0' }).Count -gt 0
            foreach ($ua in @($props.UnicastAddresses)) {
                if ("$($ua.Address.AddressFamily)" -ne 'InterNetwork') { continue }
                $ip = "$($ua.Address)"
                [void]$lista.Add([pscustomobject]@{ Endereco = $ip; Interface = "$($ni.Name)"; Gateway = [bool]$gw; Apipa = $ip.StartsWith('169.254.') })
            }
        }
    } catch { return [pscustomobject]@{ Consultado = $false; Enderecos = @(); Erro = $_.Exception.Message } }
    $ord = @($lista | Sort-Object @{ Expression = { -not $_.Gateway } }, @{ Expression = { $_.Apipa } }, Interface, Endereco)
    return [pscustomobject]@{ Consultado = $true; Enderecos = $ord; Erro = $null }
}

function Update-EnderecosAmbiente {
    <# rc8 — renova os endereços IP do ambiente (opção 7). O redesenho da tela só LÊ o que está aqui. #>
    $e = Get-EnderecosIP
    if ($Script:Ambiente) { $Script:Ambiente | Add-Member -NotePropertyName EnderecosIP -NotePropertyValue $e -Force }
    return $e
}

function Get-SystemInformation {
    $info = [ordered]@{
        Computador = $env:COMPUTERNAME; Usuario = $env:USERNAME; Dominio = $env:USERDOMAIN; ContaExecucao = $null
        UsuarioSID = 'desconhecido'; SO = 'desconhecido'; Edicao = 'desconhecida'
        Versao = 'desconhecida'; Build = 0; Arquitetura = 'desconhecida'; Geracao = 'desconhecida'
        TipoIngresso = 'desconhecido'; PartOfDomain = $false; EntraJoined = $false; EntraRegistered = $false; DominioDNS = $null; IngressoVerificado = $false
        PapelMaquina = -1; PapelMaquinaTexto = 'desconhecido'; Workgroup = ''
        PerfilAmbiente = 'Indeterminado'; Administrador = (Test-Administrator)
        PSVersao = $PSVersionTable.PSVersion.ToString()
        PSEdicao = $(if ($PSVersionTable.PSEdition) { $PSVersionTable.PSEdition } else { 'Desktop' })
        Sessoes = @(); SessoesResumo = 'nenhuma detectada'; SessoesCompleto = $false
        Suportado = $true; MotivoNaoSuporte = ''
        EnderecosIP = $null   # rc8 — preenchido abaixo (leitura local, sem rede)
    }

    # rc5 — conta de execução do TOKEN do processo (a mesma fonte do cabeçalho
    # "Executando como"). As variáveis USERNAME/USERDOMAIN podem ser definidas
    # por quem inicia o processo e, sob SYSTEM, mostram "WORKGROUP\PC$": o log
    # de auditoria as usava. Sem token legível, ContaExecucao fica vazia e o
    # log diz "não identificado" — nada é deduzido do ambiente.
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        try {
            $info.UsuarioSID = $id.User.Value
            $info.ContaExecucao = $id.Name
            if ("$($id.Name)" -match '^([^\\]+)\\(.+)$') { $info.Dominio = $Matches[1]; $info.Usuario = $Matches[2] }
        } finally { $id.Dispose() }
    } catch { }

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $info.SO = $os.Caption; $info.Versao = $os.Version
        $info.Build = [int]$os.BuildNumber; $info.Arquitetura = $os.OSArchitecture
        $info.Edicao = $os.Caption -replace '^Microsoft\s+', ''
    } catch {
        $info.Suportado = $false
        $info.MotivoNaoSuporte = 'WMI/CIM indisponível: não foi possível consultar Win32_OperatingSystem.'
    }

    try {
        $arq = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
        if ($arq) { $info.Arquitetura = '{0} / {1}' -f $info.Arquitetura, $arq }
    } catch { }

    if ($info.Build -ge 22000)     { $info.Geracao = 'Windows 11' }
    elseif ($info.Build -ge 10240) { $info.Geracao = 'Windows 10' }
    elseif ($info.Build -gt 0)     { $info.Geracao = 'Anterior ao Windows 10' }

    if ($info.Build -gt 0 -and $info.Build -lt 17763) {
        $info.Suportado = $false
        $info.MotivoNaoSuporte = "Build $($info.Build) anterior ao Windows 10 1809."
    }

    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $info.PartOfDomain = [bool]$cs.PartOfDomain
        $info.Workgroup    = $cs.Workgroup
        # rc6 — nome DNS do domínio COMO O WINDOWS O INFORMA (Win32_ComputerSystem.Domain);
        # nunca deduzido do NetBIOS da conta.
        $info.DominioDNS   = $(if ($cs.PartOfDomain -and "$($cs.Domain)".Trim()) { "$($cs.Domain)".Trim() } else { $null })
        $info.PapelMaquina = [int]$cs.DomainRole
        $info.PapelMaquinaTexto = switch ([int]$cs.DomainRole) {
            0 { 'Estação de trabalho autônoma' }        1 { 'Estação membro de domínio' }
            2 { 'Servidor autônomo' }                   3 { 'Servidor membro de domínio' }
            4 { 'Controlador de domínio (backup)' }     5 { 'Controlador de domínio (primário)' }
            default { 'desconhecido' }
        }
        $info.TipoIngresso = if ($cs.PartOfDomain) { "Domínio Active Directory ($($cs.Domain))" } else { "Workgroup ($($cs.Workgroup))" }
        $info.IngressoVerificado = $true
    } catch { }

    if (Get-Command -Name 'dsregcmd.exe' -ErrorAction SilentlyContinue) {
        $r = Invoke-NativeCommand -Arquivo 'dsregcmd.exe' -Argumentos @('/status')
        if ($r.Saida -match 'AzureAdJoined\s*:\s*YES')   { $info.EntraJoined = $true }
        if ($r.Saida -match 'WorkplaceJoined\s*:\s*YES') { $info.EntraRegistered = $true }
        if ($info.EntraJoined) {
            $info.TipoIngresso = if ($info.PartOfDomain) { 'Híbrido (AD + Microsoft Entra ID)' } else { 'Microsoft Entra ID (Azure AD)' }
        }
    }

    $sinais = 0
    if ($info.PartOfDomain) { $sinais += 2 }
    if ($info.EntraJoined)  { $sinais += 2 }
    if ($info.Edicao -match 'Enterprise|Education|Server|Pro for Workstations') { $sinais += 1 }
    try {
        if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Enrollments') {
            $mdm = Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Enrollments' -ErrorAction Stop |
                   Where-Object { (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).EnrollmentState -eq 1 }
            if ($mdm) { $sinais += 2 }
        }
    } catch { }
    $info.PerfilAmbiente = if ($sinais -ge 2) { 'Corporativo/gerenciado (provável)' }
                           elseif ($sinais -eq 1) { 'Indeterminado — tratado como corporativo por precaução' }
                           else { 'Doméstico/autônomo (provável)' }

    # rc8 — endereços IP (leitura local; o cabeçalho mostra o principal)
    try { $info.EnderecosIP = Get-EnderecosIP } catch { $info.EnderecosIP = [pscustomobject]@{ Consultado = $false; Enderecos = @(); Erro = $_.Exception.Message } }

    try {
        $invSess = Get-InventarioSessoes
        $info.Sessoes = @($invSess.Sessoes)
        $info.SessoesCompleto = [bool]$invSess.Completo
        if (-not $invSess.Completo) { $info.SessoesResumo = 'INVENTÁRIO INCOMPLETO' }
        if ($info.Sessoes.Count -gt 0) {
            $info.SessoesResumo = ($info.Sessoes | ForEach-Object { '{0} ({1})' -f $_.Usuario, $_.Estado }) -join ', '
        }
    } catch { }

    return [pscustomobject]$info
}

function Test-AssinaturaScript {
    <#
      7.2.0 — verificação OPCIONAL de assinatura Authenticode.
      Padrão desligado: manter portabilidade doméstica. Quando a organização
      liga ExigirAssinaturaValida, uma assinatura ausente/inválida encerra a
      execução com código 9. Nunca baixa nem atualiza código.
    #>
    if (-not $PSCommandPath) { return $true }
    $sig = $null
    try { $sig = Get-AuthenticodeSignature -LiteralPath $PSCommandPath -ErrorAction Stop } catch { }

    $status = if ($sig) { "$($sig.Status)" } else { 'indisponível' }
    $assinante = if ($sig -and $sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { 'não assinado' }
    $Script:Estado.AssinaturaOk = ($sig -and $sig.Status -eq 'Valid')
    Write-Log ("Assinatura do script: {0} | assinante: {1}" -f $status, $assinante) 'INFO'

    if (-not $Script:Config.ExigirAssinaturaValida) { return $true }
    if ($Script:Estado.AssinaturaOk) { Write-Log 'Política de assinatura satisfeita.' 'OK'; return $true }

    Write-Log 'ExigirAssinaturaValida=true e a assinatura não é válida — execução encerrada (código 9).' 'ERRO'
    return $false
}

function Show-RequisitosAdministrador {
    Write-Titulo 'PRIVILÉGIOS INSUFICIENTES — MODO LIMITADO'
    Write-Log 'A ferramenta não está elevada.' 'AVISO'
    if ($Silencioso) { return }
    Write-Host ''
    Write-Host '   Disponível SEM elevação:' -ForegroundColor Green
    Write-Host '     - limpeza de temporários e caches do SEU perfil'
    Write-Host '     - diagnóstico, auditoria e simulação'
    Write-Host ''
    Write-Host '   Exige elevação (será ignorado):' -ForegroundColor Yellow
    Write-Host '     - C:\Windows\Temp e Prefetch'
    Write-Host '     - perfis de outros usuários'
    Write-Host '     - TPM/Secure Boot completos e sincronização de horário'
    Write-Host '     - qualquer exclusão de conta, perfil ou chave de registro'
    Write-Host ''
}

function Format-ArgumentoElevacao {
    <#
      7.2.0 — o quoting da elevação é construído aqui, explicitamente. Não se
      confia em -ArgumentList com array fazer o escape correto no Windows
      PowerShell 5.1. 7.4.0: função de nível superior (antes aninhada em
      Request-Elevacao) para ser testável com importação controlada.
    #>
    param([string]$Valor)
    if ($null -eq $Valor) { return '""' }
    $v = $Valor -replace '(\\+)"', '$1$1"'      # barras antes de aspas
    $v = $v -replace '"', '\"'                  # aspas internas
    if ($v -match '[\s&()\[\]{}^=;!+,`~]') {
        # 7.3.0 — barras no FINAL precisam ser dobradas antes da aspa de
        # fechamento; senão '\"' escapa a aspa (regras CommandLineToArgvW) e
        # o argumento engole os seguintes. Ex.: C:\Minha Pasta\
        $v = $v -replace '(\\+)$', '$1$1'
        return '"' + $v + '"'
    }
    if ($v -eq '') { return '""' }
    return $v
}

function Request-Elevacao {
    <#
      Reinicia elevado preservando TODOS os parâmetros da execução original.
      A instância nova recebe -Elevado para não oferecer elevação novamente.
    #>
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -or $Silencioso -or $Elevado) { return $false }

    # 7.4.0 — caminho ABSOLUTO do executável do próprio processo. Um nome
    # simples ('pwsh.exe') era resolvido pelo PATH, que inclui pastas graváveis
    # pelo usuário (ex.: %LOCALAPPDATA%\Microsoft\WindowsApps) — risco de um
    # binário plantado ser executado elevado.
    $exe = $null
    try { $exe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName } catch { }
    if (-not $exe -or -not (Test-Path -LiteralPath $exe)) {
        $exe = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
    }

    # Quoting explícito: ver Format-ArgumentoElevacao (nível superior desde a 7.4.0).
    $partes = @('-NoProfile', '-ExecutionPolicy', 'Bypass',
                '-File', (Format-ArgumentoElevacao $PSCommandPath),
                '-Modo', $Script:Estado.ModoEfetivo,
                '-Interface', $Interface,
                '-Elevado')

    if ($Simular)         { $partes += '-Simular' }
    if ($Silencioso)      { $partes += '-Silencioso' }
    if ($NaoPausar)       { $partes += '-NaoPausar' }
    if ($RelatorioJson)   { $partes += '-RelatorioJson' }
    if ($DiasInatividade) { $partes += @('-DiasInatividade', "$DiasInatividade") }
    if ($ConfigPath)      { $partes += @('-ConfigPath', (Format-ArgumentoElevacao $ConfigPath)) }
    if ($LogPath)         { $partes += @('-LogPath',    (Format-ArgumentoElevacao $LogPath)) }
    if ($Tarefas)         { $partes += @('-Tarefas',    (Format-ArgumentoElevacao (@($Tarefas) -join ','))) }

    $linha = $partes -join ' '
    Write-Log ("Elevando com: {0} {1}" -f $exe, $linha) 'DETAL' -SemConsole

    try {
        # -Wait + -PassThru: o código de saída real da instância elevada é
        # propagado, em vez de devolver 0 e perder o resultado da operação.
        $proc = Start-Process -FilePath $exe -ArgumentList $linha -Verb RunAs -PassThru -Wait -ErrorAction Stop
        $rc = if ($null -ne $proc) { [int]$proc.ExitCode } else { $Script:ExitCode.ErroGeral }
        Write-Log ('Instância elevada concluída com código {0}.' -f $rc) 'OK'
        $Script:Estado.ExitCodeElevado = $rc
        return $true
    } catch {
        Write-Log ('Não foi possível elevar: {0}' -f (Get-ErroDescricao $_)) 'AVISO'
        return $false
    }
}

# =============================================================================
#  SEÇÃO 5 — SEGURANÇA DE CAMINHOS (defesa em profundidade)
# =============================================================================

function Test-CaminhoTotalmenteQualificado {
    <#
      7.2.1 — caminho totalmente qualificado, com o mesmo resultado no
      Windows PowerShell 5.1 e no PowerShell 7.
        Aceita : C:\pasta   \\servidor\share\pasta
        Recusa : pasta\x (relativo), \pasta (raiz do drive atual),
                 C:pasta  (drive-relative: depende do diretório atual do volume)
      [IO.Path]::IsPathFullyQualified só existe no .NET Core/PS7, por isso a
      checagem é textual e idêntica nas duas edições.
    #>
    param([string]$Caminho)
    if ([string]::IsNullOrWhiteSpace($Caminho)) { return $false }
    if ($Caminho -match '^[A-Za-z]:[\\/]') { return $true }
    # 7.2.2 — UNC precisa de servidor E compartilhamento:
    #   válido  : \\servidor\share   \\servidor\share\pasta
    #   inválido: \\servidor   \\   \\servidor\
    if ($Caminho -match '^[\\/]{2}[^\\/]+[\\/][^\\/]+') { return $true }
    return $false
}

function Get-CaminhoNormalizado {
    <#
      7.2.1 — a raiz de volume NUNCA é rebaixada para a forma drive-relative:
        C:\           -> C:\        (antes virava "C:", que é drive-relative)
        C:\Temp\      -> C:\Temp
        D:\           -> D:\
        \\srv\share\ -> \\srv\share   (raiz UNC canônica)
      "C:" sem barra depende do diretório atual daquele volume e por isso jamais
      pode servir de âncora de segurança.
    #>
    param([string]$Caminho)
    if ([string]::IsNullOrWhiteSpace($Caminho)) { return $null }

    $full = $null
    try { $full = [IO.Path]::GetFullPath($Caminho) } catch { return $null }
    if (-not $full) { return $null }

    if ($full -match '^[A-Za-z]:\\?$') { return ($full.Substring(0, 2) + '\') }

    $semBarra = $full.TrimEnd('\')
    if (-not $semBarra) { return $full }
    if ($semBarra -match '^\\\\[^\\]+\\[^\\]+$') { return $semBarra }
    return $semBarra
}

function Get-PrefixoDeAncora {
    <#
      'C:\' -> 'C:\'   |   'C:\Users' -> 'C:\Users\'
      7.3.0: usa o separador da plataforma ([IO.Path]::DirectorySeparatorChar).
      No Windows é '\' — comportamento idêntico ao anterior; fora do Windows
      permite que a suíte portátil exercite a validação de cadeia de verdade.
    #>
    param([string]$Ancora)
    if (-not $Ancora) { return $null }
    $sep = [string][IO.Path]::DirectorySeparatorChar
    if ($Ancora.EndsWith($sep) -or $Ancora.EndsWith('\')) { return $Ancora }
    return ($Ancora + $sep)
}

function Test-CaminhoSobAncora {
    <#
      $Caminho é a própria âncora ou está abaixo dela. Usa Get-PrefixoDeAncora
      para não produzir 'C:\\' quando a âncora é a raiz do volume.
    #>
    param([string]$Caminho, [string]$Ancora)
    if (-not $Caminho -or -not $Ancora) { return $false }
    if ($Caminho -ieq $Ancora) { return $true }
    $pref = Get-PrefixoDeAncora $Ancora
    if (-not $pref) { return $false }
    return $Caminho.StartsWith($pref, [StringComparison]::OrdinalIgnoreCase)
}

function Test-CaminhoCritico {
    param([string]$CaminhoNormalizado)
    if (-not $CaminhoNormalizado -or $CaminhoNormalizado.Length -le 3) { return $true }
    foreach ($c in $Script:CaminhosCriticos) {
        $n = Get-CaminhoNormalizado $c
        if ($n -and ($CaminhoNormalizado -ieq $n)) { return $true }
    }
    return $false
}

function Test-EhReparsePoint {
    param($Item)
    return [bool]($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

function Get-AlvoDoLink {
    param($Item)
    try {
        if ($Item.PSObject.Properties.Name -contains 'Target' -and $Item.Target) { return @($Item.Target)[0] }
        if ($Item.PSObject.Properties.Name -contains 'LinkTarget' -and $Item.LinkTarget) { return $Item.LinkTarget }
    } catch { }
    try {
        $r = Invoke-NativeCommand -Arquivo 'cmd.exe' -Argumentos @('/c', 'dir', '/al', (Split-Path $Item.FullName -Parent))
        if ($r.Saida -match ([regex]::Escape($Item.Name) + '\s*\[([^\]]+)\]')) { return $Matches[1] }
    } catch { }
    return $null
}

function Initialize-RaizesTemporarias {
    <# Lista branca do MOTOR DE LIMPEZA (não vale para exclusão de perfil). #>
    param($Config)
    # 7.2.2 — reconstrução LIMPA: sem isto, desligar um navegador no menu
    # deixaria os caches dele autorizados pelo resto da sessão.
    $Script:RaizesTemporarias = @()
    $Script:CachesNavegadorAutorizados = @()
    $Script:RaizesPortateisEfetivas = @()

    $raizes = @()
    if ($Config.LimparWindowsTemp) { $raizes += (Join-Path $env:SystemRoot 'Temp') }
    if ($Config.LimparPrefetch)    { $raizes += (Join-Path $env:SystemRoot 'Prefetch') }

    foreach ($p in (Get-PerfisNoDisco)) {
        $local = Join-Path $p.FullName 'AppData\Local'
        if ($Config.LimparUserTemp) {
            $raizes += (Join-Path $local 'Temp')
            $raizes += (Join-Path $local 'Microsoft\Windows\INetCache')
            $raizes += (Join-Path $local 'Microsoft\Windows\WER')
            $raizes += (Join-Path $local 'CrashDumps')
        }
    }

    # ------------------------------------------------------------------------
    # 7.2.1 — CORREÇÃO P0: a lista branca dos navegadores é GERADA PELO CATÁLOGO.
    # Antes, o catálogo conhecia 15 navegadores mas a lista branca só continha
    # Chrome/Edge/Firefox: Brave, Opera, Vivaldi, Yandex, Waterfox, LibreWolf,
    # Pale Moon, Avast e AVG eram detectados, entravam em Clear-TargetFolder e
    # eram BLOQUEADOS por Assert-CaminhoTemporario. Nunca mais duas listas.
    # ------------------------------------------------------------------------
    $Script:RaizesTemporarias = @($raizes | Where-Object { $_ } | Select-Object -Unique)

    $cachesNav = @()
    try {
        foreach ($alvo in (Get-NavegadoresInstalados)) {
            $declarados = Get-CachesDeclaradosDeNavegador -Alvo $alvo
            foreach ($c in $declarados) {
                $cn = Get-CaminhoNormalizado $c
                if (-not $cn) { continue }
                if (Test-CaminhoCritico $cn) { Write-Log "Cache declarado recusado (caminho crítico): $cn" 'AVISO'; continue }
                $cachesNav += $cn
            }
            Write-Log ("Lista branca: {0} ({1}) — {2} cache(s) autorizado(s)." -f $alvo.NomeExibicao, $alvo.UsuarioPasta, $declarados.Count) 'DETAL' -SemConsole
        }
    } catch {
        Write-Log ("Falha ao montar a lista branca de navegadores: {0}" -f (Get-ErroDescricao $_)) 'AVISO'
    }

    $Script:RaizesTemporarias = @(@($Script:RaizesTemporarias) + @($cachesNav) | Where-Object { $_ } | Select-Object -Unique)
    $Script:CachesNavegadorAutorizados = @($cachesNav)

    # Snapshot para o relatório (item 12): nada de redescobrir na serialização.
    try {
        $Script:Estado.NavegadoresDetectados = @(Get-NavegadoresInstalados | ForEach-Object {
            [ordered]@{ Navegador = $_.NomeExibicao; Familia = $_.Familia; PerfilWindows = $_.UsuarioPasta
                        Canal = $_.Canal; Portatil = $_.Portatil }
        })
    } catch { $Script:Estado.NavegadoresDetectados = @() }
    Write-Log ('Lista branca de limpeza: {0} raiz(es) autorizada(s), das quais {1} são caches de navegador declarados pelo catálogo.' -f `
        $Script:RaizesTemporarias.Count, @($Script:CachesNavegadorAutorizados).Count) 'INFO' -SemConsole
    foreach ($r in $Script:RaizesTemporarias) { Write-Log "Raiz autorizada (limpeza): $r" 'DETAL' -SemConsole }
}

function Assert-OperationAllowed {
    <#
      Defesa em profundidade — verificação de CONTEXTO, chamada de dentro de cada
      função destrutiva (nunca se confia no chamador).
        Limpeza : proibida em modo Auditoria e com destrutivo travado.
        Perfil  : exige elevação, trava global liberada e operador quando aplicável.
      Retorna $true quando a operação pode prosseguir.
    #>
    param([ValidateSet('Limpeza', 'Perfil', 'Conta', 'Registro', 'Servico')][string]$Operacao,
          [switch]$Silenciosa,
          # 7.4.0 — tipo de identidade do alvo (Local, Órfão local, Domínio,
          # EntraID): aplica as permissões de domínio/Entra em qualquer política.
          [string]$Tipo = '')

    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') {
        if (-not $Silenciosa) { Write-Log "BLOQUEADO ($Operacao): modo Auditoria não altera o estado do sistema." 'SKIP' }
        return $false
    }
    if ($Operacao -in @('Perfil', 'Conta', 'Registro')) {
        if ($Script:Estado.DestrutivoBloqueado) {
            if (-not $Silenciosa) { Write-Log "BLOQUEADO ($Operacao): operações destrutivas travadas nesta execução." 'SKIP' }
            return $false
        }
        if (-not (Test-Administrator)) {
            if (-not $Silenciosa) { Write-Log "BLOQUEADO ($Operacao): exige privilégios administrativos." 'ERRO' }
            return $false
        }
        $aut = Get-DecisaoAutorizacaoExclusao -Politica $Script:Estado.PoliticaAtiva -Tipo $Tipo
        if (-not $aut.Autorizado) {
            if (-not $Silenciosa) { Write-Log ("BLOQUEADO ({0}, política '{1}'): {2}" -f $Operacao, $Script:Estado.PoliticaAtiva, ($aut.Motivos -join ' / ')) 'ERRO' }
            return $false
        }
    }
    return $true
}

function Assert-NoUnsafeReparsePoint {
    <#
      Confirma que o caminho recebido NÃO é junction / symlink / mount point /
      outro reparse point. Usado ANTES de qualquer enumeração de raiz.
      Retorna $true quando é um diretório/arquivo comum e seguro de enumerar.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [string]$Rotulo = '')

    $item = $null
    try { $item = Get-Item -LiteralPath $Caminho -Force -ErrorAction Stop }
    catch { Write-Log ("{0} — inacessível para verificação de link ({1})." -f $Rotulo, (Get-ErroDescricao $_)) 'AVISO'; return $false }

    if (Test-EhReparsePoint $item) {
        $alvo = Get-AlvoDoLink -Item $item
        Write-Log ("SKIP: raiz de limpeza é junction/symbolic link/reparse point — ignorada INTEIRAMENTE. {0} -> {1}" -f `
            $item.FullName, $(if ($alvo) { $alvo } else { 'alvo desconhecido' })) 'SKIP'
        return $false
    }
    return $true
}

function Get-ComponentesDoCaminho {
    <# Decompõe um caminho normalizado em seus ancestrais, do topo até o alvo. #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    $lista = @()
    $atual = Get-CaminhoNormalizado $Caminho
    while ($atual) {
        $lista = @($atual) + $lista
        $pai = Split-Path $atual -Parent
        if (-not $pai -or $pai -ieq $atual) { break }
        $atual = Get-CaminhoNormalizado $pai
    }
    return $lista
}

function Assert-NoUnsafeReparsePointChain {
    <#
      Validação de CADEIA (7.2.0). Percorre todos os componentes existentes entre
      a âncora confiável e o alvo, e recusa se QUALQUER um deles for junction,
      symbolic link, mount point ou outro reparse point.

      Motivação: comparar prefixo de texto não prova nada. Se
          C:\Users\joao\AppData  for uma junction para  D:\Perfis\joao
      então C:\Users\joao\AppData\Local\Temp "parece" estar sob C:\Users,
      mas o conteúdo real está fora da área autorizada.

      -ConfirmarResolucao compara o caminho informado com o FullName devolvido
      pelo sistema de arquivos, detectando troca de caminho entre validação e uso.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Caminho,
        [Parameter(Mandatory = $true)][string]$Ancora,
        [string]$Rotulo = '',
        [switch]$ConfirmarResolucao,
        [switch]$Silenciosa
    )

    $alvo   = Get-CaminhoNormalizado $Caminho
    $ancora = Get-CaminhoNormalizado $Ancora
    if (-not $alvo -or -not $ancora) {
        if (-not $Silenciosa) { Write-Log "$Rotulo — caminho ou âncora não normalizáveis." 'AVISO' }
        return $false
    }
    if (-not (Test-CaminhoSobAncora -Caminho $alvo -Ancora $ancora)) {
        if (-not $Silenciosa) { Write-Log "$Rotulo — alvo fora da âncora informada ($alvo / $ancora)." 'AVISO' }
        return $false
    }

    foreach ($comp in (Get-ComponentesDoCaminho -Caminho $alvo)) {
        # Só interessa a faixa entre a âncora (inclusive) e o alvo.
        if ($comp.Length -lt $ancora.Length) { continue }
        if (-not (Test-Path -LiteralPath $comp)) { continue }   # componente inexistente não é risco

        $item = $null
        try { $item = Get-Item -LiteralPath $comp -Force -ErrorAction Stop }
        catch {
            if (-not $Silenciosa) { Write-Log ("$Rotulo — ancestral inacessível, ignorado por precaução: {0} ({1})" -f $comp, (Get-ErroDescricao $_)) 'SKIP' }
            return $false
        }
        if (Test-EhReparsePoint $item) {
            $destino = Get-AlvoDoLink -Item $item
            Write-Log ("SKIP: ancestral é junction/symbolic link/mount point — operação ignorada INTEIRAMENTE. {0} -> {1} (alvo pedido: {2})" -f `
                $comp, $(if ($destino) { $destino } else { 'alvo desconhecido' }), $alvo) 'SKIP'
            return $false
        }
        if ($ConfirmarResolucao -and ($comp -ieq $alvo)) {
            $resolvido = Get-CaminhoNormalizado $item.FullName
            if ($resolvido -ine $alvo) {
                Write-Log ("ABORTADO: o caminho resolvido pelo sistema ('{0}') difere do validado ('{1}')." -f $resolvido, $alvo) 'ERRO'
                return $false
            }
        }
    }
    return $true
}

function Get-AncoraDeCaminho {
    <# Âncora confiável de um caminho: a raiz autorizada que o contém, senão a raiz do volume. #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    $full = Get-CaminhoNormalizado $Caminho
    if (-not $full) { return $null }
    foreach ($r in $Script:RaizesTemporarias) {
        $rn = Get-CaminhoNormalizado $r
        if (-not $rn) { continue }
        if (Test-CaminhoSobAncora -Caminho $full -Ancora $rn) { return $rn }
    }
    # Fallback: raiz do volume normalizada (C:\), nunca drive-relative (C:).
    try { return (Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($full))) } catch { return $null }
}

function Assert-CaminhoTemporario {
    <#
      Validação do MOTOR DE LIMPEZA. Retorna $true somente se o caminho:
        1. normaliza; 2. não é raiz crítica; 3. não é pasta pessoal;
        4. está dentro (ou é) de uma raiz temporária autorizada.
      Chamada por TODA função que remove — nunca se confia apenas no chamador.
    #>
    param([string]$Caminho, [switch]$Silenciosa)

    $full = Get-CaminhoNormalizado $Caminho
    if (-not $full) { return $false }
    if (Test-CaminhoCritico $full) {
        if (-not $Silenciosa) { Write-Log "BLOQUEADO (raiz crítica): $full" 'AVISO' }
        return $false
    }
    if ($Script:PastasPessoais -icontains (Split-Path $full -Leaf)) {
        if (-not $Silenciosa) { Write-Log "BLOQUEADO (pasta pessoal): $full" 'AVISO' }
        return $false
    }
    foreach ($r in $Script:RaizesTemporarias) {
        $rn = Get-CaminhoNormalizado $r
        if (-not $rn) { continue }
        if (Test-CaminhoSobAncora -Caminho $full -Ancora $rn) { return $true }
    }
    if (-not $Silenciosa) { Write-Log "BLOQUEADO (fora da lista branca de limpeza): $full" 'AVISO' }
    return $false
}

function Assert-CaminhoPerfil {
    <#
      Validação do MOTOR DE EXCLUSÃO DE PERFIL — regras próprias e mais rígidas
      que as da limpeza:
        - filho DIRETO de C:\Users (um único nível);
        - no mesmo volume do sistema;
        - não é raiz crítica nem nome protegido;
        - o ProfileImagePath do SID esperado aponta exatamente para ele;
        - o próprio diretório não é reparse point.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho,
          [Parameter(Mandatory = $true)][string]$SidEsperado,
          [switch]$PermitirResiduoPreValidado)

    $full = Get-CaminhoNormalizado $Caminho
    if (-not $full) { Write-Log 'ABORTADO: caminho de perfil não normalizável.' 'ERRO'; return $false }
    if (Test-CaminhoCritico $full) { Write-Log "ABORTADO: caminho de perfil é raiz crítica: $full" 'ERRO'; return $false }

    $raiz = Get-CaminhoNormalizado $Script:RaizPerfis
    $pai  = Get-CaminhoNormalizado (Split-Path $full -Parent)
    if ($pai -ine $raiz) { Write-Log "ABORTADO: perfil não é filho direto de $raiz -> $full" 'ERRO'; return $false }

    $folha = Split-Path $full -Leaf
    if ($Script:ContasProtegidasNome -icontains $folha) { Write-Log "ABORTADO: nome de perfil protegido ($folha)." 'ERRO'; return $false }
    if ([IO.Path]::GetPathRoot($full) -ine [IO.Path]::GetPathRoot($env:SystemRoot)) {
        Write-Log "ABORTADO: perfil fora do volume do sistema: $full" 'ERRO'; return $false
    }

    try {
        $item = Get-Item -LiteralPath $full -Force -ErrorAction Stop
        if (Test-EhReparsePoint $item) { Write-Log "ABORTADO: o diretório do perfil é um link/junction: $full" 'ERRO'; return $false }
    } catch {
        Write-Log ("ABORTADO: perfil inacessível ({0})." -f (Get-ErroDescricao $_)) 'ERRO'; return $false
    }
    # Cadeia completa C:\Users -> perfil (nenhum ancestral pode ser link)
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $full -Ancora $Script:RaizPerfis -Rotulo 'Perfil' -ConfirmarResolucao)) { return $false }

    $chave = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$SidEsperado"
    try {
        # 7.3.0 — sem a chave não existe vínculo SID->caminho comprovado. Antes a
        # função devolvia verdadeiro nesse caso. Resíduo de remoção oficial
        # parcial só é aceito pelo fluxo próprio, com vínculo pré-validado.
        if (-not (Test-Path -LiteralPath $chave)) {
            if ($PermitirResiduoPreValidado) {
                Write-Log "ProfileList ausente — tratado como RESÍDUO de remoção oficial (vínculo validado antes da remoção)." 'AVISO'
                return $true
            }
            Write-Log "ABORTADO: ProfileList\$SidEsperado não existe; vínculo SID->caminho não comprovado." 'ERRO'
            return $false
        }
        if (Test-Path -LiteralPath $chave) {
            $img = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath
            $imgN = Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($img))
            if ($imgN -ine $full) {
                Write-Log "ABORTADO: ProfileImagePath ('$imgN') não corresponde ao caminho ('$full')." 'ERRO'
                return $false
            }
        }
    } catch {
        Write-Log ("ABORTADO: não foi possível validar ProfileList do SID {0} ({1})." -f $SidEsperado, (Get-ErroDescricao $_)) 'ERRO'
        return $false
    }
    return $true
}

# =============================================================================
#  SEÇÃO 6 — MOTOR DE LIMPEZA (tolerante a falhas)
# =============================================================================

function Remove-TemporaryItemSafely {
    <#
      Motor EXCLUSIVO de temporários/caches. Características:
        - respeita IdadeMinimaArquivoHoras;
        - revalida a lista branca em CADA item, inclusive na recursão;
        - nunca segue reparse points (remove o vínculo, jamais o destino);
        - falha de um item nunca interrompe o restante;
        - contabiliza bytes reais.
      Nunca é usado para excluir perfis de usuário.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [int]$Nivel = 0)

    $res = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0 }

    if (-not (Assert-CaminhoTemporario -Caminho $Caminho -Silenciosa:($Nivel -gt 0))) { $res.Ignorados++; return $res }
    if ($Nivel -gt $Script:Config.ProfundidadeMaxima) {
        Write-Log "Profundidade máxima atingida, ignorado: $Caminho" 'SKIP' -SemConsole
        $res.Ignorados++; return $res
    }

    $item = $null
    try { $item = Get-Item -LiteralPath $Caminho -Force -ErrorAction Stop }
    catch { Write-Log ("Inacessível ({1}): {0}" -f $Caminho, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++; return $res }

    # --- reparse points: nunca atravessar ---
    if (Test-EhReparsePoint $item) {
        $alvo = Get-AlvoDoLink -Item $item
        if (-not $alvo -or -not (Assert-CaminhoTemporario -Caminho $alvo -Silenciosa)) {
            Write-Log ("Link ignorado por precaução: {0} -> {1}" -f $item.FullName, $(if ($alvo) { $alvo } else { 'alvo desconhecido' })) 'SKIP'
            $res.Ignorados++; return $res
        }
        if ($Script:Estado.Simulacao) {
            Write-Log "[SIMULAÇÃO] Vínculo seria removido (destino intacto): $($item.FullName)" 'DETAL' -SemConsole
            $res.Removidos++; return $res
        }
        try {
            Remove-VinculoSeguro -Item $item
            $res.Removidos++
        } catch { Write-Log ("Vínculo não removido: {0} ({1})" -f $item.FullName, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++ }
        return $res
    }

    # --- arquivo ---
    if (-not $item.PSIsContainer) {
        $Script:Stats.ArquivosAnalisados++

        if ($Script:Config.IdadeMinimaArquivoHoras -gt 0) {
            if (((Get-Date) - $item.LastWriteTime).TotalHours -lt $Script:Config.IdadeMinimaArquivoHoras) {
                Write-Log "Recente demais, preservado: $($item.FullName)" 'DETAL' -SemConsole
                $res.Ignorados++; return $res
            }
        }

        $tam = 0.0
        try { $tam = [double]$item.Length } catch { }

        if ($Script:Estado.Simulacao) {
            Write-Log ("[SIMULAÇÃO] Seria removido: {0} ({1})" -f $item.FullName, (Format-Bytes $tam)) 'DETAL' -SemConsole
            $res.Removidos++; $res.Bytes += $tam; return $res
        }
        try {
            Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
            $res.Removidos++; $res.Bytes += $tam
        } catch {
            try {
                $item.Attributes = [IO.FileAttributes]::Normal
                Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
                $res.Removidos++; $res.Bytes += $tam
            } catch {
                Write-Log ("NÃO REMOVIDO: {0} ({1})" -f $item.FullName, (Get-ErroDescricao $_)) 'DETAL' -SemConsole
                $res.Ignorados++
            }
        }
        return $res
    }

    # --- diretório: desce item a item (nunca -Recurse cego) ---
    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $item.FullName -Force -ErrorAction Stop) }
    catch { Write-Log ("Conteúdo inacessível ({1}): {0}" -f $item.FullName, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++; return $res }

    foreach ($f in $filhos) {
        $r = Remove-TemporaryItemSafely -Caminho $f.FullName -Nivel ($Nivel + 1)
        $res.Removidos += $r.Removidos; $res.Ignorados += $r.Ignorados; $res.Bytes += $r.Bytes
    }

    if ($Script:Estado.Simulacao) { return $res }

    # Diretório já processado filho a filho. Nada de -Recurse aqui: um -Recurse
    # final contornaria todas as validações feitas item a item acima.
    if ($res.Ignorados -eq 0 -and $Nivel -gt 0) {
        $restante = @()
        try { $restante = @(Get-ChildItem -LiteralPath $item.FullName -Force -ErrorAction Stop) } catch { $restante = @($null) }
        if ($restante.Count -eq 0) {
            try { Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop }
            catch {
                Write-Log ("Pasta vazia não removida: {0} ({1})" -f $item.FullName, (Get-ErroDescricao $_)) 'DETAL' -SemConsole
                $res.Ignorados++
            }
        } else {
            Write-Log ("Pasta mantida (ainda contém itens): {0}" -f $item.FullName) 'DETAL' -SemConsole
            $res.Ignorados++
        }
    }
    return $res
}

function Clear-TargetFolder {
    <# Esvazia o CONTEÚDO de uma pasta autorizada; a pasta em si é preservada. #>
    param([Parameter(Mandatory = $true)][string]$Caminho,
          [Parameter(Mandatory = $true)][string]$Rotulo,
          [switch]$SemProgresso)

    # 7.3.0 — Motivo distingue "pasta inexistente" (normal) de "não listável /
    # bloqueada" (problema): antes ambos voltavam Executado=false, Ignorados=0 e
    # o chamador marcava CONCLUÍDO.
    $vazio = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0; Executado = $false; Motivo = 'bloqueado' }

    if (-not (Assert-OperationAllowed -Operacao Limpeza)) { $vazio.Motivo = 'contexto'; return $vazio }
    if (-not (Test-Path -LiteralPath $Caminho)) { Write-Log "$Rotulo — inexistente, ignorado" 'DETAL' -SemConsole; $vazio.Motivo = 'inexistente'; return $vazio }
    if (-not (Assert-CaminhoTemporario -Caminho $Caminho)) { $vazio.Motivo = 'bloqueado'; return $vazio }

    # A PRÓPRIA raiz e TODOS os seus ancestrais precisam ser verificados ANTES de
    # qualquer Get-ChildItem: se um deles for junction/symlink/mount point,
    # enumerar já significaria seguir o link para fora da área autorizada.
    if (-not (Assert-NoUnsafeReparsePoint -Caminho $Caminho -Rotulo $Rotulo)) { return $vazio }
    $ancora = Get-AncoraDeCaminho -Caminho $Caminho
    if (-not $ancora -or -not (Assert-NoUnsafeReparsePointChain -Caminho $Caminho -Ancora $ancora -Rotulo $Rotulo -ConfirmarResolucao)) { return $vazio }

    $Script:Stats.PastasAnalisadas++
    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Caminho -Force -ErrorAction Stop) }
    catch { Write-Log ("$Rotulo — não foi possível listar ({0})" -f (Get-ErroDescricao $_)) 'AVISO'; $vazio.Motivo = 'nao_listavel'; return $vazio }

    $tot = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0; Executado = $true; Motivo = 'executado' }
    $i = 0
    foreach ($f in $filhos) {
        $i++
        if (-not $Silencioso -and -not $SemProgresso -and $filhos.Count -gt 25 -and ($i % 25) -eq 0) {
            Write-Progress -Activity "Limpando $Rotulo" -Status "$i de $($filhos.Count)" -PercentComplete (($i / $filhos.Count) * 100)
        }
        $r = Remove-TemporaryItemSafely -Caminho $f.FullName
        $tot.Removidos += $r.Removidos; $tot.Ignorados += $r.Ignorados; $tot.Bytes += $r.Bytes
    }
    if (-not $Silencioso -and -not $SemProgresso) { Write-Progress -Activity "Limpando $Rotulo" -Completed }

    $Script:Stats.ArquivosRemovidos += $tot.Removidos
    $Script:Stats.ArquivosIgnorados += $tot.Ignorados
    $Script:Stats.EspacoLiberado    += $tot.Bytes

    $verbo = if ($Script:Estado.Simulacao) { 'seriam removidos' } else { 'removidos' }
    $pref  = if ($Script:Estado.Simulacao) { '[SIMULAÇÃO] ' } else { '' }
    Write-Log ("{0}{1}: {2} item(ns) {3}, {4} ignorado(s), {5}" -f $pref, $Rotulo, $tot.Removidos, $verbo, $tot.Ignorados, (Format-Bytes $tot.Bytes)) `
        $(if ($tot.Ignorados -gt 0) { 'AVISO' } else { 'OK' })
    return $tot
}

function Measure-FolderSafely {
    <#
      Enumeração segura para AUDITORIA: profundidade limitada, não segue
      reparse points, tolera acesso negado, não altera nada.
      Substitui Get-ChildItem -Recurse irrestrito.
    #>
    param([string]$Caminho, [int]$Nivel = 0, [int]$NivelMaximo = 6)

    $res = [pscustomobject]@{ Arquivos = 0; Bytes = 0.0; Inacessiveis = 0 }
    if ($Nivel -gt $NivelMaximo) { return $res }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Caminho -Force -ErrorAction Stop) }
    catch { $res.Inacessiveis++; return $res }

    foreach ($f in $filhos) {
        try {
            if (Test-EhReparsePoint $f) { continue }
            if ($f.PSIsContainer) {
                $sub = Measure-FolderSafely -Caminho $f.FullName -Nivel ($Nivel + 1) -NivelMaximo $NivelMaximo
                $res.Arquivos += $sub.Arquivos; $res.Bytes += $sub.Bytes; $res.Inacessiveis += $sub.Inacessiveis
            } else {
                $res.Arquivos++; $res.Bytes += [double]$f.Length
            }
        } catch { $res.Inacessiveis++ }
    }
    return $res
}

# =============================================================================
#  SEÇÃO 7 — MOTOR DE FALLBACK DE PERFIL (fail-closed, separado da limpeza)
# =============================================================================

function Remove-UserProfileFallbackSafely {
    <#
      Usado SOMENTE quando o mecanismo oficial (Win32_UserProfile) falhou.
      Diferenças essenciais em relação ao motor de limpeza:
        - valida Assert-CaminhoPerfil (SID + filho direto de C:\Users + volume);
        - NÃO aplica IdadeMinimaArquivoHoras (nunca deixa perfil pela metade
          por causa de política de idade de arquivo);
        - não segue reparse points, remove o vínculo e segue;
        - reporta se algo restou, para que a verificação final acuse resíduo.
    #>
    param([Parameter(Mandatory = $true)][string]$CaminhoPerfil,
          [Parameter(Mandatory = $true)][string]$SidEsperado,
          [switch]$VinculoPreValidado,
          [string]$Tipo = '')

    $res = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0; Completo = $false }

    if (-not (Assert-OperationAllowed -Operacao Perfil -Tipo $Tipo)) { return $res }
    if (-not (Assert-CaminhoPerfil -Caminho $CaminhoPerfil -SidEsperado $SidEsperado -PermitirResiduoPreValidado:$VinculoPreValidado)) { return $res }
    if (-not (Assert-NoUnsafeReparsePoint -Caminho $CaminhoPerfil -Rotulo 'Perfil')) { return $res }
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $CaminhoPerfil -Ancora $Script:RaizPerfis -Rotulo 'Perfil' -ConfirmarResolucao)) { return $res }
    if ($Script:Estado.Simulacao) {
        Write-Log "[SIMULAÇÃO] Fallback removeria a árvore do perfil: $CaminhoPerfil" 'SIM'
        $res.Completo = $true
        return $res
    }

    $res = Remove-ArvorePerfil -Caminho $CaminhoPerfil -Raiz (Get-CaminhoNormalizado $CaminhoPerfil) -Nivel 0
    $res | Add-Member -NotePropertyName Completo -NotePropertyValue (-not (Test-Path -LiteralPath $CaminhoPerfil)) -Force
    return $res
}

function Remove-ArvorePerfil {
    <#
      Recursão interna do fallback. Cada nível confirma que continua DENTRO da
      árvore do perfil validado (defesa contra links e contra troca de caminho
      no meio da operação).
    #>
    param([string]$Caminho, [string]$Raiz, [int]$Nivel)

    $res = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0 }
    if ($Nivel -gt 32) { Write-Log "Profundidade excessiva no perfil, ignorado: $Caminho" 'SKIP' -SemConsole; $res.Ignorados++; return $res }

    $full = Get-CaminhoNormalizado $Caminho
    if (-not $full) { $res.Ignorados++; return $res }
    if (-not (Test-CaminhoSobAncora -Caminho $full -Ancora $Raiz)) {
        Write-Log "BLOQUEADO: item fora da árvore do perfil: $full" 'AVISO'
        $res.Ignorados++; return $res
    }

    $item = $null
    try { $item = Get-Item -LiteralPath $full -Force -ErrorAction Stop }
    catch { $res.Ignorados++; return $res }

    if (Test-EhReparsePoint $item) {
        try {
            Remove-VinculoSeguro -Item $item
            $res.Removidos++
        } catch { Write-Log ("Vínculo do perfil não removido: {0} ({1})" -f $full, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++ }
        return $res
    }

    if (-not $item.PSIsContainer) {
        $tam = 0.0
        try { $tam = [double]$item.Length } catch { }
        try {
            Remove-Item -LiteralPath $full -Force -ErrorAction Stop
            $res.Removidos++; $res.Bytes += $tam
        } catch {
            try {
                $item.Attributes = [IO.FileAttributes]::Normal
                Remove-Item -LiteralPath $full -Force -ErrorAction Stop
                $res.Removidos++; $res.Bytes += $tam
            } catch { Write-Log ("Arquivo do perfil não removido: {0} ({1})" -f $full, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++ }
        }
        return $res
    }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $full -Force -ErrorAction Stop) }
    catch { $res.Ignorados++; return $res }

    foreach ($f in $filhos) {
        $r = Remove-ArvorePerfil -Caminho $f.FullName -Raiz $Raiz -Nivel ($Nivel + 1)
        $res.Removidos += $r.Removidos; $res.Ignorados += $r.Ignorados; $res.Bytes += $r.Bytes
    }
    # Mesmo princípio do motor de temporários: sem -Recurse no fecho.
    if ($res.Ignorados -eq 0) {
        $restante = @()
        try { $restante = @(Get-ChildItem -LiteralPath $full -Force -ErrorAction Stop) } catch { $restante = @($null) }
        if ($restante.Count -eq 0) {
            try { Remove-Item -LiteralPath $full -Force -ErrorAction Stop }
            catch { Write-Log ("Pasta do perfil vazia não removida: {0} ({1})" -f $full, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++ }
        } else {
            Write-Log ("Pasta do perfil mantida (itens remanescentes): {0}" -f $full) 'DETAL' -SemConsole
            $res.Ignorados++
        }
    } else {
        Write-Log ("Pasta do perfil mantida (itens ignorados na subárvore): {0}" -f $full) 'DETAL' -SemConsole
    }
    return $res
}

# =============================================================================
#  SEÇÃO 8 — LIMPEZA: WINDOWS, PERFIS E NAVEGADORES
# =============================================================================

function Get-PerfisNoDisco {
    <# Pastas de perfil reais; sem elevação, restringe ao próprio perfil. #>
    $lista = @()
    try {
        $lista = @(Get-ChildItem -LiteralPath $Script:RaizPerfis -Directory -Force -ErrorAction Stop |
            Where-Object { -not (Test-EhReparsePoint $_) -and ($_.Name -notin @('Default', 'Default User', 'All Users', 'Public')) })
    } catch { Write-Log ("Não foi possível enumerar {0}: {1}" -f $Script:RaizPerfis, (Get-ErroDescricao $_)) 'AVISO' }

    if (-not $Script:Ambiente.Administrador) {
        $meu = @($lista | Where-Object { (Get-CaminhoNormalizado $_.FullName) -ieq (Get-CaminhoNormalizado $env:USERPROFILE) })
        return $meu
    }
    return $lista
}

function Get-PerfisAtivos {
    <#
      Perfis "em uso" no momento: sessão ativa/desconectada ou hive carregado
      (HKU contém o SID). Usado para tornar a limpeza mais conservadora.
    #>
    $ativos = @{}
    foreach ($s in $Script:Ambiente.Sessoes) { if ($s.Usuario) { $ativos[$s.Usuario.ToLower()] = $true } }
    try {
        foreach ($p in (Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop | Where-Object { $_.Loaded })) {
            if ($p.LocalPath) { $ativos[(Split-Path $p.LocalPath -Leaf).ToLower()] = $true }
        }
    } catch { }
    return $ativos
}

function Clear-WindowsTemp {
    if (-not $Script:Config.LimparWindowsTemp) { Set-StatusModulo 'Windows Temp' 'IGNORADO'; return }
    if (-not $Script:Ambiente.Administrador) {
        Write-Log 'C:\Windows\Temp exige elevação — ignorado.' 'SKIP'
        Set-StatusModulo 'Windows Temp' 'IGNORADO'; return
    }
    $r = Clear-TargetFolder -Caminho (Join-Path $env:SystemRoot 'Temp') -Rotulo 'Windows\Temp'
    Set-StatusModulo 'Windows Temp' $(if (-not $r.Executado) { 'IGNORADO' } elseif ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($r.Ignorados -gt 0) { 'PARCIAL' } else { 'CONCLUÍDO' })
}

function Clear-Prefetch {
    if (-not $Script:Config.LimparPrefetch) {
        Write-Log 'Prefetch: desativado nesta configuração (LimparPrefetch=false).' 'INFO'
        Set-StatusModulo 'Prefetch' 'IGNORADO'; return
    }
    if (-not $Script:Ambiente.Administrador) {
        Write-Log 'C:\Windows\Prefetch exige elevação — ignorado.' 'SKIP'
        Set-StatusModulo 'Prefetch' 'IGNORADO'; return
    }
    Write-Log 'Prefetch habilitado nesta configuração (LimparPrefetch=true; o padrão é false desde a 7.4.0). O Windows recria esse cache automaticamente; a primeira abertura de cada aplicativo pode ficar temporariamente mais lenta.' 'AVISO'
    $r = Clear-TargetFolder -Caminho (Join-Path $env:SystemRoot 'Prefetch') -Rotulo 'Windows\Prefetch'
    Set-StatusModulo 'Prefetch' $(if (-not $r.Executado) { 'IGNORADO' } elseif ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($r.Ignorados -gt 0) { 'PARCIAL' } else { 'CONCLUÍDO' })
}

function Clear-UserTemp {
    <# 7.3.0: agrega execução, ignorados e MOTIVO de cada alvo. #>
    if (-not $Script:Config.LimparUserTemp) { Set-StatusModulo 'Temporários de perfis' 'IGNORADO' -Motivo 'desligado na configuração'; return }
    $perfis = Get-PerfisNoDisco
    if ($perfis.Count -eq 0) { Set-StatusModulo 'Temporários de perfis' 'NÃO EXECUTADO' -Motivo 'nenhum perfil acessível'; return }

    $parcial = $false; $rem = 0; $ign = 0; $bytes = 0.0; $problemas = @()
    foreach ($p in $perfis) {
        $local = Join-Path $p.FullName 'AppData\Local'
        $alvos = @(
            @{ C = (Join-Path $local 'Temp');                               R = "TEMP ($($p.Name))" },
            @{ C = (Join-Path $local 'Microsoft\Windows\INetCache');         R = "INetCache ($($p.Name))" },
            @{ C = (Join-Path $local 'Microsoft\Windows\WER\ReportQueue');   R = "WER\ReportQueue ($($p.Name))" },
            @{ C = (Join-Path $local 'Microsoft\Windows\WER\ReportArchive'); R = "WER\ReportArchive ($($p.Name))" },
            @{ C = (Join-Path $local 'CrashDumps');                          R = "CrashDumps ($($p.Name))" }
        )
        foreach ($a in $alvos) {
            $r = Clear-TargetFolder -Caminho $a.C -Rotulo $a.R
            $rem += $r.Removidos; $ign += $r.Ignorados; $bytes += $r.Bytes
            if ($r.Ignorados -gt 0) { $parcial = $true }
            if (-not $r.Executado -and $r.Motivo -in @('nao_listavel', 'bloqueado')) { $parcial = $true; $problemas += "$($a.R): $($r.Motivo)" }
        }
    }
    $st = if ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($parcial) { 'PARCIAL' } else { 'CONCLUÍDO' }
    Set-StatusModulo 'Temporários de perfis' $st -ItensProcessados $rem -ItensIgnorados $ign -BytesLiberados $bytes `
        -Motivo $(if ($problemas.Count) { ($problemas | Select-Object -First 5) -join '; ' } else { '' })
}


# -----------------------------------------------------------------------------
#  7.2.0 — CATÁLOGO DE NAVEGADORES (orientado a dados)
# -----------------------------------------------------------------------------
<#
  Cada definição declara explicitamente onde procurar e o que pode ser apagado.
  Nada é descoberto por varredura de disco. Um navegador só é tratado quando a
  raiz de dados reconhecida existe no perfil (ou foi configurada como portátil).

  LayoutPerfis:
    'UserData'    - raiz contém Default / Profile N (Chrome, Edge, Brave, ...)
    'PerfilUnico' - a própria raiz é o perfil (Opera, Opera GX)
    'ProfilesIni' - Gecko: pasta Profiles com subpastas de perfil
  RequerRaizExplicita = $true  -> só é limpo se a raiz vier de
                                  RaizesNavegadoresPortateis (ex.: Tor Browser)
#>
function Get-CatalogoNavegadores {
    $chromiumCaches = @(
        'Cache', 'Cache\Cache_Data', 'Code Cache', 'GPUCache', 'Media Cache',
        'Service Worker\CacheStorage', 'Service Worker\ScriptCache',
        'DawnCache', 'DawnGraphiteCache', 'DawnWebGPUCache'
    )
    $chromiumCachesRaiz = @('ShaderCache', 'GrShaderCache', 'GraphiteDawnCache')
    $geckoCaches = @('cache2', 'startupCache', 'thumbnails', 'shader-cache', 'OfflineCache', 'jumpListCache')

    $def = @()
    function New-DefNavegador {
        param($Chave, $Nome, $Familia, $Processos, $Raizes, $RaizesCache = @(), $Layout, $Caches, $CachesRaiz = @(), $Explicita = $false, $Suportado = $true, $Motivo = '', $PadroesExe = @())
        [pscustomobject]@{
            Chave = $Chave; Nome = $Nome; Familia = $Familia
            Processos = @($Processos)
            # 7.2.2 — padrões DECLARADOS de ExecutablePath, separados das raízes
            # de dados. Antes o fragmento era derivado da pasta de dados, o que
            # é improviso: dados e binário não moram no mesmo lugar.
            PadroesExecutablePath = @($PadroesExe)
            RaizesRelativas = @($Raizes)
            RaizesCacheRelativas = @($RaizesCache)
            LayoutPerfis = $Layout
            SubpastasCache = @($Caches)
            SubpastasCacheRaiz = @($CachesRaiz)
            RequerRaizExplicita = $Explicita
            Suportado = $Suportado
            MotivoNaoSuporte = $Motivo
        }
    }

    # ---- Chromium: layout "User Data" com perfis internos ----
    $def += New-DefNavegador 'Chrome' 'Google Chrome' 'Chromium' @('chrome') @(
        'AppData\Local\Google\Chrome\User Data',
        'AppData\Local\Google\Chrome Beta\User Data',
        'AppData\Local\Google\Chrome Dev\User Data',
        'AppData\Local\Google\Chrome SxS\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'Edge' 'Microsoft Edge' 'Chromium' @('msedge') @(
        'AppData\Local\Microsoft\Edge\User Data',
        'AppData\Local\Microsoft\Edge Beta\User Data',
        'AppData\Local\Microsoft\Edge Dev\User Data',
        'AppData\Local\Microsoft\Edge SxS\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'Brave' 'Brave' 'Chromium' @('brave') @(
        'AppData\Local\BraveSoftware\Brave-Browser\User Data',
        'AppData\Local\BraveSoftware\Brave-Browser-Beta\User Data',
        'AppData\Local\BraveSoftware\Brave-Browser-Nightly\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'Vivaldi' 'Vivaldi' 'Chromium' @('vivaldi') @(
        'AppData\Local\Vivaldi\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'Chromium' 'Chromium' 'Chromium' @('chromium') @(
        'AppData\Local\Chromium\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz $false $true '' @('*\Chromium\*')
    $def += New-DefNavegador 'Yandex' 'Yandex Browser' 'Chromium' @('browser') @(
        'AppData\Local\Yandex\YandexBrowser\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz $false $true '' @('*\Yandex\YandexBrowser\*')
    $def += New-DefNavegador 'AvastSecure' 'Avast Secure Browser' 'Chromium' @('AvastBrowser') @(
        'AppData\Local\AVAST Software\Browser\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'AVGSecure' 'AVG Secure Browser' 'Chromium' @('AVGBrowser') @(
        'AppData\Local\AVG\Browser\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz

    # ---- Chromium com perfil único (Opera) ----
    #  Perfil em Roaming, cache em Local — as duas raízes são declaradas.
    $def += New-DefNavegador 'Opera' 'Opera' 'Chromium' @('opera') @(
        'AppData\Roaming\Opera Software\Opera Stable'
    ) @('AppData\Local\Opera Software\Opera Stable') 'PerfilUnico' $chromiumCaches $chromiumCachesRaiz $false $true '' @('*\Opera\*', '*\Opera Software\*')
    $def += New-DefNavegador 'OperaGX' 'Opera GX' 'Chromium' @('opera') @(
        'AppData\Roaming\Opera Software\Opera GX Stable'
    ) @('AppData\Local\Opera Software\Opera GX Stable') 'PerfilUnico' $chromiumCaches $chromiumCachesRaiz $false $true '' @('*\Opera GX\*')

    # ---- Gecko ----
    $def += New-DefNavegador 'Firefox' 'Mozilla Firefox' 'Gecko' @('firefox') @(
        'AppData\Roaming\Mozilla\Firefox\Profiles'
    ) @('AppData\Local\Mozilla\Firefox\Profiles') 'ProfilesIni' $geckoCaches @() $false $true '' @('*\Mozilla Firefox\*')
    $def += New-DefNavegador 'Waterfox' 'Waterfox' 'Gecko' @('waterfox') @(
        'AppData\Roaming\Waterfox\Profiles'
    ) @('AppData\Local\Waterfox\Profiles') 'ProfilesIni' $geckoCaches
    $def += New-DefNavegador 'LibreWolf' 'LibreWolf' 'Gecko' @('librewolf') @(
        'AppData\Roaming\librewolf\Profiles'
    ) @('AppData\Local\librewolf\Profiles') 'ProfilesIni' $geckoCaches
    $def += New-DefNavegador 'PaleMoon' 'Pale Moon' 'Gecko' @('palemoon') @(
        'AppData\Roaming\Moonchild Productions\Pale Moon\Profiles'
    ) @('AppData\Local\Moonchild Productions\Pale Moon\Profiles') 'ProfilesIni' $geckoCaches

    # ---- Tor Browser: portátil por natureza ----
    # Não possui raiz fixa no perfil do usuário. Só é tratado quando a raiz for
    # informada em RaizesNavegadoresPortateis; nunca é descoberto por varredura.
    # TorBrowser pode ficar em NavegadoresAdicionaisHabilitados sem risco: a
    # trava real de ativação é a RAIZ EXPLÍCITA. Sem raiz configurada ele não é
    # procurado nem limpo — isso é dito no log, não fica implícito.
    $def += New-DefNavegador 'TorBrowser' 'Tor Browser' 'Gecko' @('firefox', 'tor') @() @() 'ProfilesIni' $geckoCaches @() $true $true 'sem raiz explícita configurada, não é procurado nem limpo'

    return $def
}

# Nomes/pastas que JAMAIS podem ser alvo, mesmo que apareçam na lista de cache.
$Script:ArtefatosPessoaisNavegador = @(
    # Chromium
    'Login Data', 'Login Data For Account', 'Cookies', 'Network', 'History',
    'Bookmarks', 'Bookmarks.bak', 'Favicons', 'Web Data', 'Preferences',
    'Secure Preferences', 'Local State', 'Extensions', 'Extension State',
    'Local Extension Settings', 'Sessions', 'Session Storage', 'Sync Data',
    'Affiliation Database', 'AutofillStrikeDatabase', 'Trust Tokens',
    # Gecko
    'places.sqlite', 'cookies.sqlite', 'logins.json', 'key4.db', 'key3.db',
    'cert9.db', 'cert8.db', 'permissions.sqlite', 'formhistory.sqlite',
    'sessionstore.jsonlz4', 'sessionstore-backups', 'extensions', 'extension-preferences.json',
    'prefs.js', 'user.js', 'bookmarkbackups', 'favicons.sqlite', 'storage'
)

function Test-AlvoDeCacheValido {
    <#
      Última barreira antes de apagar um subdiretório de navegador: o alvo
      precisa estar na lista de caches declarada para aquele navegador E nenhum
      componente do caminho relativo pode ser um artefato pessoal conhecido.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$SubRelativa,
        [Parameter(Mandatory = $true)][string[]]$CachesPermitidos
    )
    $sub = $SubRelativa.Trim('\')
    if (-not $sub) { return $false }
    if ($CachesPermitidos -notcontains $sub) {
        Write-Log "BLOQUEADO: '$sub' não consta na lista de caches permitidos deste navegador." 'AVISO'
        return $false
    }
    foreach ($comp in ($sub -split '\\')) {
        if ($Script:ArtefatosPessoaisNavegador -icontains $comp) {
            Write-Log "BLOQUEADO: '$comp' é artefato pessoal (senha/cookie/histórico/favorito/extensão/sessão)." 'AVISO'
            return $false
        }
    }
    return $true
}

function Clear-CacheDeNavegador {
    <# Wrapper obrigatório: valida o alvo como cache antes de chamar o motor. #>
    param(
        [Parameter(Mandatory = $true)][string]$RaizPerfilInterno,
        [Parameter(Mandatory = $true)][string]$SubRelativa,
        [Parameter(Mandatory = $true)][string[]]$CachesPermitidos,
        [Parameter(Mandatory = $true)][string]$Rotulo
    )
    $vazio = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0; Executado = $false }
    if (-not (Test-AlvoDeCacheValido -SubRelativa $SubRelativa -CachesPermitidos $CachesPermitidos)) { return $vazio }
    return (Clear-TargetFolder -Caminho (Join-Path $RaizPerfilInterno $SubRelativa) -Rotulo $Rotulo -SemProgresso)
}

function New-DiretorioSeguro {
    <#
      7.2.1 — criação de diretório com validação PRÉVIA de ancestrais.
      Fluxo: destino desejado -> localizar o ancestral existente mais próximo ->
      validar a cadeia até ele -> validar o caminho -> criar -> revalidar a
      cadeia completa. Nunca criar primeiro para descobrir depois que um
      ancestral era junction.
      Retorna $true somente quando o diretório existe e a cadeia está limpa.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [string]$Rotulo = 'diretório')

    $alvo = Get-CaminhoNormalizado $Caminho
    if (-not $alvo) { Write-Log "$Rotulo — caminho inválido: $Caminho" 'AVISO'; return $false }
    if (Test-CaminhoCritico $alvo) { Write-Log "$Rotulo — recusado (caminho crítico): $alvo" 'AVISO'; return $false }

    # 1) ancestral existente mais próximo
    $componentes = @(Get-ComponentesDoCaminho -Caminho $alvo)
    $ancestral = $null
    for ($i = $componentes.Count - 1; $i -ge 0; $i--) {
        if (Test-Path -LiteralPath $componentes[$i]) { $ancestral = $componentes[$i]; break }
    }
    if (-not $ancestral) { Write-Log "$Rotulo — nenhum ancestral existente encontrado para $alvo." 'AVISO'; return $false }

    # 2) cadeia até o ancestral existente, ANTES de criar qualquer coisa
    $raizVolume = Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($alvo))
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $ancestral -Ancora $raizVolume -Rotulo $Rotulo -Silenciosa)) {
        Write-Log "$Rotulo — ancestral com junction/symlink na cadeia; nada será criado: $ancestral" 'SKIP'
        return $false
    }

    # 3) criar (se necessário)
    if (-not (Test-Path -LiteralPath $alvo)) {
        try { New-Item -ItemType Directory -Path $alvo -Force -ErrorAction Stop | Out-Null }
        catch { Write-Log ("$Rotulo — não foi possível criar '{0}' ({1})." -f $alvo, (Get-ErroDescricao $_)) 'AVISO'; return $false }
    }

    # 4) revalidar a cadeia COMPLETA depois de criado
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $alvo -Ancora $raizVolume -Rotulo $Rotulo -ConfirmarResolucao -Silenciosa)) {
        Write-Log "$Rotulo — cadeia deixou de ser segura após a criação: $alvo" 'SKIP'
        return $false
    }
    return $true
}

function Test-RaizPortatilPermitida {
    <#
      Raiz de navegador portátil: só é aceita quando configurada explicitamente,
      é absoluta, existe, não é raiz de volume, não é pasta pessoal genérica e
      não possui nenhum ancestral com reparse point.
    #>
    param([Parameter(Mandatory = $true)][string]$Raiz)

    $full = Get-CaminhoNormalizado $Raiz
    if (-not $full) { Write-Log "Raiz portátil inválida: $Raiz" 'AVISO'; return $false }
    if ($full.Length -le 3) { Write-Log "Raiz portátil recusada (raiz de volume): $full" 'AVISO'; return $false }
    if (Test-CaminhoCritico $full) { Write-Log "Raiz portátil recusada (caminho crítico): $full" 'AVISO'; return $false }

    $folha = Split-Path $full -Leaf
    if ($Script:PastasPessoais -icontains $folha) {
        Write-Log "Raiz portátil recusada (pasta pessoal genérica): $full" 'AVISO'; return $false
    }
    if (-not (Test-Path -LiteralPath $full)) { Write-Log "Raiz portátil inexistente, ignorada: $full" 'SKIP'; return $false }

    $ancora = try { (Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($full))) } catch { $null }
    if (-not $ancora) { return $false }
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $full -Ancora $ancora -Rotulo 'Raiz portátil' -ConfirmarResolucao)) { return $false }
    return $true
}

function Test-EhPerfilChromium {
    <#
      Marcador seguro de perfil Chromium: presença de arquivos de estrutura
      (não é lido conteúdo, apenas existência). Assim um diretório interno com
      nome não padronizado ainda pode ser reconhecido — e um diretório qualquer
      NÃO é aceito só porque tem nome parecido.
    #>
    param([string]$Caminho)
    foreach ($marcador in @('Preferences', 'Secure Preferences', 'History', 'Network', 'Cache')) {
        if (Test-Path -LiteralPath (Join-Path $Caminho $marcador)) { return $true }
    }
    return $false
}

function Get-PerfisGeckoDeProfilesIni {
    <#
      Lê profiles.ini apenas para descobrir DIRETÓRIOS de perfil.
      - IsRelative=1 (ou caminho relativo): aceito quando resolve para dentro da
        raiz reconhecida;
      - caminho absoluto fora da raiz: PROTEGIDO por padrão; só entra se a raiz
        estiver declarada em RaizesNavegadoresPortateis/NavegadoresPortateisConfigurados.
      profiles.ini nunca vira autorização para limpar caminho arbitrário.
    #>
    param([string]$RaizProfiles)

    $encontrados = @()
    $ini = Join-Path (Split-Path $RaizProfiles -Parent) 'profiles.ini'
    if (-not (Test-Path -LiteralPath $ini)) { return $encontrados }

    $linhas = @()
    try { $linhas = @(Get-Content -LiteralPath $ini -ErrorAction Stop) } catch { return $encontrados }

    # 7.2.2 — parser POR SEÇÃO: a seção inteira é lida antes de resolver o
    # caminho, então a ordem textual de IsRelative e Path deixa de importar.
    $secoes = @(); $atual = $null
    foreach ($l in $linhas) {
        $t = $l.Trim()
        if ($t -match '^\[(.+)\]$') {
            if ($atual) { $secoes += $atual }
            $atual = [pscustomobject]@{ Nome = $Matches[1]; IsRelative = $null; Path = $null }
            continue
        }
        if (-not $atual) { continue }
        if ($t -match '^IsRelative\s*=\s*(\d)') { $atual.IsRelative = ($Matches[1] -eq '1'); continue }
        if ($t -match '^Path\s*=\s*(.+)$')      { $atual.Path = $Matches[1].Trim(); continue }
    }
    if ($atual) { $secoes += $atual }

    foreach ($sec in $secoes) {
        if (-not $sec.Path) { continue }
        # Ausente => trata como relativo (padrão do formato) — conservador.
        $relativo = if ($null -eq $sec.IsRelative) { $true } else { $sec.IsRelative }
        $valor = $sec.Path.Replace('/', '\')
        if ($true) {
            if ($relativo) {
                # Relativo à pasta do profiles.ini (…\Firefox), não à pasta Profiles.
                $cand = Join-Path (Split-Path $RaizProfiles -Parent) $valor
                $cn = Get-CaminhoNormalizado $cand
                if ($cn -and (Test-CaminhoSobAncora -Caminho $cn -Ancora (Get-CaminhoNormalizado $RaizProfiles)) -and (Test-Path -LiteralPath $cn)) {
                    $encontrados += $cn
                } elseif ($cn) {
                    Write-Log "profiles.ini: perfil relativo fora da raiz reconhecida — ignorado: $cn" 'SKIP' -SemConsole
                }
            } else {
                $cn = Get-CaminhoNormalizado $valor
                $autorizado = $false
                # item 25 — absoluto é aceito quando cai DENTRO da raiz Gecko já
                # autorizada (mesma pasta Profiles), ...
                if ($cn -and (Test-CaminhoSobAncora -Caminho $cn -Ancora (Get-CaminhoNormalizado $RaizProfiles))) { $autorizado = $true }
                # ... ou sob uma raiz portátil explicitamente configurada.
                if (-not $autorizado) {
                    foreach ($rp in @($Script:RaizesPortateisEfetivas)) {
                        if ($rp -and $cn -and (Test-CaminhoSobAncora -Caminho $cn -Ancora $rp)) { $autorizado = $true; break }
                    }
                }
                if ($autorizado -and (Test-Path -LiteralPath $cn)) { $encontrados += $cn }
                elseif ($cn) { Write-Log "profiles.ini: perfil absoluto fora da raiz autorizada — PROTEGIDO: $cn" 'SKIP' -SemConsole }
            }
        }
    }
    return @($encontrados | Select-Object -Unique)
}

function Get-PerfisDeNavegador {
    <#
      FONTE ÚNICA de enumeração de perfis internos — usada tanto para montar a
      lista branca quanto para limpar. Se as duas usassem regras diferentes,
      voltaria a existir a divergência corrigida na 7.2.1.
      Retorna: Nome, Caminho.
    #>
    param($Alvo)

    $perfis = @()
    $layout = if ($Alvo.PSObject.Properties.Name -contains 'Layout' -and $Alvo.Layout) { $Alvo.Layout } else { 'UserData' }

    foreach ($rb in @($Alvo.Raiz, $Alvo.RaizCache)) {
        if (-not $rb -or -not (Test-Path -LiteralPath $rb)) { continue }

        if ($layout -eq 'PerfilUnico') {
            $perfis += [pscustomobject]@{ Nome = 'perfil único'; Caminho = (Get-CaminhoNormalizado $rb) }
            continue
        }

        if ($layout -eq 'ProfilesIni') {
            try {
                foreach ($d in (Get-ChildItem -LiteralPath $rb -Directory -Force -ErrorAction Stop)) {
                    if (Test-EhReparsePoint $d) { Write-Log "Perfil Gecko ignorado (link): $($d.FullName)" 'SKIP' -SemConsole; continue }
                    $perfis += [pscustomobject]@{ Nome = $d.Name; Caminho = (Get-CaminhoNormalizado $d.FullName) }
                }
            } catch { Write-Log ("Perfis Gecko inacessíveis em {0}: {1}" -f $rb, (Get-ErroDescricao $_)) 'AVISO' }
            foreach ($extra in (Get-PerfisGeckoDeProfilesIni -RaizProfiles $rb)) {
                if (-not ($perfis.Caminho -contains $extra)) {
                    $perfis += [pscustomobject]@{ Nome = (Split-Path $extra -Leaf); Caminho = $extra }
                }
            }
            continue
        }

        # UserData
        try {
            foreach ($d in (Get-ChildItem -LiteralPath $rb -Directory -Force -ErrorAction Stop)) {
                if (Test-EhReparsePoint $d) { Write-Log "Perfil Chromium ignorado (link): $($d.FullName)" 'SKIP' -SemConsole; continue }
                $nomePadrao = ($d.Name -eq 'Default') -or ($d.Name -like 'Profile *') -or
                              ($d.Name -eq 'Guest Profile') -or ($d.Name -eq 'System Profile')
                # Nome padrão OU marcador estrutural: nunca só o nome.
                if ($nomePadrao -or (Test-EhPerfilChromium -Caminho $d.FullName)) {
                    $perfis += [pscustomobject]@{ Nome = $d.Name; Caminho = (Get-CaminhoNormalizado $d.FullName) }
                }
            }
        } catch { Write-Log ("Perfis Chromium inacessíveis em {0}: {1}" -f $rb, (Get-ErroDescricao $_)) 'AVISO' }
    }

    return @($perfis | Sort-Object Caminho -Unique)
}

function Get-CachesDeclaradosDeNavegador {
    <#
      Caminhos EXATOS de cache de um navegador detectado (item 3):
        raiz\<CacheRaiz>            (ShaderCache etc.)
        perfil\<SubpastaCache>      (Cache, Code Cache, GPUCache, ...)
      É esta lista — e não a árvore "User Data" inteira — que entra na lista
      branca. Três barreiras: navegador reconhecido, perfil reconhecido, cache
      declarado.
    #>
    param($Alvo)

    $lista = @()
    foreach ($rb in @($Alvo.Raiz, $Alvo.RaizCache)) {
        if (-not $rb -or -not (Test-Path -LiteralPath $rb)) { continue }
        foreach ($sc in @($Alvo.SubpastasCacheRaiz)) { if ($sc) { $lista += (Join-Path $rb $sc) } }
    }
    foreach ($pi in (Get-PerfisDeNavegador -Alvo $Alvo)) {
        foreach ($sc in @($Alvo.SubpastasCache)) { if ($sc) { $lista += (Join-Path $pi.Caminho $sc) } }
    }
    return @($lista | Where-Object { $_ } | Select-Object -Unique)
}

function Test-NavegadorHabilitado {
    <# Chrome/Edge/Firefox mantêm suas chaves próprias (compatibilidade v7.1.x). #>
    param($Def)
    switch ($Def.Chave) {
        'Chrome'  { return [bool]$Script:Config.LimparChrome }
        'Edge'    { return [bool]$Script:Config.LimparEdge }
        'Firefox' { return [bool]$Script:Config.LimparFirefox }
        default {
            if (-not $Script:Config.LimparOutrosNavegadores) { return $false }
            return ([bool](@($Script:Config.NavegadoresAdicionaisHabilitados) -contains $Def.Chave))
        }
    }
}

function Get-EvidenciaInstalacao {
    <#
      Evidência AUXILIAR de instalação (registro/App Paths). Nunca autoriza
      limpeza sozinha: a autorização vem sempre da raiz de dados comprovada.
    #>
    param($Def)
    foreach ($proc in $Def.Processos) {
        foreach ($hive in @('HKLM:', 'HKCU:')) {
            $k = "$hive\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$proc.exe"
            try { if (Test-Path -LiteralPath $k) { return "App Paths ($proc.exe)" } } catch { }
        }
    }
    return $null
}

function Get-NavegadoresInstalados {
    <#
      Detecção conservadora e orientada pelo catálogo:
        1. para cada perfil do disco, testa as raízes declaradas;
        2. a raiz precisa existir E passar pela validação de cadeia de links;
        3. registro/App Paths entram apenas como evidência auxiliar no log;
        4. portáteis só entram por RaizesNavegadoresPortateis.
      Retorno compatível com a v7.1.1 (Navegador, Familia, UsuarioPasta, Raiz,
      RaizCache, Processo) + campos novos.
    #>
    $achados = @()
    $catalogo = Get-CatalogoNavegadores

    foreach ($p in (Get-PerfisNoDisco)) {
        foreach ($def in $catalogo) {
            if (-not (Test-NavegadorHabilitado -Def $def)) { continue }
            if ($def.RequerRaizExplicita) { continue }

            $evidencia = Get-EvidenciaInstalacao -Def $def

            for ($i = 0; $i -lt $def.RaizesRelativas.Count; $i++) {
                $raiz = Join-Path $p.FullName $def.RaizesRelativas[$i]
                $raizCache = $null
                if ($def.RaizesCacheRelativas.Count -gt 0) {
                    $idx = [Math]::Min($i, $def.RaizesCacheRelativas.Count - 1)
                    $raizCache = Join-Path $p.FullName $def.RaizesCacheRelativas[$idx]
                }

                $existeRaiz  = Test-Path -LiteralPath $raiz
                $existeCache = $raizCache -and (Test-Path -LiteralPath $raizCache)
                if (-not $existeRaiz -and -not $existeCache) { continue }

                # Cadeia de links precisa estar limpa em TODA raiz usada.
                $ok = $true
                foreach ($r in @($raiz, $raizCache)) {
                    if (-not $r -or -not (Test-Path -LiteralPath $r)) { continue }
                    $ancora = Join-Path $p.FullName 'AppData'
                    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $r -Ancora $ancora -Rotulo "$($def.Nome) ($($p.Name))" -ConfirmarResolucao)) { $ok = $false }
                }
                if (-not $ok) {
                    Write-Log "$($def.Nome) ($($p.Name)) — NÃO SUPORTADO/IGNORADO: raiz com link inseguro na cadeia." 'SKIP'
                    continue
                }

                $canal = Split-Path (Split-Path $def.RaizesRelativas[$i] -Parent) -Leaf
                $achados += [pscustomobject]@{
                    Navegador = $def.Chave          # compatibilidade v7.1.1
                    NomeExibicao = $def.Nome
                    Chave = $def.Chave
                    Familia = $def.Familia
                    UsuarioPasta = $p.Name
                    Raiz = $raiz
                    RaizCache = $raizCache
                    Processo = @($def.Processos)[0] # compatibilidade v7.1.1
                    Processos = @($def.Processos)
                    Layout = $def.LayoutPerfis
                    PadroesExecutablePath = @($def.PadroesExecutablePath)
                    Canal = $canal
                    SubpastasCache = $def.SubpastasCache
                    SubpastasCacheRaiz = $def.SubpastasCacheRaiz
                    Portatil = $false
                    Evidencia = $evidencia
                    Suportado = $true
                }
            }
        }
    }

    # ---- Portáteis: somente raízes explicitamente configuradas ----
    # Formato NOVO (NavegadoresPortateisConfigurados) tem precedência: o navegador
    # é declarado, não adivinhado pelo nome da pasta. O formato legado
    # (RaizesNavegadoresPortateis) continua funcionando, com identificação
    # conservadora por nome de pasta e registro de que é legado.
    $entradasPortateis = @()
    foreach ($item in @($Script:Config.NavegadoresPortateisConfigurados)) {
        if (-not $item) { continue }
        $nomeNav = $null; $raizNav = $null
        try { $nomeNav = "$($item.Navegador)"; $raizNav = "$($item.Raiz)" } catch { }
        if (-not $nomeNav -or -not $raizNav) { Write-Log 'NavegadoresPortateisConfigurados: item sem Navegador/Raiz — ignorado.' 'AVISO'; continue }
        $entradasPortateis += [pscustomobject]@{ Chave = $nomeNav; Raiz = $raizNav; Legado = $false }
    }
    $raizesNovas = @($entradasPortateis | ForEach-Object { Get-CaminhoNormalizado $_.Raiz })
    foreach ($raizCfg in @($Script:Config.RaizesNavegadoresPortateis)) {
        if (-not $raizCfg) { continue }
        $rn = Get-CaminhoNormalizado $raizCfg
        if ($rn -and ($raizesNovas -contains $rn)) { continue }   # formato novo prevalece
        $entradasPortateis += [pscustomobject]@{ Chave = $null; Raiz = $raizCfg; Legado = $true }
    }

    foreach ($ent in $entradasPortateis) {
        if (-not (Test-RaizPortatilPermitida -Raiz $ent.Raiz)) { continue }
        $full = Get-CaminhoNormalizado $ent.Raiz

        if ($ent.Legado) {
            Write-Log "RaizesNavegadoresPortateis é FORMATO LEGADO: o navegador será deduzido do nome da pasta. Prefira NavegadoresPortateisConfigurados (Navegador + Raiz)." 'AVISO'
            $def = $catalogo | Where-Object { (Test-NavegadorHabilitado -Def $_) -and ($full -match [regex]::Escape($_.Chave)) } | Select-Object -First 1
        } else {
            $def = $catalogo | Where-Object { $_.Chave -ieq $ent.Chave } | Select-Object -First 1
            if ($def -and -not (Test-NavegadorHabilitado -Def $def)) {
                Write-Log "Portátil '$($ent.Chave)' está desabilitado na configuração — ignorado: $full" 'SKIP'
                continue
            }
        }
        if (-not $def) {
            # Sem definição explícita não há limpeza: layout desconhecido.
            Write-Log "Raiz portátil sem navegador reconhecido no catálogo — NÃO SUPORTADO/IGNORADO: $full" 'SKIP'
            continue
        }
        $Script:RaizesPortateisEfetivas = @(@($Script:RaizesPortateisEfetivas) + @($full) | Select-Object -Unique)
        Write-Log "Navegador portátil habilitado por configuração explícita: $($def.Nome) em $full" 'AVISO'
        $achados += [pscustomobject]@{
            Navegador = $def.Chave; NomeExibicao = ($def.Nome + ' (portátil)'); Chave = $def.Chave
            Familia = $def.Familia; UsuarioPasta = '(portátil)'
            Raiz = $full; RaizCache = $null
            Processo = @($def.Processos)[0]; Processos = @($def.Processos)
            Layout = $def.LayoutPerfis; PadroesExecutablePath = @($def.PadroesExecutablePath); Canal = 'Portátil'
            SubpastasCache = $def.SubpastasCache; SubpastasCacheRaiz = $def.SubpastasCacheRaiz
            Portatil = $true; Evidencia = 'raiz configurada'; Suportado = $true
        }
    }

    return $achados
}

function Test-NavegadorEmUso {
    <# Mantida por compatibilidade: "existe algum processo com este nome?" #>
    param([string]$Processo)
    try { return [bool](Get-Process -Name $Processo -ErrorAction SilentlyContinue) } catch { return $false }
}

function Get-SidsDonosDeProcesso {
    <#
      SIDs proprietários dos processos de um executável (ex.: chrome).
      Retorna:
        Sids       - SIDs distintos que possuem o processo aberto
        Confiavel  - $false se algum dono não pôde ser determinado
      Permite limpar o Chrome do usuário B mesmo com o Chrome do usuário A aberto,
      SEM adivinhar: na dúvida, Confiavel=$false e o chamador ignora.
    #>
    param([Parameter(Mandatory = $true)][string]$Processo)

    $sids = @(); $confiavel = $true; $detalhes = @()
    try {
        $procs = @(Get-CimInstance -ClassName Win32_Process -Filter "Name='$Processo.exe'" -ErrorAction Stop)
    } catch {
        Write-Log ("Não foi possível enumerar processos de {0} ({1})." -f $Processo, (Get-ErroDescricao $_)) 'AVISO'
        return [pscustomobject]@{ Sids = @(); Confiavel = $false }
    }
    if ($procs.Count -eq 0) { return [pscustomobject]@{ Sids = @(); Confiavel = $true } }

    foreach ($pr in $procs) {
        try {
            $o = Invoke-CimMethod -InputObject $pr -MethodName GetOwnerSid -ErrorAction Stop
            if ($o.ReturnValue -eq 0 -and $o.Sid) {
                $sids += $o.Sid
                $detalhes += [pscustomobject]@{ Sid = $o.Sid; ProcessId = $pr.ProcessId; ExecutablePath = $pr.ExecutablePath }
            } else { $confiavel = $false }
        } catch { $confiavel = $false }
    }
    return [pscustomobject]@{ Sids = @($sids | Select-Object -Unique); Confiavel = $confiavel; Detalhes = @($detalhes) }
}

function Get-SidsDonosDeProcessos {
    <#
      Agrega os donos de VÁRIOS executáveis (canais Stable/Beta/Dev do mesmo
      navegador). 7.2.1: quando -RaizesEsperadas é informado e o nome do
      executável é genérico (browser.exe, opera.exe...), o ExecutablePath do
      processo precisa bater com a instalação esperada. Não sendo possível
      comprovar, Confiavel=$false e o chamador poupa TODOS os perfis daquele
      navegador. CommandLine não é lido nem registrado.
    #>
    param([Parameter(Mandatory = $true)][string[]]$Processos,
          [string[]]$RaizesEsperadas = @(),
          [string[]]$PadroesExecutablePath = @())

    $sids = @(); $confiavel = $true; $algumAberto = $false; $ignorados = 0
    $genericos = @('browser', 'opera', 'firefox', 'chromium')

    foreach ($proc in ($Processos | Select-Object -Unique)) {
        $r = Get-SidsDonosDeProcesso -Processo $proc
        if (-not $r.Confiavel) { $confiavel = $false }
        if ($r.Sids.Count -eq 0) { continue }

        $ehGenerico = ($genericos -icontains $proc) -and (@($RaizesEsperadas).Count -gt 0)
        if (-not $ehGenerico) { $algumAberto = $true; $sids += $r.Sids; continue }

        foreach ($d in @($r.Detalhes)) {
            if (-not $d.ExecutablePath) {
                # Sem caminho do executável não dá para provar de quem é o processo.
                $confiavel = $false; $ignorados++
                continue
            }
            # 7.2.2 — comparação contra os PADRÕES DECLARADOS pelo catálogo.
            # A v7.2.1 derivava um fragmento da pasta de DADOS ("Opera Software"),
            # o que não descreve onde o binário fica instalado.
            $bate = $false
            foreach ($padrao in $PadroesExecutablePath) {
                if ($padrao -and ($d.ExecutablePath -like $padrao)) { $bate = $true; break }
            }
            if (-not $bate -and @($PadroesExecutablePath).Count -eq 0) {
                # Sem padrão declarado não há como provar: permanece indeterminado.
                $bate = $false
            }
            if ($bate) { $algumAberto = $true; $sids += $d.Sid }
            else {
                Write-Log ("Processo '{0}.exe' (PID {1}) não corresponde à instalação esperada — proprietário indeterminado." -f $proc, $d.ProcessId) 'DETAL' -SemConsole
                $confiavel = $false; $ignorados++
            }
        }
    }
    if ($ignorados -gt 0) { Write-Log ("{0} processo(s) de nome genérico não puderam ser atribuídos com segurança." -f $ignorados) 'INFO' -SemConsole }
    return [pscustomobject]@{ Sids = @($sids | Select-Object -Unique); Confiavel = $confiavel; AlgumAberto = $algumAberto }
}

function Get-SidDoPerfilPorPasta {
    <# SID do perfil cuja pasta corresponde ao nome informado (via ProfileList). #>
    param([Parameter(Mandatory = $true)][string]$PastaPerfil)
    try {
        $alvo = Get-CaminhoNormalizado (Join-Path $Script:RaizPerfis $PastaPerfil)
        foreach ($p in (Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop)) {
            if ($p.LocalPath -and ((Get-CaminhoNormalizado $p.LocalPath) -ieq $alvo)) { return $p.SID }
        }
    } catch { }
    return $null
}

function Clear-ChromiumCache {
    <#
      Chromium e derivados. Somente subpastas declaradas no catálogo, validadas
      por Test-AlvoDeCacheValido. Layout 'PerfilUnico' (Opera) trata a própria
      raiz como perfil; 'UserData' percorre Default / Profile N.
      Assinatura preservada da v7.1.1.
    #>
    param($Alvo)

    $caches     = if ($Alvo.PSObject.Properties.Name -contains 'SubpastasCache' -and $Alvo.SubpastasCache) { @($Alvo.SubpastasCache) } else { @('Cache', 'Code Cache', 'GPUCache') }
    $cachesRaiz = if ($Alvo.PSObject.Properties.Name -contains 'SubpastasCacheRaiz' -and $Alvo.SubpastasCacheRaiz) { @($Alvo.SubpastasCacheRaiz) } else { @() }
    $layout     = if ($Alvo.PSObject.Properties.Name -contains 'Layout' -and $Alvo.Layout) { $Alvo.Layout } else { 'UserData' }
    $nome       = if ($Alvo.PSObject.Properties.Name -contains 'NomeExibicao' -and $Alvo.NomeExibicao) { $Alvo.NomeExibicao } else { $Alvo.Navegador }
    $parcial    = $false

    # Caches na raiz (ShaderCache etc.), inclusive na raiz de cache separada.
    foreach ($raizBase in @($Alvo.Raiz, $Alvo.RaizCache)) {
        if (-not $raizBase -or -not (Test-Path -LiteralPath $raizBase)) { continue }
        foreach ($sc in $cachesRaiz) {
            $r = Clear-CacheDeNavegador -RaizPerfilInterno $raizBase -SubRelativa $sc -CachesPermitidos $cachesRaiz -Rotulo "$nome $sc ($($Alvo.UsuarioPasta))"
            if ($r.Ignorados -gt 0) { $parcial = $true }
        }
    }

    # Mesma enumeração usada para montar a lista branca (fonte única).
    $raizesPerfil = @(Get-PerfisDeNavegador -Alvo $Alvo)

    Write-Log "$nome ($($Alvo.UsuarioPasta)) — canal '$($Alvo.Canal)': $($raizesPerfil.Count) perfil(is) interno(s)." 'INFO'
    foreach ($pi in $raizesPerfil) {
        foreach ($sc in $caches) {
            $r = Clear-CacheDeNavegador -RaizPerfilInterno $pi.Caminho -SubRelativa $sc -CachesPermitidos $caches -Rotulo "$nome [$($pi.Nome)] $sc ($($Alvo.UsuarioPasta))"
            if ($r.Ignorados -gt 0) { $parcial = $true }
        }
    }
    return $parcial
}

function Clear-FirefoxCache {
    <#
      Gecko (Firefox, Waterfox, LibreWolf, Pale Moon, Tor Browser portátil).
      Nome mantido da v7.1.1 por compatibilidade com os chamadores existentes.
      Preserva places.sqlite, cookies.sqlite, logins.json, key4.db, cert9.db,
      permissions.sqlite, extensions, sessionstore e preferências.
    #>
    param($Alvo)

    $caches = if ($Alvo.PSObject.Properties.Name -contains 'SubpastasCache' -and $Alvo.SubpastasCache) { @($Alvo.SubpastasCache) } else { @('cache2', 'startupCache', 'thumbnails', 'shader-cache', 'OfflineCache', 'jumpListCache') }
    $nome   = if ($Alvo.PSObject.Properties.Name -contains 'NomeExibicao' -and $Alvo.NomeExibicao) { $Alvo.NomeExibicao } else { $Alvo.Navegador }
    $parcial = $false

    # Mesma enumeração usada para montar a lista branca (inclui profiles.ini).
    foreach ($fp in (Get-PerfisDeNavegador -Alvo $Alvo)) {
        foreach ($sc in $caches) {
            $r = Clear-CacheDeNavegador -RaizPerfilInterno $fp.Caminho -SubRelativa $sc -CachesPermitidos $caches -Rotulo "$nome [$($fp.Nome)] $sc ($($Alvo.UsuarioPasta))"
            if ($r.Ignorados -gt 0) { $parcial = $true }
        }
    }
    return $parcial
}

# Lista FECHADA de arquivos que a rotina avançada pode remover. Qualquer outro
# nome — inclusive logins.json, key4.db, cert9.db, prefs.js — é recusado pelo
# motor, mesmo que alguém passe o caminho manualmente.
$Script:ArquivosPessoaisFirefoxAutorizados = @('cookies.sqlite', 'places.sqlite')

function Remove-FirefoxPersonalDataSafely {
    <#
      7.2.2 — motor DEDICADO da limpeza avançada do Firefox.

      Por que existe: Remove-TemporaryItemSafely valida contra a lista branca de
      CACHES (granular desde a 7.2.1). cookies.sqlite e places.sqlite ficam na
      raiz do perfil, não em um cache, então a rotina avançada estava sendo
      bloqueada. Ampliar a lista branca para o perfil inteiro seria o remédio
      errado: autorizaria também logins.json, key4.db e cert9.db.

      Este motor não consulta a lista branca de caches. Ele exige:
        - nome de arquivo na lista FECHADA autorizada;
        - perfil vindo de Get-PerfisDeNavegador (catálogo + profiles.ini);
        - arquivo diretamente dentro daquele perfil (nunca em subpasta);
        - cadeia de ancestrais sem reparse point;
        - arquivo comum (não link, não diretório).
      Qualquer dúvida => não remove e registra o motivo.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$CaminhoPerfil,
        [Parameter(Mandatory = $true)][string]$NomeArquivo,
        [Parameter(Mandatory = $true)]$Alvo
    )

    $res = [pscustomobject]@{ Removido = $false; Falhou = $false; Motivo = '' }

    # 1) nome exato autorizado
    if ($Script:ArquivosPessoaisFirefoxAutorizados -notcontains $NomeArquivo) {
        Write-Log "BLOQUEADO: '$NomeArquivo' não está na lista de dados pessoais autorizados." 'AVISO'
        $res.Motivo = 'nome não autorizado'; return $res
    }
    # 2) contexto: nunca em Corporativo/auditoria/destrutivo travado
    if (-not (Assert-OperationAllowed -Operacao Limpeza)) { $res.Motivo = 'contexto não permite'; return $res }
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -or $Script:Estado.DestrutivoBloqueado) {
        $res.Motivo = 'proibido neste modo'; return $res
    }

    $perfil = Get-CaminhoNormalizado $CaminhoPerfil
    if (-not $perfil) { $res.Motivo = 'perfil não normalizável'; return $res }

    # 3) o perfil precisa ser um dos perfis reconhecidos deste navegador
    $reconhecido = @(Get-PerfisDeNavegador -Alvo $Alvo | ForEach-Object { $_.Caminho })
    if ($reconhecido -notcontains $perfil) {
        Write-Log "BLOQUEADO: '$perfil' não é um perfil Gecko reconhecido deste navegador." 'AVISO'
        $res.Motivo = 'perfil não reconhecido'; return $res
    }

    # 4) arquivo diretamente no perfil (sem subpastas, sem travessia)
    $alvoArq = Get-CaminhoNormalizado (Join-Path $perfil $NomeArquivo)
    if (-not $alvoArq) { $res.Motivo = 'caminho inválido'; return $res }
    if ((Get-CaminhoNormalizado (Split-Path $alvoArq -Parent)) -ine $perfil) {
        Write-Log "BLOQUEADO: '$alvoArq' não está diretamente dentro do perfil." 'AVISO'
        $res.Motivo = 'fora do perfil'; return $res
    }
    if ((Split-Path $alvoArq -Leaf) -cne $NomeArquivo) { $res.Motivo = 'nome divergente'; return $res }
    if (-not (Test-Path -LiteralPath $alvoArq)) { $res.Motivo = 'inexistente'; return $res }

    # 5) cadeia de ancestrais até a raiz de perfis do navegador
    $ancora = Get-CaminhoNormalizado $(if ($Alvo.RaizCache -and (Test-CaminhoSobAncora -Caminho $perfil -Ancora (Get-CaminhoNormalizado $Alvo.RaizCache))) { $Alvo.RaizCache } else { $Alvo.Raiz })
    if (-not $ancora -or -not (Assert-NoUnsafeReparsePointChain -Caminho $alvoArq -Ancora $ancora -Rotulo 'Dados pessoais Firefox' -ConfirmarResolucao)) {
        $res.Falhou = $true; $res.Motivo = 'cadeia insegura'; return $res
    }

    # 6) precisa ser arquivo comum
    $item = $null
    try { $item = Get-Item -LiteralPath $alvoArq -Force -ErrorAction Stop }
    catch { $res.Falhou = $true; $res.Motivo = 'inacessível'; return $res }
    if ($item.PSIsContainer -or (Test-EhReparsePoint $item)) {
        Write-Log "BLOQUEADO: '$alvoArq' é diretório ou link." 'AVISO'
        $res.Motivo = 'não é arquivo comum'; return $res
    }

    $tam = 0.0
    try { $tam = [double]$item.Length } catch { }

    if ($Script:Estado.Simulacao) {
        Write-Log ("[SIMULAÇÃO] DADO PESSOAL seria removido: {0} ({1})" -f $alvoArq, (Format-Bytes $tam)) 'AVISO'
        $Script:Stats.ArquivosRemovidos++
        $res.Removido = $true; return $res
    }
    try {
        Remove-Item -LiteralPath $alvoArq -Force -ErrorAction Stop
        $Script:Stats.ArquivosRemovidos++
        $Script:Stats.EspacoLiberado += $tam
        Write-Log ("DADO PESSOAL removido (autorizado): {0} ({1})" -f $alvoArq, (Format-Bytes $tam)) 'AVISO'
        $res.Removido = $true
    } catch {
        Write-Log ("Dado pessoal NÃO removido: {0} ({1})" -f $alvoArq, (Get-ErroDescricao $_)) 'AVISO'
        $Script:Stats.ArquivosIgnorados++
        $res.Falhou = $true; $res.Motivo = 'falha na remoção'
    }
    return $res
}

function Clear-FirefoxPersonalData {
    <#
      SEÇÃO AVANÇADA — herdada do Limpeza_Total.bat original.
      Remove cookies.sqlite e places.sqlite (HISTÓRICO e FAVORITOS) do Firefox.
      Nunca faz parte da limpeza padrão, de 'Tudo' ou do modo Corporativo.
    #>
    if (-not $Script:Config.LimparDadosPessoaisFirefox) { return }
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        Write-Log 'LimparDadosPessoaisFirefox ignorado: proibido em modo Corporativo não assistido.' 'SKIP'
        Set-StatusModulo 'Dados pessoais Firefox' 'BLOQUEADO'; return
    }
    if ($Script:Estado.DestrutivoBloqueado) {
        Write-Log 'LimparDadosPessoaisFirefox ignorado: operações destrutivas travadas nesta execução.' 'SKIP'
        Set-StatusModulo 'Dados pessoais Firefox' 'BLOQUEADO'; return
    }

    Write-Titulo 'AVANÇADO — DADOS PESSOAIS DO FIREFOX'
    Write-Log 'Serão removidos: cookies.sqlite (cookies e sessões abertas) e places.sqlite (HISTÓRICO e FAVORITOS).' 'AVISO'
    Write-Log 'NÃO são removidos: logins.json, key4.db, cert9.db (senhas e certificados), extensões nem preferências.' 'INFO'

    # Com o Firefox aberto, remoção parcial corromperia o perfil: nunca tentar.
    $donosFx = Get-SidsDonosDeProcessos -Processos @('firefox')
    if ($donosFx.AlgumAberto -or -not $donosFx.Confiavel) {
        Write-Log 'Firefox em execução (ou proprietário indeterminado) — remoção de dados pessoais IGNORADA. Nenhum processo é encerrado.' 'SKIP'
        Set-StatusModulo 'Dados pessoais Firefox' 'IGNORADO'; return
    }

    if (-not $Script:Estado.Simulacao -and -not $NaoPausar -and -not $Silencioso) {
        if ((Read-Host '  Digite CONFIRMAR para remover esses dados (ENTER cancela)') -cne 'CONFIRMAR') {
            Write-Log 'Remoção de dados pessoais do Firefox cancelada pelo operador.' 'OK'
            Set-StatusModulo 'Dados pessoais Firefox' 'IGNORADO'; return
        }
    } elseif (-not $Script:Estado.Simulacao) {
        Write-Log 'Sem operador presente para confirmar — dados pessoais preservados.' 'SKIP'
        Set-StatusModulo 'Dados pessoais Firefox' 'BLOQUEADO'; return
    }

    $tot = 0; $falhas = 0
    # Mesma fonte de perfis usada pela limpeza de cache (catálogo + profiles.ini):
    # se divergissem, "perfil" significaria coisas diferentes nas duas rotinas.
    foreach ($a in (Get-NavegadoresInstalados | Where-Object { $_.Familia -eq 'Gecko' -and $_.Chave -eq 'Firefox' })) {
        $sidDono = if ($a.Portatil) { $null } else { Get-SidDoPerfilPorPasta -PastaPerfil $a.UsuarioPasta }
        if ($sidDono -and ($donosFx.Sids -contains $sidDono)) {
            Write-Log "Perfil $($a.UsuarioPasta) está com o Firefox aberto — dados pessoais preservados." 'SKIP'
            continue
        }
        foreach ($fp in (Get-PerfisDeNavegador -Alvo $a)) {
            foreach ($arq in $Script:ArquivosPessoaisFirefoxAutorizados) {
                $r = Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fp.Caminho -NomeArquivo $arq -Alvo $a
                if ($r.Removido) { $tot++ } elseif ($r.Falhou) { $falhas++ }
            }
        }
    }
    Set-StatusModulo 'Dados pessoais Firefox' $(if ($Script:Estado.Simulacao) { 'SIMULADO' }
                                               elseif ($falhas -gt 0 -and $tot -gt 0) { 'PARCIAL' }
                                               elseif ($falhas -gt 0) { 'FALHOU' }
                                               elseif ($tot -gt 0) { 'CONCLUÍDO' }
                                               else { 'NÃO EXECUTADO' })
}

function Clear-BrowserCaches {
    Write-Titulo 'LIMPEZA DE CACHES DE NAVEGADORES'
    Write-Log 'Senhas, cookies, favoritos, histórico, extensões, sessões e configurações são PRESERVADOS por esta rotina.' 'INFO'

    $alvos = Get-NavegadoresInstalados
    $chaves = @(Get-CatalogoNavegadores | ForEach-Object { $_.Chave })

    if ($alvos.Count -eq 0) {
        Write-Log 'Nenhum navegador suportado encontrado (nenhuma raiz de dados reconhecida).' 'INFO'
        foreach ($n in @('Chrome', 'Edge', 'Firefox')) { Set-StatusModulo $n 'NÃO EXECUTADO' }
        return
    }

    Write-Log ("Navegadores detectados: {0}" -f (($alvos | ForEach-Object { "$($_.NomeExibicao)/$($_.UsuarioPasta)" }) -join ', ')) 'INFO'
    foreach ($a in $alvos) {
        Write-Log ("Detectado: {0} | família {1} | perfil do Windows {2} | canal {3} | raiz {4} | evidência auxiliar: {5}" -f `
            $a.NomeExibicao, $a.Familia, $a.UsuarioPasta, $a.Canal, $a.Raiz, $(if ($a.Evidencia) { $a.Evidencia } else { 'nenhuma' })) 'DETAL' -SemConsole
    }
    foreach ($c in $chaves) {
        if (-not (@($alvos.Chave) -contains $c)) { Set-StatusModulo $c 'NÃO EXECUTADO' }
    }

    $perfisAtivos = Get-PerfisAtivos

    foreach ($nav in $chaves) {
        $doNav = @($alvos | Where-Object { $_.Navegador -eq $nav })
        if ($doNav.Count -eq 0) { Set-StatusModulo $nav 'NÃO EXECUTADO'; continue }

        $procs = @(@($doNav)[0].Processos)
        if (-not $procs -or $procs.Count -eq 0) { $procs = @(@($doNav)[0].Processo) }
        $raizesEsperadas = @(@($doNav) | ForEach-Object { $_.Raiz })
        $padroesExe = @(@($doNav) | ForEach-Object { $_.PadroesExecutablePath } | Where-Object { $_ } | Select-Object -Unique)
        $donos = Get-SidsDonosDeProcessos -Processos $procs -RaizesEsperadas $raizesEsperadas -PadroesExecutablePath $padroesExe
        $emUso = $donos.AlgumAberto -or (@($procs | Where-Object { Test-NavegadorEmUso -Processo $_ }).Count -gt 0)

        if ($emUso -and $Script:Config.IgnorarNavegadoresEmUso -and -not $donos.Confiavel) {
            # Não foi possível saber DE QUEM é o processo: ignora o navegador inteiro.
            Write-Log "$nav em execução e proprietário indeterminado — limpeza ignorada por precaução (nenhum processo é encerrado)." 'SKIP'
            Set-StatusModulo $nav 'IGNORADO'; continue
        }
        if ($emUso) { Write-Log "$nav em execução (processos: $($procs -join ', ') | SIDs distintos: $($donos.Sids.Count)) — nenhum processo será encerrado." 'AVISO' }

        $parcial = $false; $algumIgnorado = $false; $algumLimpo = $false
        foreach ($a in $doNav) {
            # Correlação processo -> SID -> perfil: só o dono do processo é poupado.
            $sidPerfil = if ($a.Portatil) { $null } else { Get-SidDoPerfilPorPasta -PastaPerfil $a.UsuarioPasta }
            $donoAberto = $sidPerfil -and ($donos.Sids -contains $sidPerfil)
            $indeterminado = (-not $sidPerfil)   # portátil também cai aqui: dono não comprovável

            if ($emUso -and $Script:Config.IgnorarNavegadoresEmUso -and ($donoAberto -or $indeterminado)) {
                $motivo = if ($donoAberto) { "o próprio usuário está com o $nav aberto" } else { 'não foi possível confirmar o SID deste perfil' }
                Write-Log "$nav ($($a.UsuarioPasta)) — limpeza ignorada: $motivo." 'SKIP'
                $algumIgnorado = $true
                continue
            }
            if ($perfisAtivos.ContainsKey($a.UsuarioPasta.ToLower())) {
                Write-Log "Perfil ativo detectado ($($a.UsuarioPasta)) — limpeza conservadora; arquivos bloqueados serão preservados." 'INFO'
            }
            $p = if ($a.Familia -eq 'Chromium') { Clear-ChromiumCache -Alvo $a } else { Clear-FirefoxCache -Alvo $a }
            $algumLimpo = $true
            if ($p) { $parcial = $true }
        }
        Set-StatusModulo $nav $(if ($Script:Estado.Simulacao) { 'SIMULADO' }
                                elseif (-not $algumLimpo -and $algumIgnorado) { 'IGNORADO' }
                                elseif ($parcial -or $algumIgnorado) { 'PARCIAL' }
                                else { 'CONCLUÍDO' })
    }

    Clear-FirefoxPersonalData
}

# =============================================================================
#  SEÇÃO 9 — IDENTIDADE E CLASSIFICAÇÃO DE PERFIS
# =============================================================================

# =============================================================================
#  7.3.0 — RELÓGIO INJETÁVEL E INATIVIDADE ÚNICA
# =============================================================================

$Script:RelogioFixoUtc = $null   # SIMULA o relógio de PAREDE nos testes; produção usa UtcNow
# rc3 — ÂNCORA TEMPORAL VALIDADA, um conjunto coerente:
#   Utc          UTC COMPROVADO (sincronização realizada ou desvio medido)
#   Seg          instante MONOTÔNICO em que Utc foi comprovado
#   Origem       'Sincronizacao' | 'Desvio'
#   RunId        execução que produziu a prova
#   ValidoAteSeg fim da validade, em tempo monotônico
# "Agora" validado = Utc + (monotônico atual - Seg). O relógio de parede NUNCA
# recria a âncora (na rc2, a prova de sincronização era reassociada ao UTC do
# momento, de modo que um salto de +2 anos virava referência confiável): ele
# só é COMPARADO com a referência validada, para detectar saltos.
$Script:ReferenciaTempo = $null
# rc4 — CONTINUIDADE durante a coleta de evidência: entre duas leituras
# consecutivas, o relógio de parede precisa avançar o mesmo que o monotônico,
# com no máximo esta diferença (segundos). Cobre agendamento e o ajuste
# gradual (slew) do W32Time; um passo do relógio (manual, W32Time ou
# hipervisor) durante a coleta passa disso e invalida a medição. Avanço normal
# (ex.: 6 s de coleta) e desvios pequenos do relógio continuam aceitos.
$Script:ToleranciaContinuidadeRelogioSeg = 2.0
# rc4 — amostras de desvio vinculadas exigidas para aceitar a medição.
$Script:MinimoAmostrasDesvio = 2

function Get-RelogioParedeUtc {
    <#
      Relógio de PAREDE (UTC do sistema), ainda NÃO comprovado. Único ponto de
      leitura do relógio do sistema para decisões temporais; os testes o
      simulam com $Script:RelogioFixoUtc.
    #>
    if ($Script:RelogioFixoUtc) { return [datetime]$Script:RelogioFixoUtc }
    return [DateTime]::UtcNow
}

function Get-AncoraTemporalCoerente {
    <#
      rc3 — a âncora armazenada, se for DESTA execução e coerente com o relógio
      monotônico (instante da prova não pode estar no futuro); senão $null.
      Não julga validade nem salto — isso é de Get-AvaliacaoAncoraTemporal e
      Test-ReferenciaTemporalVigente.
    #>
    param($Ancora = $Script:ReferenciaTempo, [object]$AgoraSeg = $null, [string]$RunId = $Script:Estado.RunId)
    if (-not $Ancora) { return $null }
    if ($null -eq $AgoraSeg) { $AgoraSeg = Get-SegundosMonotonicos }
    $campos = if ($Ancora -is [System.Collections.IDictionary]) { @($Ancora.Keys) } else { @($Ancora.PSObject.Properties.Name) }
    foreach ($c in 'Utc', 'Seg', 'RunId') { if ($campos -notcontains $c -or $null -eq $Ancora.$c) { return $null } }
    if ("$($Ancora.RunId)" -ne $RunId) { return $null }
    if ([double]$Ancora.Seg -gt ([double]$AgoraSeg + 1)) { return $null }
    return $Ancora
}

function Get-AgoraUtc {
    <#
      Fonte única de "agora" para decisões de inatividade.
      rc3: referência VALIDADA avançada pelo relógio monotônico quando há
      âncora coerente desta execução; senão o relógio de parede — que, sozinho,
      nunca sustenta exclusão por idade (Test-ReferenciaTemporalVigente exige
      âncora coerente, dentro da validade e sem salto).
    #>
    $agoraSeg = Get-SegundosMonotonicos
    $a = Get-AncoraTemporalCoerente -AgoraSeg $agoraSeg
    if ($a) { return ([datetime]$a.Utc).AddSeconds($agoraSeg - [double]$a.Seg) }
    return Get-RelogioParedeUtc
}

function Test-InatividadeExcedida {
    <#
      Comparação ÚNICA de inatividade, usada na seleção, na revalidação e na
      política de 365 dias: UltimoUso < Agora - N dias (estrito).
      Exatamente N dias NÃO excede. Data futura, ausente ou sem fonte
      confiável NUNCA comprova inatividade.
      rc4: sem referência temporal VIGENTE, "agora" seria o relógio de parede
      não comprovado — a idade não é comprovada (SEM_REFERENCIA) e o perfil
      nunca vira inativo, qualquer que seja o relógio do sistema.
      Retorna: Excedida, Codigo, Motivo.
    #>
    param($Uso, [Parameter(Mandatory = $true)][int]$Dias)

    if (-not $Uso -or -not $Uso.TemFonteConfiavel -or -not $Uso.DataConservadora) {
        return [pscustomobject]@{ Excedida = $false; Codigo = 'SEM_FONTE'; Motivo = 'sem fonte confiável de último uso' }
    }
    if (-not (Test-ReferenciaTemporalVigente)) {
        return [pscustomobject]@{ Excedida = $false; Codigo = 'SEM_REFERENCIA'; Motivo = ('idade não comprovada — referência temporal não vigente: {0}' -f $Script:Estado.MotivoReferenciaTemporal) }
    }
    $agora = Get-AgoraUtc
    $ultimo = ([datetime]$Uso.DataConservadora).ToUniversalTime()
    if ($ultimo -gt $agora.AddMinutes(5)) {
        return [pscustomobject]@{ Excedida = $false; Codigo = 'DATA_FUTURA'; Motivo = ('último uso no futuro ({0:u}) — relógio ou dado inconsistente' -f $ultimo) }
    }
    $corte = $agora.AddDays(-$Dias)
    if ($ultimo -lt $corte) {
        return [pscustomobject]@{ Excedida = $true; Codigo = 'EXCEDIDA'; Motivo = ('último uso {0:u} anterior ao corte {1:u}' -f $ultimo, $corte) }
    }
    return [pscustomobject]@{ Excedida = $false; Codigo = 'ABAIXO_LIMITE'; Motivo = ('usado há {0:N2} dia(s) — não ultrapassa {1}' -f ($agora - $ultimo).TotalDays, $Dias) }
}

function Test-ContaLocalAusentePorSid {
    <#
      Confirmação POSITIVA de que não existe conta local com o SID. Erro de
      consulta NÃO significa ausência: devolve $null (indeterminado).
    #>
    param([Parameter(Mandatory = $true)][string]$Sid)
    try {
        $c = @(Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$Sid'" -ErrorAction Stop)
        return ($c.Count -eq 0)
    } catch { return $null }
}

function Test-SidInterno {
    <# SIDs que nunca são contas de usuário excluíveis (sistema, serviço, grupos internos). #>
    param([string]$Sid)
    if (-not $Sid) { return $false }
    if ($Sid -in @('S-1-5-18', 'S-1-5-19', 'S-1-5-20', 'S-1-1-0', 'S-1-5-2', 'S-1-5-4', 'S-1-5-6', 'S-1-5-11')) { return $true }
    return [bool]($Sid -match '^S-1-5-(32|80|82|83|90|96)-')
}

function ConvertTo-PrincipalDependencia {
    <#
      Função PURA (7.4.0): interpreta o texto do principal de um serviço
      (StartName) ou tarefa (Principal.UserId) SEM adivinhar identidade.
        Tipo   : Vazio | Interno | SID | Nome
        Escopo : Local | Dominio | EntraID | Qualquer (nome sem domínio)
      Nomes localizados de contas internas (SISTEMA, SERVIÇO LOCAL...) não são
      listados aqui: são resolvidos para SID e classificados por Test-SidInterno.
    #>
    param([string]$Texto, [string]$Computador = $env:COMPUTERNAME)
    $t = "$Texto".Trim()
    $r = [ordered]@{ Texto = $t; Tipo = 'Nome'; Sid = $null; Dominio = ''; Nome = ''; Escopo = 'Qualquer' }
    if (-not $t) { $r.Tipo = 'Vazio'; return [pscustomobject]$r }
    if ($t -match '^S-1-\d+(-\d+)+$') {
        $r.Sid = $t.ToUpperInvariant()
        $r.Tipo = if (Test-SidInterno $r.Sid) { 'Interno' } else { 'SID' }
        return [pscustomobject]$r
    }
    if ($t -ieq 'LocalSystem') { $r.Tipo = 'Interno'; $r.Sid = 'S-1-5-18'; return [pscustomobject]$r }
    if ($t -match '^(?i)(NT AUTHORITY|AUTORIDADE NT|NT SERVICE|NT VIRTUAL MACHINE|IIS APPPOOL|Window Manager|Font Driver Host)\\') { $r.Tipo = 'Interno'; return [pscustomobject]$r }
    if ($t -match '^([^\\@]+)@([^\\@]+)$') {
        $r.Nome = $Matches[1]; $r.Dominio = $Matches[2]; $r.Escopo = 'Dominio'; return [pscustomobject]$r
    }
    if ($t -match '^([^\\]+)\\([^\\]+)$') {
        $dom = $Matches[1]; $r.Nome = $Matches[2]
        if ($dom -eq '.' -or $dom -ieq $Computador) { $r.Dominio = $Computador; $r.Escopo = 'Local' }
        elseif ($dom -ieq 'AzureAD') { $r.Dominio = 'AzureAD'; $r.Escopo = 'EntraID' }
        else { $r.Dominio = $dom; $r.Escopo = 'Dominio' }
        return [pscustomobject]$r
    }
    $r.Nome = $t; $r.Escopo = 'Qualquer'
    return [pscustomobject]$r
}

function Resolve-PrincipalParaSid {
    <#
      Efeito (consulta LSA): resolve um principal 'Nome' para SID(s).
      Nome sem domínio é AMBÍGUO numa máquina de domínio: são tentadas a conta
      local (COMPUTADOR\nome) e a resolução padrão do LSA, e TODOS os SIDs
      encontrados recebem a dependência (conservador).
    #>
    param([Parameter(Mandatory = $true)]$Principal)
    $tentativas = @()
    switch ($Principal.Escopo) {
        'Local'    { $tentativas = @("$($Principal.Dominio)\$($Principal.Nome)") }
        'EntraID'  { $tentativas = @("AzureAD\$($Principal.Nome)") }
        'Dominio'  { $tentativas = @($(if ($Principal.Texto -match '@') { $Principal.Texto } else { "$($Principal.Dominio)\$($Principal.Nome)" })) }
        default    { $tentativas = @("$env:COMPUTERNAME\$($Principal.Nome)", $Principal.Nome) }
    }
    $sids = @(); $erros = @()
    foreach ($n in $tentativas) {
        try { $sids += (New-Object Security.Principal.NTAccount($n)).Translate([Security.Principal.SecurityIdentifier]).Value }
        catch { $erros += ("{0}: {1}" -f $n, $_.Exception.GetType().Name) }
    }
    $sids = @($sids | Where-Object { $_ } | Select-Object -Unique)
    return [pscustomobject]@{ Sids = $sids; Resolvido = ($sids.Count -gt 0); Erros = $erros }
}

function Get-DependenciasDeContas {
    <#
      7.4.0 — serviços e tarefas agendadas associados às contas POR SID, com
      completude POR FONTE. Corrige a 7.3.0, que comparava só o nome curto
      (sem domínio) e declarava Completo=true quando Get-ScheduledTask não
      existia.
        PorSid        : SID -> descrições das dependências
        Fontes        : Servicos/Tarefas com Disponivel, Consultada, Itens, Erro
        NaoResolvidos : principais que não viraram SID (com o escopo afetado)
        Completo      : todas as fontes consultadas, sem erro, e nenhum principal
                        pendente (rc2: fonte com Erro nunca é "completa")
      Regras: fonte indisponível, com erro ou sem elevação (tarefas de outros
      usuários ficam ocultas) NÃO é "sem dependências"; consulta vazia bem-
      sucedida é válida. Instância de serviço por usuário (<modelo>_<id>, sem
      StartName) roda no contexto da sessão — protegida pela verificação de
      sessão/perfil carregado, não por aqui.
    #>
    $porSid = @{}; $mapa = @{}
    $naoResolvidos = New-Object System.Collections.ArrayList
    $fontes = [ordered]@{
        Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $false; Itens = 0; Erro = $null }
        Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $false; Itens = 0; Erro = $null }
    }
    $registrar = {
        param([string]$Texto, [string]$Descricao, [string]$Fonte)
        $p = ConvertTo-PrincipalDependencia -Texto $Texto
        if ($p.Tipo -eq 'Vazio' -or $p.Tipo -eq 'Interno') { return }
        $sids = @()
        if ($p.Tipo -eq 'SID') { $sids = @($p.Sid) }
        else {
            $res = Resolve-PrincipalParaSid -Principal $p
            if (-not $res.Resolvido) {
                [void]$naoResolvidos.Add([pscustomobject]@{ Fonte = $Fonte; Item = $Descricao; Principal = $Texto; Escopo = $p.Escopo; Erro = (@($res.Erros) -join '; ') })
                return
            }
            $sids = @($res.Sids)
        }
        foreach ($s in $sids) {
            if (Test-SidInterno $s) { continue }
            if (-not $porSid.ContainsKey($s)) { $porSid[$s] = @() }
            $porSid[$s] += $Descricao
            $curto = ($Texto -replace '^[^\\]+\\', '' -replace '@.*$', '').ToLowerInvariant()
            if ($curto) { if (-not $mapa.ContainsKey($curto)) { $mapa[$curto] = @() }; $mapa[$curto] += $Descricao }
        }
    }

    # rc2 — uma fonte só é CONSULTADA depois que TODOS os seus itens foram
    # processados. Na rc1, Consultada=true era gravado logo após a consulta:
    # uma exceção ao resolver/processar um principal deixava Erro preenchido,
    # Consultada=true e Completo=true — inventário "completo" e nenhum motivo
    # de bloqueio. Agora a exceção deixa a fonte NÃO consultada e o Erro diz em
    # que etapa (consulta ou processamento de qual item) ela parou.

    # ---- serviços ----
    $etapa = 'consulta'
    try {
        $svcs = @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop)
        $fontes.Servicos.Itens = $svcs.Count
        $nomesSvc = @($svcs | ForEach-Object { $_.Name })
        foreach ($svc in $svcs) {
            $etapa = "processamento do serviço $($svc.Name)"
            $conta = "$($svc.StartName)".Trim()
            if (-not $conta) {
                if ($svc.Name -match '^(.+)_[0-9a-fA-F]{4,}$' -and ($nomesSvc -contains $Matches[1])) { continue }   # instância por usuário
                [void]$naoResolvidos.Add([pscustomobject]@{ Fonte = 'Servicos'; Item = "serviço $($svc.Name)"; Principal = '(StartName vazio)'; Escopo = 'Qualquer'; Erro = 'conta do serviço não legível' })
                continue
            }
            & $registrar $conta ("serviço {0}" -f $svc.Name) 'Servicos'
        }
        $fontes.Servicos.Consultada = $true
    } catch {
        $fontes.Servicos.Consultada = $false
        $fontes.Servicos.Erro = ('Win32_Service ({0}): {1}' -f $etapa, (Get-ErroDescricao $_))
    }

    # ---- tarefas agendadas ----
    if (-not (Test-ComandoDisponivel -Nome 'Get-ScheduledTask')) {
        $fontes.Tarefas.Disponivel = $false
        $fontes.Tarefas.Erro = 'cmdlet Get-ScheduledTask indisponível nesta edição'
    } elseif (-not (Test-Administrator)) {
        $fontes.Tarefas.Erro = 'sem elevação a enumeração é parcial (tarefas de outros usuários ficam ocultas)'
    } else {
        $etapa = 'consulta'
        try {
            $tarefas = @(Get-ScheduledTask -ErrorAction Stop)
            $fontes.Tarefas.Itens = $tarefas.Count
            foreach ($t in $tarefas) {
                $etapa = "processamento da tarefa $($t.TaskPath)$($t.TaskName)"
                $u = "$($t.Principal.UserId)".Trim()
                if (-not $u) { continue }   # tarefa de GRUPO (GroupId) não pertence a uma conta
                & $registrar $u ("tarefa {0}{1} ({2})" -f $t.TaskPath, $t.TaskName, $t.Principal.LogonType) 'Tarefas'
            }
            $fontes.Tarefas.Consultada = $true
        } catch {
            $fontes.Tarefas.Consultada = $false
            $fontes.Tarefas.Erro = ('Get-ScheduledTask ({0}): {1}' -f $etapa, (Get-ErroDescricao $_))
        }
    }

    # Completo exige toda fonte consultada E sem erro registrado.
    $completo = (@($fontes.Values | Where-Object { -not $_.Consultada -or $_.Erro }).Count -eq 0) -and ($naoResolvidos.Count -eq 0)
    return [pscustomobject]@{ PorSid = $porSid; Fontes = $fontes; NaoResolvidos = @($naoResolvidos); Completo = $completo; Mapa = $mapa }
}

function Get-FonteDoInventario {
    <#
      PURA (rc3): lê uma fonte de um inventário que pode ser dicionário
      (produtor) ou objeto (ex.: lido de JSON). Devolve Existe/Valor — "chave
      ausente" e "chave com valor nulo" são distinguíveis.
    #>
    param($Fontes, [string]$Nome)
    if ($null -eq $Fontes) { return [pscustomobject]@{ Existe = $false; Valor = $null } }
    if ($Fontes -is [System.Collections.IDictionary]) {
        if ($Fontes.Contains($Nome)) { return [pscustomobject]@{ Existe = $true; Valor = $Fontes[$Nome] } }
        return [pscustomobject]@{ Existe = $false; Valor = $null }
    }
    $p = $Fontes.PSObject.Properties[$Nome]
    if ($p) { return [pscustomobject]@{ Existe = $true; Valor = $p.Value } }
    return [pscustomobject]@{ Existe = $false; Valor = $null }
}

function Get-NomesFontesInventario {
    <# PURA (rc3): nomes das fontes presentes (dicionário ou objeto). #>
    param($Fontes)
    if ($null -eq $Fontes) { return @() }
    if ($Fontes -is [System.Collections.IDictionary]) { return @($Fontes.Keys | ForEach-Object { "$_" }) }
    return @($Fontes.PSObject.Properties | ForEach-Object { $_.Name })
}

function Get-BloqueioDependencia {
    <#
      Função PURA (7.4.0): motivos de proteção por dependência para um SID.
        [DEPENDENCIA]       o SID é usado por serviço/tarefa
        [DEPENDENCIA_FONTE] alguma fonte não foi consultada integralmente
                            (afeta TODAS as exclusões)
        [DEPENDENCIA_INDET] principal não resolvido cujo escopo alcança o tipo
                            de identidade (nome sem domínio alcança qualquer um)
      rc2 — o consumidor não confia só em Consultada: fonte com Erro
      registrado, inventário sem nenhuma fonte ou fonte nula também bloqueiam.
      rc3 (QA-03) — contrato EXPLÍCITO: as fontes obrigatórias Servicos e
      Tarefas precisam existir, não ser nulas, estar Disponivel=[bool]$true,
      Consultada=[bool]$true e sem Erro. "Pelo menos uma fonte" não basta (a
      rc2 aceitava Fontes só com Servicos). Tipos são estritos: o texto
      "False" não é consultada. Fonte extra presente passa pelas mesmas
      regras. PorSid precisa ser um dicionário (malformado bloqueia, sem
      exceção).
    #>
    param($Dependencias, [string]$Sid, [string]$Tipo)
    $m = @()
    if (-not $Dependencias -or -not ($Dependencias.PSObject.Properties.Name -contains 'PorSid') -or -not ($Dependencias.PSObject.Properties.Name -contains 'Fontes')) {
        return @('[DEPENDENCIA_FONTE] inventário de dependências não disponível')
    }
    $obrigatorias = @('Servicos', 'Tarefas')
    $nomes = @(Get-NomesFontesInventario -Fontes $Dependencias.Fontes)
    foreach ($n in @($obrigatorias) + @($nomes | Where-Object { $obrigatorias -notcontains $_ })) {
        $e = Get-FonteDoInventario -Fontes $Dependencias.Fontes -Nome $n
        if (-not $e.Existe) { $m += ("[DEPENDENCIA_FONTE] fonte obrigatória '{0}' ausente do inventário" -f $n); continue }
        $f = $e.Valor
        if ($null -eq $f) { $m += ("[DEPENDENCIA_FONTE] fonte '{0}' sem dados" -f $n); continue }
        $campos = @($f.PSObject.Properties.Name)
        $consultada = ($campos -contains 'Consultada') -and ($f.Consultada -is [bool]) -and $f.Consultada
        $disponivel = ($campos -contains 'Disponivel') -and ($f.Disponivel -is [bool]) -and $f.Disponivel
        $erro = if ($campos -contains 'Erro') { "$($f.Erro)" } else { '' }
        if (-not $consultada) { $m += ("[DEPENDENCIA_FONTE] fonte '{0}' não consultada integralmente: {1}" -f $n, $erro) }
        elseif (-not $disponivel) { $m += ("[DEPENDENCIA_FONTE] fonte '{0}' marcada como consultada mas não disponível (dado contraditório ou campo ausente)" -f $n) }
        elseif ($erro) { $m += ("[DEPENDENCIA_FONTE] fonte '{0}' com erro registrado (processamento incompleto): {1}" -f $n, $erro) }
    }
    $porSid = $Dependencias.PorSid
    if ($porSid -isnot [System.Collections.IDictionary]) { $m += '[DEPENDENCIA_FONTE] mapa de dependências por SID ausente ou malformado' }
    elseif ($Sid -and $porSid.Contains($Sid)) {
        $m += ('[DEPENDENCIA] conta usada por: {0}' -f ((@($porSid[$Sid]) | Select-Object -First 3) -join '; '))
    }
    $escopo = switch ($Tipo) { 'Local' { 'Local' } 'Órfão local' { 'Local' } 'Domínio' { 'Dominio' } 'EntraID' { 'EntraID' } default { 'Qualquer' } }
    $afeta = @(@($Dependencias.NaoResolvidos) | Where-Object { $_ -and ($_.Escopo -eq 'Qualquer' -or $escopo -eq 'Qualquer' -or $_.Escopo -eq $escopo) })
    if ($afeta.Count -gt 0) {
        $m += ('[DEPENDENCIA_INDET] principal não resolvido (pode ser esta conta): {0}' -f ((@($afeta) | Select-Object -First 3 | ForEach-Object { "$($_.Item) -> $($_.Principal)" }) -join '; '))
    }
    return @($m)
}

function Get-MachineSid {
    try {
        $c = Get-CimInstance -ClassName Win32_UserAccount -Filter 'LocalAccount=True' -ErrorAction Stop | Select-Object -First 1
        if ($c -and $c.SID -match '^(S-1-5-21-\d+-\d+-\d+)-\d+$') { return $Matches[1] }
    } catch { }
    return $null
}

function Get-MembrosDeGrupo {
    <# Membros diretos de um grupo local, por SID. Lança em caso de falha. #>
    param([Parameter(Mandatory = $true)]$Grupo)
    $q = "ASSOCIATORS OF {Win32_Group.Domain='$($Grupo.Domain)',Name='$($Grupo.Name)'} WHERE ResultClass=Win32_Account"
    return @(Get-CimInstance -Query $q -ErrorAction Stop)
}

# rc8 — grupos LOCAIS internos com privilégio administrativo, além de Administradores
# (S-1-5-32-544): Power Users, Operadores de contas, de servidor, de impressão e de
# backup, Administradores do Hyper-V. Membro direto ou aninhado => [ADMIN].
$Script:SidsGruposPrivilegiados = @('S-1-5-32-547', 'S-1-5-32-548', 'S-1-5-32-549', 'S-1-5-32-550', 'S-1-5-32-551', 'S-1-5-32-578')

function Get-SidsAdministradores {
    <#
      Administradores DIRETOS e INDIRETOS (grupos aninhados).
      Ex.: Administrators -> DOMINIO\Domain Admins -> JOAO  =>  JOAO protegido.

      Retorna:
        Sids            - SIDs de contas administrativas conhecidas
        SidsGrupos      - SIDs de grupos que conferem privilégio administrativo
        Confiavel       - $false se a enumeração direta falhou
        AninhadosCompletos - $false se algum grupo aninhado não pôde ser expandido

      Fail-closed: se Confiavel ou AninhadosCompletos forem $false, nenhum perfil
      é elegível (o motivo é injetado em Test-ProtectedUser).
    #>
    $sids = @(); $grupos = @(); $confiavel = $true; $completo = $true

    try {
        $g = Get-CimInstance -ClassName Win32_Group -Filter "LocalAccount=True AND SID='S-1-5-32-544'" -ErrorAction Stop
        $diretos = @(Get-MembrosDeGrupo -Grupo $g)
    } catch {
        Write-Log ('Não foi possível enumerar o grupo Administradores ({0}). Nenhum perfil será elegível nesta execução.' -f (Get-ErroDescricao $_)) 'AVISO'
        return [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $false; AninhadosCompletos = $false }
    }
    # rc8 — "usuários com privilégios de ADM não devem ser excluídos de forma
    # nenhuma": os demais grupos LOCAIS internos com privilégio administrativo
    # também protegem (direto ou aninhado). Grupo inexistente nesta edição do
    # Windows é ignorado; grupo existente que não pôde ser lido => INDETERMINADO.
    # 7.5 — SidsProtegidosAdicionais que forem GRUPOS locais também são expandidos
    # (conta listada diretamente é tratada por [PROTEGIDO_CONFIG]).
    $extrasCfg = @(if ($Script:Config) { @($Script:Config.SidsProtegidosAdicionais) | Where-Object { $_ -and $Script:SidsGruposPrivilegiados -notcontains $_ -and $_ -ne 'S-1-5-32-544' } })
    foreach ($sidPriv in @($Script:SidsGruposPrivilegiados) + $extrasCfg) {
        $gp = $null
        try { $gp = Get-CimInstance -ClassName Win32_Group -Filter "LocalAccount=True AND SID='$sidPriv'" -ErrorAction Stop }
        catch { $completo = $false; Write-Log ('Grupo privilegiado {0} não pôde ser consultado ({1}). Administrador passa a ser INDETERMINADO — nenhum perfil será elegível.' -f $sidPriv, (Get-ErroDescricao $_)) 'AVISO'; continue }
        if (-not $gp) { continue }
        $grupos += $sidPriv
        try { $diretos += @(Get-MembrosDeGrupo -Grupo $gp) }
        catch { $completo = $false; Write-Log ('Membros do grupo privilegiado {0} ({1}) não puderam ser lidos ({2}). Nenhum perfil será elegível.' -f $gp.Name, $sidPriv, (Get-ErroDescricao $_)) 'AVISO' }
    }

    # Expansão iterativa dos grupos aninhados, com proteção contra ciclos.
    $fila = New-Object System.Collections.Queue
    $visitados = @{}
    foreach ($m in $diretos) {
        if ($m.SID) { $sids += $m.SID }
        if ($m.__CLASS -eq 'Win32_Group' -or $m.CimClass.CimClassName -eq 'Win32_Group') {
            $grupos += $m.SID
            $fila.Enqueue($m)
        }
    }

    $iteracoes = 0
    while ($fila.Count -gt 0 -and $iteracoes -lt 64) {
        $iteracoes++
        $grp = $fila.Dequeue()
        if ($grp.SID -and $visitados.Contains($grp.SID)) { continue }
        if ($grp.SID) { $visitados[$grp.SID] = $true }

        if ($grp.Domain -and $grp.Domain -ne $env:COMPUTERNAME) {
            # Grupo de domínio (ex.: Domain Admins): a expansão depende do AD.
            try {
                $membros = Get-MembrosDeGrupo -Grupo $grp
                foreach ($m in $membros) {
                    if ($m.SID) { $sids += $m.SID }
                    if ($m.CimClass.CimClassName -eq 'Win32_Group') { $grupos += $m.SID; $fila.Enqueue($m) }
                }
                Write-Log ("Grupo aninhado expandido: {0}\{1} ({2} membro(s))." -f $grp.Domain, $grp.Name, $membros.Count) 'DETAL' -SemConsole
            } catch {
                $completo = $false
                Write-Log ("Grupo aninhado NÃO expandido: {0}\{1} ({2}). Administrador passa a ser INDETERMINADO — nenhum perfil será elegível." -f $grp.Domain, $grp.Name, (Get-ErroDescricao $_)) 'AVISO'
            }
            continue
        }
        try {
            $membros = Get-MembrosDeGrupo -Grupo $grp
            foreach ($m in $membros) {
                if ($m.SID) { $sids += $m.SID }
                if ($m.CimClass.CimClassName -eq 'Win32_Group') { $grupos += $m.SID; $fila.Enqueue($m) }
            }
        } catch {
            $completo = $false
            Write-Log ("Grupo local aninhado NÃO expandido: {0} ({1})." -f $grp.Name, (Get-ErroDescricao $_)) 'AVISO'
        }
    }
    if ($iteracoes -ge 64) { $completo = $false; Write-Log 'Expansão de grupos aninhados interrompida por limite de segurança.' 'AVISO' }

    return [pscustomobject]@{
        Sids = @($sids | Where-Object { $_ } | Select-Object -Unique)
        SidsGrupos = @($grupos | Where-Object { $_ } | Select-Object -Unique)
        Confiavel = $confiavel
        AninhadosCompletos = $completo
    }
}

function Get-ContasLocaisMap {
    <#
      Mapa SID -> conta local. 7.3.0: $Script:ContasLocaisCompleto registra se a
      enumeração foi integral. Mapa incompleto NUNCA pode ser usado para
      concluir que uma conta não existe (ex.: classificar como "Órfão local").
    #>
    $mapa = @{}
    $Script:ContasLocaisCompleto = $true
    try {
        foreach ($c in (Get-CimInstance -ClassName Win32_UserAccount -Filter 'LocalAccount=True' -ErrorAction Stop)) {
            $mapa[$c.SID] = [pscustomobject]@{ Nome = $c.Name; Desabilitada = [bool]$c.Disabled; Bloqueada = [bool]$c.Lockout; LastLogon = $null }
        }
    } catch {
        $Script:ContasLocaisCompleto = $false
        Write-Log ('Falha ao ler contas locais: {0}. Classificações que dependem de ausência de conta ficam indeterminadas.' -f (Get-ErroDescricao $_)) 'AVISO'
    }
    if (Get-Command -Name Get-LocalUser -ErrorAction SilentlyContinue) {
        try {
            foreach ($lu in (Get-LocalUser -ErrorAction Stop)) {
                $sid = $lu.SID.Value
                if ($mapa.ContainsKey($sid)) { $mapa[$sid].LastLogon = $lu.LastLogon; $mapa[$sid].Desabilitada = (-not $lu.Enabled) }
                else { $mapa[$sid] = [pscustomobject]@{ Nome = $lu.Name; Desabilitada = (-not $lu.Enabled); Bloqueada = $false; LastLogon = $lu.LastLogon } }
            }
        } catch { Write-Log ('Get-LocalUser falhou: {0}. LastLogon indisponível.' -f (Get-ErroDescricao $_)) 'AVISO' }
    }
    return $mapa
}

function Get-TipoIdentidade {
    <#
      Local | Órfão local | Domínio | EntraID | Indeterminado
      7.3.0: "Órfão local" exige mapa de contas COMPLETO e confirmação positiva,
      por SID, de que a conta não existe. Erro de consulta => Indeterminado.
    #>
    param([string]$Sid, $ContasLocais, [string]$MachineSid)
    if (-not $Sid -or $Sid -notmatch '^S-1-') { return 'Indeterminado' }
    if ($Sid -match '^S-1-12-1')               { return 'EntraID' }
    if ($ContasLocais -and $ContasLocais.ContainsKey($Sid)) { return 'Local' }
    if ($MachineSid -and $Sid.StartsWith("$MachineSid-")) {
        if ($Script:ContasLocaisCompleto -ne $true) { return 'Indeterminado' }
        $ausente = Test-ContaLocalAusentePorSid -Sid $Sid
        if ($ausente -eq $true) { return 'Órfão local' }
        return 'Indeterminado'
    }
    if ($Sid -match '^S-1-5-21-') { return 'Domínio' }
    return 'Indeterminado'
}

function Get-UltimoUsoPerfil {
    <#
      Separa explicitamente fontes CONFIÁVEIS de AUXILIARES.
        Confiáveis : Win32_UserProfile.LastUseTime; LastLogon da conta local.
        Auxiliares : NTUSER.DAT; carimbo da pasta do perfil.
      DataConservadora = mais recente entre confiável e auxiliar — o auxiliar só
      pode tornar o resultado MAIS conservador, nunca comprovar um logon.
    #>
    param($Perfil, $ContasLocais)

    $conf = @(); $aux = @()
    if ($Perfil.LastUseTime) { $conf += [pscustomobject]@{ D = [datetime]$Perfil.LastUseTime; F = 'Win32_UserProfile.LastUseTime' } }
    if ($ContasLocais.ContainsKey($Perfil.SID) -and $ContasLocais[$Perfil.SID].LastLogon) {
        $conf += [pscustomobject]@{ D = [datetime]$ContasLocais[$Perfil.SID].LastLogon; F = 'Conta local (LastLogon)' }
    }
    try {
        $nt = Join-Path $Perfil.LocalPath 'NTUSER.DAT'
        if (Test-Path -LiteralPath $nt) { $aux += [pscustomobject]@{ D = (Get-Item -LiteralPath $nt -Force).LastWriteTime; F = 'NTUSER.DAT' } }
    } catch { }
    try {
        if (Test-Path -LiteralPath $Perfil.LocalPath) { $aux += [pscustomobject]@{ D = (Get-Item -LiteralPath $Perfil.LocalPath -Force).LastWriteTime; F = 'Pasta do perfil' } }
    } catch { }

    $mc = $conf | Sort-Object D -Descending | Select-Object -First 1
    $ma = $aux  | Sort-Object D -Descending | Select-Object -First 1

    $dataConservadora = $null
    if ($mc) { $dataConservadora = $mc.D }
    if ($ma -and (-not $dataConservadora -or $ma.D -gt $dataConservadora)) { $dataConservadora = $ma.D }

    # 7.2.0 — "mais de N dias" é estritamente TotalDays > N.
    #   DiasInatividadeExato : decimal, ÚNICO valor usado para decidir elegibilidade
    #   DiasInatividade      : Floor do exato, usado APENAS para exibição/log
    # O [int] da 7.1.1 arredondava (179,6 virava 180) e tornava elegível um
    # perfil que ainda não havia cruzado o limite.
    $exato = if ($dataConservadora) { ((Get-AgoraUtc) - ([datetime]$dataConservadora).ToUniversalTime()).TotalDays } else { -1 }

    return [pscustomobject]@{
        UltimoUsoConfiavel  = $(if ($mc) { $mc.D } else { $null })
        FonteConfiavel      = $(if ($mc) { $mc.F } else { 'nenhuma' })
        UltimoUsoAuxiliar   = $(if ($ma) { $ma.D } else { $null })
        FonteAuxiliar       = $(if ($ma) { $ma.F } else { 'nenhuma' })
        DataConservadora    = $dataConservadora
        TemFonteConfiavel   = [bool]$mc
        DiasInatividadeExato = $exato
        DiasInatividade     = $(if ($exato -ge 0) { [Math]::Floor($exato) } else { -1 })
    }
}

function Test-ProtectedUser {
    <#
      Motivos de proteção de um perfil para UMA regra (vazio = autorizado).
      7.5 — compõe a DECISÃO ÚNICA, sem regra própria:
        - autorização da regra (Get-DecisaoAutorizacaoExclusao; nomes antigos:
          Manual -> Local180, Inativos365 -> Local365, Inativos9MesesAD -> AD9Meses);
        - proteções NÃO temporais (Get-MotivosProtecaoPerfil), iguais em todas as
          regras — administradores (diretos, aninhados, grupos privilegiados) e
          contas privilegiadas no AD nunca são liberados por configuração;
        - motivos TEMPORAIS da decisão (Get-DecisaoPoliticaPerfil) vistos pela
          regra pedida: [REGRA_EFETIVA] quando outra regra tem precedência.
      -Dias é ignorado (7.5): Local180 e Local365 têm períodos FIXOS.
      Cada motivo começa com um CÓDIGO estável entre colchetes.
    #>
    param($Perfil, $Admins, $ContasLocais, [string]$MachineSid, $Uso, [int]$Dias,
          [ValidateSet('Manual', 'Inativos365', 'Inativos9MesesAD', 'Local180', 'AD9Meses', 'Local365')][string]$Politica = 'Manual',
          $Dependencias = $null,
          # AD9Meses: evidência de Get-EvidenciaAtividadeAD ($null = NÃO consultado);
          # -LimiteUtc mantido por compatibilidade (o limite vem da referência validada).
          [object]$LimiteUtc = $null, $EvidenciaAD = $null,
          # privilégio da conta de DOMÍNIO no AD (Get-PrivilegioContaAD: tokenGroups
          # transitivo + grupo primário; adminCount só é VETO)
          $PrivilegioAD = $null)

    $regra = ConvertTo-RegraPerfil $Politica
    $sid  = $Perfil.SID
    $tipo = Get-TipoIdentidade -Sid $sid -ContasLocais $ContasLocais -MachineSid $MachineSid
    $m = @()
    $m += @((Get-DecisaoAutorizacaoExclusao -Politica $regra -Tipo $tipo).Motivos)
    $avAD = if ($EvidenciaAD) { $EvidenciaAD.Avaliacao } else { $null }
    # adminCount positivo na evidência AD é VETO (nunca prova de ausência de privilégio)
    $priv = $PrivilegioAD
    if ($avAD -and $avAD.PSObject.Properties['Privilegiada'] -and $avAD.Privilegiada -eq $true) {
        $priv = [pscustomobject]@{ Privilegiada = $true; Codigo = 'AD_PRIVILEGIADA'; Motivo = 'adminCount=1 (veto conservador)' }
    }
    $m += @(Get-MotivosProtecaoPerfil -Perfil $Perfil -Admins $Admins -ContasLocais $ContasLocais -MachineSid $MachineSid -Dependencias $Dependencias -Tipo $tipo -PrivilegioAD $priv)
    $ref = Get-ReferenciaTemporalDecisao
    $ev = [pscustomobject]@{ Tipo = $tipo; SemPerfil = $false; Local = (Get-AvaliacaoUsoLocal -Uso $Uso -AgoraUtc $ref.AgoraUtc); AD = $avAD; Protecoes = @() }
    $d = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes ([pscustomobject]@{ ExigirContaADDesabilitada = [bool]$Script:Config.ExigirContaADDesabilitada }) -Escopo $regra
    $m += @(Get-MotivosTemporaisRegra -Decisao $d -Regra $regra)
    return @($m | Select-Object -Unique)
}

function Test-SessaoCorresponde {
    <#
      PURA (rc5): a sessão pertence a esta conta/perfil? Com SID, só o SID
      decide. SEM SID (fonte auxiliar query.exe, nome não resolvido), decide o
      nome: igual ao informado OU pasta de perfil "<nome>.<sufixo>"
      ("joao.EMPRESA", "joao.000"). Só ACRESCENTA proteção. Fonte única de
      Test-ProtectedUser, Get-MotivosContaSemPerfil e Remove-ContaLocalSemPerfil
      (antes a política 365 não comparava nomes e a lista de alvos divergia da
      revalidação).
    #>
    param($Sessao, [string]$Sid, [string]$Nome)
    if (-not $Sessao) { return $false }
    if ("$($Sessao.SID)") { return ([bool]$Sid -and ("$($Sessao.SID)" -eq $Sid)) }
    $u = "$($Sessao.Usuario)".Trim()
    if ($u.Contains('\')) { $u = $u.Substring($u.LastIndexOf('\') + 1) }
    if (-not $u -or -not $Nome) { return $false }
    return (($Nome -ieq $u) -or $Nome.StartsWith($u + '.', [StringComparison]::OrdinalIgnoreCase))
}

function Get-CodigosMotivo {
    <# Extrai os códigos estáveis ([ADMIN], [SESSAO], ...) de uma lista de motivos. #>
    param([string[]]$Motivos)
    return @($Motivos | ForEach-Object { if ($_ -match '^\[([A-Z_]+)\]') { $Matches[1] } } | Select-Object -Unique)
}

function Get-DecisaoAutorizacaoExclusao {
    <#
      AUTORIZAÇÃO CENTRAL E CUMULATIVA de exclusão (7.4.0). Consultada por
      Test-ProtectedUser, Assert-OperationAllowed (Perfil/Conta/Registro),
      Invoke-RevalidacaoImediata e pelas políticas — nenhum ponto de mutação
      decide sozinho. Todas as condições precisam ser verdadeiras:
        1. operações destrutivas não travadas e modo diferente de Auditoria;
        2. trava GLOBAL ExcluirContasLocais=true — vale para TODAS as políticas;
        3. política Inativos365 exige também ExcluirInativos365SemBackup=true;
        4. perfil de domínio exige PermitirRemoverPerfilDominio=true e perfil
           Entra ID exige PermitirRemoverPerfilEntraID=true, em QUALQUER política;
        5. identidade indeterminada nunca é autorizada.
      -Tipo vazio avalia só as travas (usado antes de conhecer a identidade).
      Na 7.3.0 a política 365 retornava "liberado" com a trava global desligada.
    #>
    # 7.5 — aceita as REGRAS (Local180, AD9Meses, Local365) e, por
    # compatibilidade, os nomes antigos: Manual -> Local180, Inativos365 ->
    # Local365, Inativos9MesesAD -> AD9Meses. A decisão é a de Get-AutorizacaoRegra.
    param([ValidateSet('Manual', 'Inativos365', 'Inativos9MesesAD', 'Local180', 'AD9Meses', 'Local365')][string]$Politica = $Script:Estado.PoliticaAtiva,
          [string]$Tipo = '', [switch]$SemPerfil)
    $regra = ConvertTo-RegraPerfil $Politica
    $a = Get-AutorizacaoRegra -Regra $regra -Tipo $Tipo -Config $Script:Config -ModoEfetivo $Script:Estado.ModoEfetivo `
                              -DestrutivoBloqueado ([bool]$Script:Estado.DestrutivoBloqueado) -SemPerfil ([bool]$SemPerfil)
    return [pscustomobject]@{ Autorizado = $a.Autorizado; Motivos = @($a.Motivos); Politica = $Politica; Regra = $regra; Tipo = $Tipo }
}

# 7.5 — nomes antigos das políticas -> regra (nunca o contrário: rótulo novo não
# dispara fluxo antigo). Manual (assistida por DiasInatividade) virou Local180.
$Script:MapaPoliticaLegada = @{ Manual = 'Local180'; Inativos365 = 'Local365'; Inativos9MesesAD = 'AD9Meses' }
$Script:RegrasPerfil = @('Local365', 'AD9Meses', 'Local180')   # ORDEM = PRECEDÊNCIA
$Script:RotulosRegra = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias'; Nenhuma = 'nenhuma' }
$Script:DiasRegraLocal180 = 180    # FIXOS (7.5): não configuráveis — a regra tem o nome do período
$Script:DiasRegraLocal365 = 365

function ConvertTo-RegraPerfil {
    <# PURA (7.5): nome de política antigo ou regra -> regra (Local180 | AD9Meses | Local365). #>
    param([string]$Politica)
    switch ($Politica) {
        'Manual'           { return 'Local180' }
        'Inativos365'      { return 'Local365' }
        'Inativos9MesesAD' { return 'AD9Meses' }
        'Local180'         { return 'Local180' }
        'AD9Meses'         { return 'AD9Meses' }
        'Local365'         { return 'Local365' }
        default            { return 'Local180' }
    }
}

function Get-AutorizacaoRegra {
    <#
      PURA (7.5): AUTORIZAÇÃO CUMULATIVA de UMA regra para um tipo de identidade.
      Todas precisam valer:
        1. operações destrutivas não travadas e modo diferente de Auditoria;
        2. trava GLOBAL ExcluirContasLocais=true;
        3. configuração no formato 7.5 (VersaoConfig >= 2): configuração antiga
           não é consentimento para as regras novas [MIGRACAO];
        4. chave PRÓPRIA da regra (PermitirPoliticaLocal180/AD9Meses/Local365);
        5. Local180: DestinoBackup (backup verificado é obrigatório) e período
           fixo (DiasInatividade legado diferente de 180 bloqueia [MIGRACAO]);
           AD9Meses: só DOMÍNIO; PerfisInativosADSemBackup=false (legado) conflita;
        6. por tipo: Domínio -> PermitirRemoverPerfilDominio; Entra ID ->
           PermitirRemoverPerfilEntraID; Local -> PermitirRemoverContaLocal
           (remove a CONTA e o perfil); identidade indeterminada nunca.
      Nada aqui decide idade, backup ou proteção — só permissão. Regra
      satisfeita e NÃO autorizada é um bloqueio explícito: nunca se tenta
      outra regra (ver Get-DecisaoPoliticaPerfil).
    #>
    param([Parameter(Mandatory = $true)][ValidateSet('Local180', 'AD9Meses', 'Local365')][string]$Regra, [string]$Tipo = '', $Config,
          [string]$ModoEfetivo = 'Interativo', [bool]$DestrutivoBloqueado = $false, [bool]$SemPerfil = $false)
    $m = @()
    if ($DestrutivoBloqueado) { $m += '[DESTRUTIVO] operações destrutivas travadas nesta execução' }
    if ($ModoEfetivo -eq 'Auditoria') { $m += '[DESTRUTIVO] modo Auditoria não altera o sistema' }
    if (-not $Config -or -not $Config.ExcluirContasLocais) { $m += '[TRAVA] trava global ativa (ExcluirContasLocais=false) — nenhuma exclusão em nenhuma política' }
    if ($Config -and [int]$Config.VersaoConfig -lt 2) { $m += '[MIGRACAO] configuração anterior à 7.5 (sem VersaoConfig=2): não vale como consentimento para as regras da 7.5 — só avaliação' }
    switch ($Regra) {
        'Local180' {
            if (-not $Config.PermitirPoliticaLocal180) { $m += '[TRAVA] política Local >180 dias desligada (PermitirPoliticaLocal180=false)' }
            if ([string]::IsNullOrWhiteSpace("$($Config.DestinoBackup)")) { $m += '[BACKUP] a Local >180 dias exige backup verificado: DestinoBackup não configurado' }
            if ($null -ne $Config.DiasInatividade -and [int]$Config.DiasInatividade -ne 180) { $m += ('[MIGRACAO] DiasInatividade={0}: a Local >180 dias tem período FIXO de 180 dias — remova a chave ou use 180' -f $Config.DiasInatividade) }
            if ($SemPerfil) { $m += '[ESCOPO] conta sem perfil: a Local >180 dias só remove perfis (com backup)' }
        }
        'AD9Meses' {
            if (-not $Config.PermitirPoliticaAD9Meses) { $m += '[TRAVA] política AD >9 meses desligada (PermitirPoliticaAD9Meses=false)' }
            if ($Config.PerfisInativosADSemBackup -eq $false) { $m += '[MIGRACAO] PerfisInativosADSemBackup=false (legada) pedia backup, mas a AD >9 meses remove SEM backup — revise a configuração' }
            if ($Tipo -and $Tipo -ne 'Domínio') { $m += ('[ESCOPO] a AD >9 meses só remove perfis de conta de DOMÍNIO (tipo: {0})' -f $Tipo) }
        }
        'Local365' {
            if (-not $Config.PermitirPoliticaLocal365) { $m += '[TRAVA] política Local >365 dias desligada (PermitirPoliticaLocal365=false)' }
        }
    }
    switch ($Tipo) {
        'Domínio'       { if (-not $Config.PermitirRemoverPerfilDominio) { $m += '[DOMINIO] perfil de conta de domínio (PermitirRemoverPerfilDominio=false)' } }
        'EntraID'       { if (-not $Config.PermitirRemoverPerfilEntraID) { $m += '[ENTRA] perfil de conta Microsoft Entra ID (PermitirRemoverPerfilEntraID=false)' } }
        'Local'         { if (-not $Config.PermitirRemoverContaLocal) { $m += '[CONTA_LOCAL] identidade LOCAL: a exclusão remove a CONTA e o perfil — exige PermitirRemoverContaLocal=true' } }
        'Indeterminado' { $m += '[TIPO] tipo de identidade indeterminado' }
    }
    return [pscustomobject]@{ Regra = $Regra; Tipo = $Tipo; Autorizado = ($m.Count -eq 0); Motivos = @($m) }
}

function Get-PermissoesPoliticas {
    <# 7.5 — permissões das TRÊS regras para um tipo (estado atual da execução), no formato de Get-DecisaoPoliticaPerfil. #>
    param([string]$Tipo = '', [bool]$SemPerfil = $false)
    $p = [ordered]@{ ExigirContaADDesabilitada = [bool]$Script:Config.ExigirContaADDesabilitada }
    foreach ($r in $Script:RegrasPerfil) {
        $p[$r] = Get-AutorizacaoRegra -Regra $r -Tipo $Tipo -Config $Script:Config -ModoEfetivo $Script:Estado.ModoEfetivo `
                                      -DestrutivoBloqueado ([bool]$Script:Estado.DestrutivoBloqueado) -SemPerfil $SemPerfil
    }
    return [pscustomobject]$p
}

function Test-TravaExclusaoLiberada {
    <# Travas efetivas para a política em curso (cumulativas; ver Get-DecisaoAutorizacaoExclusao). #>
    param([string]$Tipo = '')
    return [bool](Get-DecisaoAutorizacaoExclusao -Politica $Script:Estado.PoliticaAtiva -Tipo $Tipo).Autorizado
}

function Get-InactiveUsers {
    <#
      7.5 — compatibilidade: levantamento de PERFIS pela AVALIAÇÃO ÚNICA
      (Get-AvaliacaoPerfis), com os campos antigos acrescentados (Perfil,
      Elegivel, Motivo, Admin, DiasInatividade...). Elegivel = Autorizado no
      -Escopo. -Dias é ignorado: a Local >180 dias tem período FIXO.
      -ConsultarAD: atividade e privilégio no AD (somente leitura); sem ele,
      perfis de domínio ficam indeterminados ("não consultado").
    #>
    param([int]$Dias = 180, [ValidateSet('Todas', 'Local180', 'AD9Meses', 'Local365')][string]$Escopo = 'Local180', [switch]$ConsultarAD)
    Write-Titulo ('LEVANTAMENTO DE PERFIS — {0}' -f $(if ($Escopo -eq 'Todas') { 'TODAS AS REGRAS' } else { $Script:RotulosRegra[$Escopo].ToUpperInvariant() }))
    if ($Dias -and $Dias -ne 180) { Write-Log ('Parâmetro de dias {0} ignorado: a Local >180 dias tem período FIXO de 180 dias (7.5).' -f $Dias) 'AVISO' }
    $plano = Get-AvaliacaoPerfis -Escopo $Escopo -ConsultarAD:$ConsultarAD -Origem 'Levantamento'
    if ($plano.Falha) { Set-StatusModulo 'Perfis de usuário' 'FALHOU'; return @() }
    $rows = foreach ($i in @(Get-ItensOrdenadosPlano -Itens @(@($plano.Itens) | Where-Object { -not $_.SemPerfil }))) {
        $cod = @(Get-CodigosMotivo @($i.Motivos))
        $ult = $null
        if ($i.UltimoUsoLocalUtc) { $ult = ([datetime]::Parse($i.UltimoUsoLocalUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)).ToLocalTime() }
        $dias = if ($ult -and $i.Decisao.Datas.AgoraUtc) { [Math]::Floor(([datetime]$i.Decisao.Datas.AgoraUtc - $ult.ToUniversalTime()).TotalDays) } else { -1 }
        $i | Add-Member -Force -PassThru -NotePropertyMembers @{
            Perfil = $i.Caminho; Elegivel = ($i.Estado -eq 'Autorizado')
            Motivo = $(if ($i.Estado -eq 'Autorizado') { 'ELEGÍVEL' } else { (@($i.Motivos) -join ' / ') })
            Admin = $(if ($cod -contains 'ADMIN') { 'SIM' } elseif ($cod -contains 'ADMIN_INDET') { '?' } else { 'NÃO' })
            Carregado = ($cod -contains 'CARREGADO'); ContaLocal = ($i.Tipo -eq 'Local')
            Status = $(switch ($i.Tipo) { 'Local' { 'Conta local' } 'Órfão local' { 'Perfil órfão (sem conta)' } 'Domínio' { 'Conta de domínio' } 'EntraID' { 'Conta Entra ID' } default { 'Identidade indeterminada' } })
            UltimoUsoConfiavel = $ult; FonteConfiavel = $i.FonteLocal; DataConservadora = $ult; DiasInatividade = $dias
        }
    }
    return @($rows)
}

# =============================================================================
#  SEÇÃO 10 — SELEÇÃO, BACKUP E EXCLUSÃO (fail-closed)
# =============================================================================

function Limit-Texto {
    param([string]$Texto, [int]$Max)
    if (-not $Texto) { return '' }
    if ($Texto.Length -le $Max) { return $Texto }
    return $Texto.Substring(0, [Math]::Max(1, $Max - 3)) + '...'
}

function Show-UserTable {
    <#
      7.5 — tabela de candidatos (Add-LinhasTabelaPerfis, pura) com paginação
      "[Página x/y]". Um bloco por SID; motivo completo; -Detalhado mantido
      por compatibilidade (o motivo já é sempre completo).
    #>
    param($Usuarios, [switch]$Detalhado, $Plano = $null, [switch]$Resultado)
    if ($Silencioso) { return }
    $lista = @(ConvertTo-ItensTabela -Itens @($Usuarios))
    $dim = Get-DimensoesConsole
    $l = New-Object System.Collections.ArrayList
    Add-LinhasTabelaPerfis -Destino $l -Itens $lista -Largura $dim.Largura -Resumo $(if ($Plano) { @(Get-ResumoPlanoTexto -Plano $Plano) } else { $null })
    Show-LinhasPaginadas -Linhas $l -Titulo $(if ($Resultado) { 'POLÍTICAS DE PERFIS — RESULTADO' } else { 'POLÍTICAS DE PERFIS — AVALIAÇÃO' })
}

function ConvertTo-ItensTabela {
    <# 7.5 — linhas no formato antigo (Elegivel/Perfil, sem Estado) recebem Estado/Caminho para a tabela única; itens do plano passam intactos. #>
    param([object[]]$Itens = @())
    foreach ($i in @($Itens)) {
        if (-not $i) { continue }
        if (-not $i.PSObject.Properties['Estado']) {
            $i | Add-Member -Force -NotePropertyMembers @{ Estado = $(if ($i.Elegivel) { 'Autorizado' } else { 'Bloqueado' }); Caminho = $i.Perfil; Regra = 'Local180'; Backup = 'Obrigatorio'; EstadoAD = 'NaoConsultado'; Explicacao = 'levantamento anterior à 7.5'; Acao = 'nenhuma' }
        }
        $i
    }
}

function ConvertTo-InteiroNaFaixa {
    <#
      PURA (rc5): texto digitado pelo operador -> [int] dentro de [Min, Max], ou
      $null. Nunca lança: antes, "99999999999" passava no ^\d+$ e o [int]
      derrubava a ferramenta inteira (Configurações não roda sob
      Invoke-ComProtecao) ou reprovava o módulo de perfis.
    #>
    param([string]$Texto, [long]$Min, [long]$Max)
    $t = "$Texto".Trim()
    if ($t -notmatch '^\d{1,18}$') { return $null }
    $n = [long]$t
    if ($n -lt $Min -or $n -gt $Max) { return $null }
    return [int]$n
}

function Expand-Selecao {
    <#
      rc5 — entrada do operador nunca lança nem gera listas gigantes: número
      fora da faixa é descartado e o intervalo é RECORTADO a [1, Max] antes de
      ser expandido (antes "1-2000000000" montava 2 bilhões de itens).
    #>
    param([string]$Texto, [int]$Max)
    $out = New-Object System.Collections.ArrayList
    if ($Max -lt 1) { return @() }
    foreach ($parte in ($Texto -split '[,;\s]+' | Where-Object { $_ })) {
        if ($parte -match '^(\d+)\s*-\s*(\d+)$') {
            $ini = $Matches[1]; $fim = $Matches[2]
            $a = ConvertTo-InteiroNaFaixa -Texto $ini -Min 0 -Max ([int]::MaxValue)
            $b = ConvertTo-InteiroNaFaixa -Texto $fim -Min 0 -Max ([int]::MaxValue)
            if ($null -eq $a -or $a -gt $Max) { continue }                            # início fora da lista
            if ($null -eq $b -or $b -gt $Max) { if ($fim -match '^\d+$') { $b = $Max } else { continue } }   # fim além da lista: recorta
            for ($i = [Math]::Max(1, $a); $i -le $b; $i++) { [void]$out.Add($i) }
        } else {
            $n = ConvertTo-InteiroNaFaixa -Texto $parte -Min 1 -Max $Max
            if ($null -ne $n) { [void]$out.Add($n) }
        }
    }
    return @($out | Select-Object -Unique)
}

function Show-UserSelection {
    <#
      7.5 — seleção na TABELA ÚNICA (mesma numeração, paginada): números e
      intervalos marcam/desmarcam, T todos os autorizados, N nenhum, P/A troca de
      página, C segue para o PLANO, X cancela. Só AUTORIZADO é selecionável:
      regra sem permissão, proteção ou prova ausente nunca entram. Os totais
      com/sem backup da seleção ficam sempre visíveis.
    #>
    param($Usuarios, $Plano = $null)
    $lista = @(Get-ItensOrdenadosPlano -Itens @(ConvertTo-ItensTabela -Itens @($Usuarios)))
    if ($lista.Count -eq 0) { return $null }
    $candidatos = @($lista | Where-Object { $_.Estado -eq 'Autorizado' })
    if ($candidatos.Count -eq 0) {
        Write-Titulo 'NENHUM PERFIL SELECIONÁVEL'
        Show-UserTable -Usuarios $lista -Plano $Plano
        Write-Log 'Nenhum alvo autorizado. Nada será alterado.' 'OK'
        return $null
    }
    $pagina = 0; $msg = $null
    while ($true) {
        $dim = Get-DimensoesConsole
        $l = New-Object System.Collections.ArrayList
        Add-LinhasTabelaPerfis -Destino $l -Itens $lista -Largura $dim.Largura -ComSelecao -Resumo $(if ($Plano) { @(Get-ResumoPlanoTexto -Plano $Plano) } else { $null })
        $marcados = @($lista | Where-Object { $_.Selecionado -and $_.Estado -eq 'Autorizado' })
        $rodape = New-Object System.Collections.ArrayList
        Add-LinhasQuebradas -Destino $rodape -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('Seleção: {0}' -f (Get-TextoTotaisSelecao -Itens $marcados)) -Cor 'Yellow' -Largura $dim.Largura -Recuo 3
        Add-LinhasQuebradas -Destino $rodape -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto '[1,3] marcar  [2-5] intervalo  [T] todos os autorizados  [N] nenhum  [P/A] página  [C] continuar para o plano  [X] cancelar' -Cor 'Padrao' -Largura $dim.Largura -Recuo 3
        if ($msg) { Add-LinhasQuebradas -Destino $rodape -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $msg -Cor 'Yellow' -Largura $dim.Largura -Recuo 3 }
        $msg = $null
        $listaPag = Split-LinhasEmPaginas -Linhas @($l) -Altura ([Math]::Max(8, $dim.Altura - $rodape.Count)) -Largura $dim.Largura -Titulo 'SELEÇÃO DE ALVOS' -Navegacao 'P próxima · A anterior (a seleção continua valendo)'
        $pags = @($listaPag)   # (lista devolvida com ",": atribuir antes de enumerar)
        if ($pagina -ge $pags.Count) { $pagina = $pags.Count - 1 }
        if (-not $Silencioso) { try { Clear-Host } catch { } }
        Write-LinhasTela -Linhas $pags[$pagina]
        Write-LinhasTela -Linhas $rodape
        $op = "$(Read-Host '  Opção')".Trim()
        switch -Regex ($op) {
            '^[Tt]$' { foreach ($u in $candidatos) { $u.Selecionado = $true }; continue }
            '^[Nn]$' { foreach ($u in $lista) { $u.Selecionado = $false }; continue }
            '^[Pp]$' { if ($pagina -lt $pags.Count - 1) { $pagina++ }; continue }
            '^[Aa]$' { if ($pagina -gt 0) { $pagina-- }; continue }
            '^[Xx]$' { Write-Log 'Cancelado pelo operador na tela de seleção.' 'INFO'; $Script:Estado.Cancelado = $true; return $null }
            '^[Cc]$' {
                $sel = @($lista | Where-Object { $_.Selecionado -and $_.Estado -eq 'Autorizado' })
                if ($sel.Count -eq 0) { $msg = 'Nenhum alvo marcado.'; continue }
                return $sel
            }
            default {
                $idx = @(Expand-Selecao -Texto $op -Max $lista.Count)
                if ($idx.Count -eq 0) { $msg = 'Entrada inválida.'; continue }
                foreach ($i in $idx) {
                    $u = $lista[$i - 1]
                    if ($u.Estado -ne 'Autorizado') {
                        $msg = ('[{0}] {1} não é selecionável ({2}): {3}' -f $i, $u.Nome, $u.Estado, @($u.Motivos)[0])
                        Write-Log ("Tentativa de selecionar alvo não autorizado: {0} — {1}" -f $u.Nome, (@($u.Motivos) -join ' / ')) 'SKIP' -SemConsole
                        continue
                    }
                    $u.Selecionado = -not $u.Selecionado
                }
            }
        }
    }
}

function Confirm-UserDeletion {
    <#
      7.5 — PLANO concreto (Add-LinhasPlanoExclusao, puro) e confirmação única
      "EXCLUIR <quantidade>": um bloco por SID com a regra efetiva (e a
      explicação quando veio do AD), as AÇÕES (conta local + perfil aparecem
      as duas), o backup da regra e os totais com/sem backup. Simulação: mostra
      o plano e segue sem alterar nada. Sem operador presente: recusa.
    #>
    param($Selecionados)
    $sel = @(ConvertTo-ItensTabela -Itens @($Selecionados))
    if ($sel.Count -eq 0) { return $false }
    if (($Silencioso -or $NaoPausar) -and -not $Script:Estado.Simulacao) {
        Write-Log 'Confirmação de exclusão sem operador presente — recusada (use -Modo Corporativo com a tarefa explícita).' 'SKIP'
        return $false
    }
    $dim = Get-DimensoesConsole
    $l = New-Object System.Collections.ArrayList
    Add-LinhasPlanoExclusao -Destino $l -Itens $sel -Largura $dim.Largura -DestinoBackup "$($Script:Config.DestinoBackup)" -Simulacao ([bool]$Script:Estado.Simulacao)
    if (-not $Silencioso) { try { Clear-Host } catch { } }
    # 7.5 — título DENTRO da paginação: com várias páginas o paginador limpa a tela antes da 1ª,
    # e um título impresso antes (Write-Titulo) sumia — o plano paginado ficava sem título
    Show-LinhasPaginadas -Linhas $l -Titulo 'PLANO DE EXCLUSÃO — CONFIRA ANTES DE CONFIRMAR'
    if ($Script:Estado.Simulacao) {
        if (-not $NaoPausar -and -not $Silencioso) { Read-Host '  ENTER para continuar a simulação' | Out-Null }
        return $true
    }
    Write-Host '  Operação IRREVERSÍVEL. Não há desfazer.' -ForegroundColor Red
    $esperado = 'EXCLUIR {0}' -f $sel.Count
    $resp = Read-Host ("  Digite exatamente '{0}' para confirmar (ENTER cancela)" -f $esperado)
    if ("$resp".Trim() -cne $esperado) {
        Write-Log 'Exclusão cancelada na confirmação final.' 'OK'
        $Script:Estado.Cancelado = $true
        return $false
    }
    Write-Log ('Confirmação explícita recebida para {0} alvo(s): {1}' -f $sel.Count, (Get-TextoTotaisSelecao -Itens $sel)) 'INFO'
    return $true
}

function Get-ProcessosPorSid {
    <#
      7.3.0 — retorna SEMPRE um objeto:
        Confiavel  : $true só quando todos os donos relevantes foram determinados
        Processos  : @(...) — vazio é "zero processos", não falha
        Erro       : descrição quando Confiavel = $false
      Antes a função devolvia um array vazio pelo pipeline, que chegava ao
      chamador como $null e era confundido com falha de consulta.
      Processo que terminou durante a consulta é ignorado; acesso negado a um
      processo que continua vivo torna o resultado não confiável.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid)

    $lista = New-Object System.Collections.ArrayList
    $procs = $null
    try { $procs = @(Get-CimInstance -ClassName Win32_Process -ErrorAction Stop | Where-Object { $_.ProcessId -gt 4 }) }
    catch {
        return [pscustomobject]@{ Confiavel = $false; Processos = @(); Erro = ('enumeração de processos falhou: {0}' -f (Get-ErroDescricao $_)) }
    }

    $indeterminados = 0
    foreach ($pr in $procs) {
        $dono = $null
        try { $dono = Invoke-CimMethod -InputObject $pr -MethodName GetOwnerSid -ErrorAction Stop }
        catch {
            if (-not (Get-Process -Id $pr.ProcessId -ErrorAction SilentlyContinue)) { continue }   # terminou
            $indeterminados++; continue
        }
        if ($null -eq $dono -or $dono.ReturnValue -ne 0) {
            if (-not (Get-Process -Id $pr.ProcessId -ErrorAction SilentlyContinue)) { continue }
            $indeterminados++; continue
        }
        if ($dono.Sid -eq $Sid) { [void]$lista.Add([pscustomobject]@{ Nome = $pr.Name; ProcessId = $pr.ProcessId }) }
    }

    if ($indeterminados -gt 0) {
        return [pscustomobject]@{ Confiavel = $false; Processos = @($lista); Erro = ('{0} processo(s) vivo(s) com proprietário indeterminado' -f $indeterminados) }
    }
    return [pscustomobject]@{ Confiavel = $true; Processos = @($lista); Erro = $null }
}

function Measure-FolderExact {
    <#
      Medição SEM limite de profundidade, para decidir espaço de backup.
      Diferente de Measure-FolderSafely (que é amostragem para inventário).
      Não segue reparse points (coerente com robocopy /XJ).
      Retorna Exato=$false quando algo ficou inacessível — nesse caso o chamador
      NÃO pode presumir que há espaço suficiente.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [int]$Nivel = 0)

    $res = [pscustomobject]@{ Arquivos = 0; Bytes = 0.0; Inacessiveis = 0; Exato = $true }
    if ($Nivel -gt 64) { $res.Exato = $false; return $res }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Caminho -Force -ErrorAction Stop) }
    catch { $res.Inacessiveis++; $res.Exato = $false; return $res }

    foreach ($f in $filhos) {
        try {
            if (Test-EhReparsePoint $f) { continue }   # robocopy /XJ também ignora
            if ($f.PSIsContainer) {
                $sub = Measure-FolderExact -Caminho $f.FullName -Nivel ($Nivel + 1)
                $res.Arquivos += $sub.Arquivos; $res.Bytes += $sub.Bytes
                $res.Inacessiveis += $sub.Inacessiveis
                if (-not $sub.Exato) { $res.Exato = $false }
            } else { $res.Arquivos++; $res.Bytes += [double]$f.Length }
        } catch { $res.Inacessiveis++; $res.Exato = $false }
    }
    return $res
}

function Get-ManifestoPasta {
    <#
      7.2.0 — manifesto completo (caminho relativo -> tamanho) para comprovar a
      integridade do backup. Sem limite de profundidade; não segue reparse
      points (coerente com robocopy /XJ).
      Completo=$false quando algo ficou inacessível: nesse caso um backup
      obrigatório NÃO pode ser considerado válido.
      7.5 — registra também os arquivos cuja cópia NÃO pode ser comprovada:
        Nuvem          somente na nuvem / sob demanda (atributos Offline,
                       RecallOnOpen, RecallOnDataAccess — ex.: OneDrive);
        Criptografados EFS (a chave do usuário não acompanha a cópia feita pelo
                       administrador: o backup não seria restaurável).
    #>
    param([Parameter(Mandatory = $true)][string]$Raiz, [int]$Nivel = 0, [string]$Base = '')

    $res = [pscustomobject]@{ Itens = @{}; Bytes = 0.0; Arquivos = 0; Inacessiveis = @(); Completo = $true; Nuvem = @(); Criptografados = @() }
    if ($Nivel -gt 64) { $res.Completo = $false; $res.Inacessiveis += "$Base (profundidade excessiva)"; return $res }
    if (-not $Base) { $Base = '' }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Raiz -Force -ErrorAction Stop) }
    catch { $res.Completo = $false; $res.Inacessiveis += ("{0} ({1})" -f $Raiz, (Get-ErroDescricao $_)); return $res }

    foreach ($f in $filhos) {
        $rel = if ($Base) { Join-Path $Base $f.Name } else { $f.Name }
        try {
            if (Test-EhReparsePoint $f) { continue }     # robocopy /XJ ignora
            if ($f.PSIsContainer) {
                $sub = Get-ManifestoPasta -Raiz $f.FullName -Nivel ($Nivel + 1) -Base $rel
                foreach ($k in $sub.Itens.Keys) { $res.Itens[$k] = $sub.Itens[$k] }
                $res.Bytes += $sub.Bytes; $res.Arquivos += $sub.Arquivos
                $res.Inacessiveis += $sub.Inacessiveis
                $res.Nuvem += @($sub.Nuvem); $res.Criptografados += @($sub.Criptografados)
                if (-not $sub.Completo) { $res.Completo = $false }
            } else {
                $at = [int]$f.Attributes
                if (($at -band 0x1000) -or ($at -band 0x40000) -or ($at -band 0x400000)) { $res.Nuvem += $rel }
                if ($at -band 0x4000) { $res.Criptografados += $rel }
                $res.Itens[$rel.ToLowerInvariant()] = [pscustomobject]@{
                    Tamanho = [double]$f.Length
                    ModificadoUtc = $f.LastWriteTimeUtc
                }
                $res.Bytes += [double]$f.Length
                $res.Arquivos++
            }
        } catch {
            $res.Completo = $false
            $res.Inacessiveis += ("{0} ({1})" -f $f.FullName, (Get-ErroDescricao $_))
        }
    }
    return $res
}

function Test-ManifestoEstavel {
    <#
      Compara dois manifestos da MESMA origem, tirados antes e depois da cópia.
      Estável = mesmo conjunto de caminhos, tamanhos e LastWriteTimeUtc.
      (Arquivos que ficaram inacessíveis nas duas leituras não contam como
      mudança, mas já teriam barrado o backup obrigatório antes daqui.)
    #>
    param($A, $B)

    $novos = @(); $sumidos = @(); $alterados = @()
    foreach ($k in $A.Itens.Keys) {
        if (-not $B.Itens.ContainsKey($k)) { $sumidos += $k; continue }
        $ia = $A.Itens[$k]; $ib = $B.Itens[$k]
        if (($ia.Tamanho -ne $ib.Tamanho) -or ($ia.ModificadoUtc -ne $ib.ModificadoUtc)) { $alterados += $k }
    }
    foreach ($k in $B.Itens.Keys) { if (-not $A.Itens.ContainsKey($k)) { $novos += $k } }

    $estavel = ($novos.Count -eq 0) -and ($sumidos.Count -eq 0) -and ($alterados.Count -eq 0)
    return [pscustomobject]@{
        Estavel = $estavel; Novos = $novos; Sumidos = $sumidos; Alterados = $alterados
        Resumo = ("{0} novo(s), {1} removido(s), {2} alterado(s)" -f $novos.Count, $sumidos.Count, $alterados.Count)
    }
}

function Test-IntegridadeBackup {
    <#
      Compara manifesto de origem e destino: caminhos relativos, quantidade e
      tamanho de cada arquivo. Hash SHA-256 opcional
      (VerificarIntegridadeBackupPorHash). Retorna Valido + divergências.
    #>
    param($Origem, $Destino, [string]$CaminhoOrigem, [string]$CaminhoDestino)

    $faltando = @(); $divergentes = @(); $suspeitosPorData = @()
    foreach ($k in $Origem.Itens.Keys) {
        if (-not $Destino.Itens.ContainsKey($k)) { $faltando += $k; continue }
        $o = $Origem.Itens[$k]; $d = $Destino.Itens[$k]
        if ($d.Tamanho -ne $o.Tamanho) {
            $divergentes += ("{0} (origem {1} / destino {2} bytes)" -f $k, $o.Tamanho, $d.Tamanho)
            continue
        }
        # 7.2.2 — tamanho igual não basta. Timestamp fora da tolerância do
        # filesystem (FAT/exFAT arredondam para 2s; SMB pode variar) marca o
        # arquivo para verificação por hash em vez de aceitá-lo em silêncio.
        if ($o.ModificadoUtc -and $d.ModificadoUtc) {
            $delta = [Math]::Abs((($d.ModificadoUtc) - ($o.ModificadoUtc)).TotalSeconds)
            if ($delta -gt 2) { $suspeitosPorData += $k }
        }
    }

    # item 13 — arquivos presentes no destino que não existem na origem.
    # O destino é uma pasta nova por RunId: qualquer extra é inesperado.
    $extras = @()
    foreach ($k in $Destino.Itens.Keys) { if (-not $Origem.Itens.ContainsKey($k)) { $extras += $k } }

    $hashDivergentes = @()
    # Modo estrito: TODOS os arquivos. Sem ele, apenas os suspeitos por data.
    $paraHash = @()
    if ($Script:Config.VerificarIntegridadeBackupPorHash) {
        Write-Log 'Verificação estrita por hash SHA-256 habilitada — todos os arquivos serão comparados (pode demorar).' 'INFO'
        $paraHash = @($Origem.Itens.Keys)
    } elseif ($suspeitosPorData.Count -gt 0) {
        Write-Log ("{0} arquivo(s) com tamanho igual mas data inconsistente — verificação seletiva por hash." -f $suspeitosPorData.Count) 'AVISO'
        $paraHash = @($suspeitosPorData)
    }

    if ($paraHash.Count -gt 0 -and $faltando.Count -eq 0 -and $divergentes.Count -eq 0) {
        foreach ($k in $paraHash) {
            $o = Join-Path $CaminhoOrigem $k
            $d = Join-Path $CaminhoDestino $k
            $ho = Get-HashArquivo -Caminho $o
            $hd = Get-HashArquivo -Caminho $d
            if (-not $ho -or -not $hd -or $ho -ne $hd) { $hashDivergentes += $k }
        }
    }

    # Extras não invalidam sozinhos (o robocopy pode criar metadados), mas são
    # registrados e, acima de um limiar, tratados conservadoramente como sinal
    # de que o destino não representa a origem.
    $extrasDemais = ($extras.Count -gt [Math]::Max(5, [int]($Origem.Arquivos * 0.05)))

    $valido = ($faltando.Count -eq 0) -and ($divergentes.Count -eq 0) -and ($hashDivergentes.Count -eq 0) -and
              ($Destino.Arquivos -ge $Origem.Arquivos) -and (-not $extrasDemais)
    return [pscustomobject]@{
        Valido = $valido; Faltando = $faltando; Divergentes = $divergentes; HashDivergentes = $hashDivergentes
        SuspeitosPorData = $suspeitosPorData
        Extras = $extras; ExtrasDemais = $extrasDemais
        ArquivosOrigem = $Origem.Arquivos; ArquivosDestino = $Destino.Arquivos
        BytesOrigem = $Origem.Bytes; BytesDestino = $Destino.Bytes
    }
}

function Get-InterpretacaoRobocopy {
    <# Interpretação BIT A BIT do código de retorno do robocopy. #>
    param([int]$Codigo)
    if ($Codigo -lt 0) { return [pscustomobject]@{ Falhou = $true; Texto = "código anômalo ($Codigo)" } }
    $t = @()
    if ($Codigo -band 1)  { $t += 'arquivos copiados' }
    if ($Codigo -band 2)  { $t += 'itens extras no destino' }
    if ($Codigo -band 4)  { $t += 'ARQUIVOS DIVERGENTES' }
    if ($Codigo -band 8)  { $t += 'FALHA: itens não copiados' }
    if ($Codigo -band 16) { $t += 'ERRO GRAVE' }
    if ($t.Count -eq 0)   { $t += 'nada a copiar' }
    return [pscustomobject]@{
        Falhou = [bool](($Codigo -band 8) -or ($Codigo -band 16))
        Suspeito = [bool]($Codigo -band 4)
        Texto = ($t -join '; ')
    }
}

function Get-EspacoLivreDestino {
    <#
      Espaço livre do destino. Local -> Win32_LogicalDisk. UNC -> GetDiskFreeSpaceEx
      via Win32_Share não é confiável em toda topologia, então retorna
      Conhecido=$false e o chamador decide (robocopy ainda barra a exclusão).
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho)

    if ($Caminho.StartsWith('\\')) {
        # 1) DriveInfo funciona em alguns provedores SMB
        try {
            $di = New-Object System.IO.DriveInfo($Caminho)
            if ($di.IsReady -and $di.AvailableFreeSpace -gt 0) {
                return [pscustomobject]@{ Bytes = [double]$di.AvailableFreeSpace; Conhecido = $true; Tipo = 'UNC (DriveInfo)' }
            }
        } catch { }
        # 2) Letra mapeada equivalente, quando existir
        try {
            $raizUnc = Get-CaminhoNormalizado $Caminho
            foreach ($m in (Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=4' -ErrorAction Stop)) {
                $prov = Get-CaminhoNormalizado $m.ProviderName
                if ($prov -and $raizUnc -and (Test-CaminhoSobAncora -Caminho $raizUnc -Ancora $prov)) {
                    return [pscustomobject]@{ Bytes = [double]$m.FreeSpace; Conhecido = $true; Tipo = "UNC (mapeado em $($m.DeviceID))" }
                }
            }
        } catch { }
        # 3) Não deu: NUNCA presumir que há espaço.
        return [pscustomobject]@{ Bytes = 0.0; Conhecido = $false; Tipo = 'UNC (espaço desconhecido)' }
    }
    try {
        $raiz = Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($Caminho))
        if ($raiz -match '^([A-Za-z]:)\\$') {
            $unidade = $Matches[1]
            $d = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$unidade'" -ErrorAction Stop
            return [pscustomobject]@{ Bytes = [double]$d.FreeSpace; Conhecido = $true; Tipo = "Local ($($d.FileSystem))" }
        }
    } catch { }
    return [pscustomobject]@{ Bytes = 0.0; Conhecido = $false; Tipo = 'desconhecido' }
}

function Test-BackupDestino {
    <# Todas as validações do item 15 antes de copiar qualquer byte. #>
    param($Usuario, [string]$DestinoRaiz, [double]$TamanhoOrigem)

    if ([string]::IsNullOrWhiteSpace($DestinoRaiz)) { Write-Log 'Backup obrigatório sem DestinoBackup definido.' 'ERRO'; return $null }

    $destN = Get-CaminhoNormalizado $DestinoRaiz
    $perfN = Get-CaminhoNormalizado $Usuario.Perfil
    if (-not $destN) { Write-Log "DestinoBackup inválido: $DestinoRaiz" 'ERRO'; return $null }
    if ($destN -ieq $perfN -or $destN.StartsWith($perfN + '\', [StringComparison]::OrdinalIgnoreCase)) {
        Write-Log 'ABORTADO: o destino do backup está DENTRO do perfil que seria excluído.' 'ERRO'; return $null
    }
    # Contenção inversa: origem dentro do destino criaria recursão de cópia.
    if ($perfN.StartsWith($destN + '\', [StringComparison]::OrdinalIgnoreCase)) {
        Write-Log 'ABORTADO: o perfil de origem está DENTRO do destino do backup (cópia recursiva).' 'ERRO'; return $null
    }
    if (Test-CaminhoCritico $destN) { Write-Log "ABORTADO: destino do backup é uma raiz crítica: $destN" 'ERRO'; return $null }

    # 7.2.2 — destinos impróprios: dentro do perfil de OUTRO usuário, em pasta
    # temporária, dentro do Windows ou em cache — locais sujeitos justamente à
    # limpeza que esta ferramenta faz.
    $raizPerfis = Get-CaminhoNormalizado $Script:RaizPerfis
    if ($raizPerfis -and (Test-CaminhoSobAncora -Caminho $destN -Ancora $raizPerfis)) {
        $meu = Get-CaminhoNormalizado $env:USERPROFILE
        if (-not ($meu -and (Test-CaminhoSobAncora -Caminho $destN -Ancora $meu))) {
            Write-Log "ABORTADO: o destino está dentro do perfil de outro usuário: $destN" 'ERRO'; return $null
        }
        Write-Log "Destino de backup dentro do próprio perfil do operador — permitido, mas não recomendado: $destN" 'AVISO'
    }
    foreach ($impro in @($env:SystemRoot, $env:TEMP, (Join-Path $env:SystemRoot 'Temp'))) {
        $in = Get-CaminhoNormalizado $impro
        if ($in -and (Test-CaminhoSobAncora -Caminho $destN -Ancora $in)) {
            Write-Log "ABORTADO: destino em pasta do Windows ou temporária (sujeita a limpeza automática): $destN" 'ERRO'; return $null
        }
    }
    foreach ($cacheAut in @($Script:CachesNavegadorAutorizados)) {
        if ($cacheAut -and (Test-CaminhoSobAncora -Caminho $destN -Ancora $cacheAut)) {
            Write-Log "ABORTADO: destino dentro de um cache de navegador autorizado para limpeza: $destN" 'ERRO'; return $null
        }
    }
    if ($destN.IndexOfAny([IO.Path]::GetInvalidPathChars()) -ge 0) { Write-Log 'ABORTADO: destino do backup contém caracteres inválidos.' 'ERRO'; return $null }
    if ($destN.StartsWith('\\')) { Write-Log "Destino de backup em rede (UNC): $destN" 'INFO' }

    # 7.4.0 — SIMULAÇÃO não cria pasta nem grava arquivo de teste: valida a
    # cadeia do ancestral existente e informa o que seria criado.
    if ($Script:Estado.Simulacao) {
        $comps = @(Get-ComponentesDoCaminho -Caminho $destN)
        $anc = $null
        for ($i = $comps.Count - 1; $i -ge 0; $i--) { if (Test-Path -LiteralPath $comps[$i]) { $anc = $comps[$i]; break } }
        $raizVol = Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($destN))
        if (-not $anc -or -not (Assert-NoUnsafeReparsePointChain -Caminho $anc -Ancora $raizVol -Rotulo 'Destino do backup (simulação)' -Silenciosa)) {
            Write-Log "[SIMULAÇÃO] Destino do backup inválido ou com link na cadeia: $destN" 'SIM'; return $null
        }
        if (-not (Test-Path -LiteralPath $destN)) { Write-Log "[SIMULAÇÃO] A pasta de backup seria criada: $destN" 'SIM' }
        Write-Log '[SIMULAÇÃO] Teste de escrita e medição de espaço seriam feitos no destino real.' 'SIM'
        $nomeSimulado = ($Usuario.Nome -replace '[^A-Za-z0-9\.\-_]', '_'); if (-not $nomeSimulado) { $nomeSimulado = 'perfil' }
        return (Join-Path $destN ('{0}_{1}_{2}' -f $nomeSimulado, $Script:Estado.Inicio.ToString('yyyyMMdd_HHmmss'), $Script:Estado.RunId))
    }

    try {
        if (-not (New-DiretorioSeguro -Caminho $destN -Rotulo 'Destino do backup')) { return $null }
        $item = Get-Item -LiteralPath $destN -Force -ErrorAction Stop
        if (Test-EhReparsePoint $item) {
            $alvo = Get-AlvoDoLink -Item $item
            Write-Log ("ABORTADO: destino do backup é link/junction -> {0}" -f $(if ($alvo) { $alvo } else { 'alvo desconhecido' })) 'ERRO'
            return $null
        }
    } catch { Write-Log ("ABORTADO: destino do backup inacessível ({0})." -f (Get-ErroDescricao $_)) 'ERRO'; return $null }

    # escrita real
    $teste = Join-Path $destN ('.mw_{0}.tmp' -f $Script:Estado.RunId)
    try {
        Set-Content -LiteralPath $teste -Value 'ok' -Encoding ASCII -ErrorAction Stop
        Remove-Item -LiteralPath $teste -Force -ErrorAction SilentlyContinue
    } catch { Write-Log 'ABORTADO: sem permissão de escrita no destino do backup.' 'ERRO'; return $null }

    # ---- espaço livre × tamanho da origem (com margem de 10%) ----
    # 7.5 — espaço COMPROVADO ou nada: origem de tamanho indeterminado ou espaço
    # livre desconhecido BLOQUEIAM (antes seguiam "com risco", confiando no robocopy).
    $espaco = Get-EspacoLivreDestino -Caminho $destN
    if ($TamanhoOrigem -lt 0) {
        Write-Log 'ABORTADO: tamanho da origem INDETERMINADO (itens inacessíveis) — o espaço necessário não é comprovável.' 'ERRO'
        return $null
    }
    if (-not $espaco.Conhecido) {
        Write-Log ("ABORTADO: espaço livre do destino ({0}) não pôde ser determinado — o backup não é tentado sem espaço comprovado." -f $espaco.Tipo) 'ERRO'
        return $null
    }
    $necessario = $TamanhoOrigem * 1.1
    if ($espaco.Bytes -lt $necessario) {
        Write-Log ("ABORTADO: espaço insuficiente no destino ({0}). Necessário ~{1}, livre {2}." -f $espaco.Tipo, (Format-Bytes $necessario), (Format-Bytes $espaco.Bytes)) 'ERRO'
        return $null
    }
    Write-Log ("Espaço no destino ({0}): livre {1}, necessário ~{2}." -f $espaco.Tipo, (Format-Bytes $espaco.Bytes), (Format-Bytes $necessario)) 'INFO'

    $nomeSeguro = ($Usuario.Nome -replace '[^A-Za-z0-9\.\-_]', '_')
    if (-not $nomeSeguro) { $nomeSeguro = 'perfil' }
    return (Join-Path $destN ('{0}_{1}_{2}' -f $nomeSeguro, $Script:Estado.Inicio.ToString('yyyyMMdd_HHmmss'), $Script:Estado.RunId))
}

function Backup-UserProfile {
    <#
      7.5 — backup VERIFICADO exigido pela regra Local >180 dias (a única que faz
      backup; CriarBackupPerfil é legada e não liga nem desliga nada). TUDO OU
      NADA — qualquer falha devolve $false e o chamador NÃO remove:
        1. origem medida por inteiro (tamanho indeterminado BLOQUEIA) e destino
           validado com ESPAÇO comprovado (espaço desconhecido BLOQUEIA);
        2. arquivos que a cópia não comprova BLOQUEIAM: somente na nuvem (sob
           demanda) e criptografados com EFS;
        3. cópia numa pasta PROVISÓRIA "<destino>.parcial" (nunca mesclada com
           outra existente); manifestos da origem antes/depois (origem estável)
           e comparação origem x cópia (caminho, tamanho, data; hash opcional);
        4. só então a pasta é renomeada para o nome final e o MANIFESTO JSON
           (arquivos, tamanhos, datas, limites) é gravado ao lado; o SHA-256 do
           manifesto vai para o log. Falha: a pasta ".parcial" fica identificada
           como incompleta e nunca é tratada como backup.
      Limites declarados: ACLs e proprietário NÃO são copiados (/COPY:DAT);
      fluxos alternativos (ADS) são copiados pelo robocopy mas não verificados
      pelo manifesto; junções/links não são seguidos (/XJ); restauração só é
      testada em laboratório. Simulação: valida o destino e não copia nada.
    #>
    param($Usuario, [string]$Regra = 'Local180')

    $medida = Measure-FolderExact -Caminho $Usuario.Perfil
    Write-Log ('Origem do backup ({0}): {1} — {2} arquivo(s), {3}{4}' -f $Regra, $Usuario.Perfil, $medida.Arquivos,
        $(if ($medida.Exato) { (Format-Bytes $medida.Bytes) } else { 'TAMANHO INDETERMINADO' }),
        $(if ($medida.Inacessiveis -gt 0) { " ($($medida.Inacessiveis) item(ns) inacessível(is))" } else { '' })) 'INFO'
    if (-not $medida.Exato -and -not $Script:Estado.Simulacao) {
        Write-Log 'Backup BLOQUEADO: o tamanho da origem não pôde ser medido por inteiro (itens inacessíveis) — espaço e integridade não são comprováveis.' 'ERRO'
        return $false
    }
    $destino = Test-BackupDestino -Usuario $Usuario -DestinoRaiz $Script:Config.DestinoBackup -TamanhoOrigem $(if ($medida.Exato) { $medida.Bytes } else { -1 })
    if (-not $destino) { return $false }

    if ($Script:Estado.Simulacao) {
        Write-Log ("[SIMULAÇÃO] Backup verificado seria criado em {0} (RunId {1}); nada foi copiado." -f $destino, $Script:Estado.RunId) 'SIM'
        return $true
    }

    $manOrigem = Get-ManifestoPasta -Raiz $Usuario.Perfil
    if (-not $manOrigem.Completo) {
        Write-Log ("Backup BLOQUEADO: {0} item(ns) da origem estão inacessíveis; a integridade não pode ser comprovada." -f $manOrigem.Inacessiveis.Count) 'ERRO'
        foreach ($i in ($manOrigem.Inacessiveis | Select-Object -First 10)) { Write-Log "Inacessível: $i" 'AVISO' }
        return $false
    }
    if (@($manOrigem.Nuvem).Count) {
        Write-Log ('Backup BLOQUEADO [BACKUP_NUVEM]: {0} arquivo(s) somente na nuvem/sob demanda (ex.: {1}) — a cópia local não comprova o conteúdo. Perfil preservado.' -f @($manOrigem.Nuvem).Count, (@($manOrigem.Nuvem | Select-Object -First 3) -join '; ')) 'ERRO'
        return $false
    }
    if (@($manOrigem.Criptografados).Count) {
        Write-Log ('Backup BLOQUEADO [BACKUP_EFS]: {0} arquivo(s) criptografados com EFS (ex.: {1}) — a cópia feita pelo administrador não seria restaurável. Perfil preservado.' -f @($manOrigem.Criptografados).Count, (@($manOrigem.Criptografados | Select-Object -First 3) -join '; ')) 'ERRO'
        return $false
    }

    $parcial = '{0}.parcial' -f $destino
    if ((Test-Path -LiteralPath $parcial) -or (Test-Path -LiteralPath $destino)) {
        Write-Log ("Backup BLOQUEADO: a pasta de destino ou a provisória já existe ({0}) — nada é mesclado." -f $parcial) 'ERRO'
        return $false
    }
    $inicioUtc = (Get-RelogioParedeUtc).ToString('o')
    Write-Log ("Copiando perfil — origem: {0} | provisória: {1} | RunId: {2} | {3} arquivo(s), {4}" -f `
        $Usuario.Perfil, $parcial, $Script:Estado.RunId, $manOrigem.Arquivos, (Format-Bytes $manOrigem.Bytes)) 'INFO'
    $argsRc = @($Usuario.Perfil, $parcial, '/E', '/XJ', '/COPY:DAT', '/R:1', '/W:1', '/NFL', '/NDL', '/NP', '/NJH')
    $r = Invoke-NativeCommand -Arquivo 'robocopy.exe' -Argumentos $argsRc
    $interp = Get-InterpretacaoRobocopy -Codigo $r.Codigo
    if ($interp.Falhou) {
        Write-Log ("Backup FALHOU — robocopy {0} ({1}). A pasta {2} é INCOMPLETA e não é backup. Nenhuma remoção." -f $r.Codigo, $interp.Texto, $parcial) 'ERRO'
        return $false
    }
    if ($interp.Suspeito) { Write-Log ("robocopy sinalizou divergência (código {0}: {1}) — a validação por manifesto decidirá." -f $r.Codigo, $interp.Texto) 'AVISO' }

    # a origem pode mudar DURANTE a cópia: manifesto A (antes) x B (depois)
    $manOrigemB = Get-ManifestoPasta -Raiz $Usuario.Perfil
    $mudou = Test-ManifestoEstavel -A $manOrigem -B $manOrigemB
    if (-not $mudou.Estavel) {
        Write-Log ("A origem mudou durante a cópia ({0}). Repetindo a cópia uma vez..." -f $mudou.Resumo) 'AVISO'
        $manOrigem = $manOrigemB
        $r = Invoke-NativeCommand -Arquivo 'robocopy.exe' -Argumentos $argsRc
        $interp = Get-InterpretacaoRobocopy -Codigo $r.Codigo
        if ($interp.Falhou) { Write-Log ("Repetição da cópia FALHOU (robocopy {0}: {1}). Pasta {2} INCOMPLETA; nenhuma remoção." -f $r.Codigo, $interp.Texto, $parcial) 'ERRO'; return $false }
        $mudou2 = Test-ManifestoEstavel -A $manOrigem -B (Get-ManifestoPasta -Raiz $Usuario.Perfil)
        if (-not $mudou2.Estavel) { Write-Log ("A origem continua mudando ({0}) — o backup não pode ser considerado atual. Nenhuma remoção." -f $mudou2.Resumo) 'ERRO'; return $false }
        Write-Log 'Segunda cópia concluída com a origem estável.' 'OK'
    }

    $manDest = Get-ManifestoPasta -Raiz $parcial
    $integ = Test-IntegridadeBackup -Origem $manOrigem -Destino $manDest -CaminhoOrigem $Usuario.Perfil -CaminhoDestino $parcial
    Write-Log ('Verificação — arquivos {0} -> {1} | bytes {2} -> {3} | robocopy {4} ({5})' -f $integ.ArquivosOrigem, $integ.ArquivosDestino,
        (Format-Bytes $integ.BytesOrigem), (Format-Bytes $integ.BytesDestino), $r.Codigo, $interp.Texto) 'INFO'
    foreach ($i in ($integ.Faltando | Select-Object -First 10)) { Write-Log "NÃO COPIADO: $i" 'ERRO' }
    foreach ($i in ($integ.Divergentes | Select-Object -First 10)) { Write-Log "DIVERGENTE: $i" 'ERRO' }
    foreach ($i in ($integ.HashDivergentes | Select-Object -First 10)) { Write-Log "HASH DIVERGENTE: $i" 'ERRO' }
    foreach ($i in ($integ.Extras | Select-Object -First 10)) { Write-Log "INESPERADO na cópia: $i" 'AVISO' }
    if (-not $integ.Valido) {
        Write-Log ('Backup INCOMPLETO ou divergente — a pasta {0} NÃO é backup; nenhuma remoção.' -f $parcial) 'ERRO'
        return $false
    }

    # publicação: provisória -> nome final; depois o manifesto
    try { Move-Item -LiteralPath $parcial -Destination $destino -ErrorAction Stop }
    catch { Write-Log ('Backup BLOQUEADO: a cópia verificada não pôde ser publicada ({0}); a pasta {1} continua provisória.' -f (Get-ErroDescricao $_), $parcial) 'ERRO'; return $false }
    if (-not (Test-Path -LiteralPath $destino) -or (Test-Path -LiteralPath $parcial)) { Write-Log 'Backup BLOQUEADO: publicação da cópia não confirmada.' 'ERRO'; return $false }
    $arqMan = '{0}.manifesto.json' -f $destino
    $man = [ordered]@{
        Ferramenta = $Script:AppNome; Versao = $Script:Versao; RunId = $Script:Estado.RunId; Regra = $Regra
        SID = $Usuario.SID; Conta = $Usuario.Nome; Origem = $Usuario.Perfil; Destino = $destino
        InicioUtc = $inicioUtc; FimUtc = (Get-RelogioParedeUtc).ToString('o'); Robocopy = $r.Codigo
        Arquivos = $manOrigem.Arquivos; Bytes = [long]$manOrigem.Bytes
        Verificacao = $(if ($Script:Config.VerificarIntegridadeBackupPorHash) { 'caminho, tamanho e data de cada arquivo + SHA-256 de todos' } else { 'caminho, tamanho e data de cada arquivo (SHA-256 dos suspeitos)' })
        Limites = @('ACLs e proprietário não copiados (/COPY:DAT)', 'fluxos alternativos (ADS) copiados pelo robocopy e não verificados', 'junções e links não seguidos (/XJ)', 'arquivos somente na nuvem e EFS bloqueiam o backup', 'restauração testada só em laboratório')
        Itens = @($manOrigem.Itens.Keys | Sort-Object | ForEach-Object { [pscustomobject]@{ Caminho = $_; Tamanho = [long]$manOrigem.Itens[$_].Tamanho; ModificadoUtc = ([datetime]$manOrigem.Itens[$_].ModificadoUtc).ToString('o') } })
    }
    try {
        Set-Content -LiteralPath $arqMan -Value ($man | ConvertTo-Json -Depth 4) -Encoding UTF8 -ErrorAction Stop
        $hashMan = Get-HashArquivo -Caminho $arqMan
        if (-not $hashMan) { throw 'hash do manifesto indisponível' }
    } catch { Write-Log ('Backup BLOQUEADO: o manifesto não pôde ser gravado/verificado ({0}). Nenhuma remoção.' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }

    $Script:Stats.BackupsCriados++
    Write-Log ('Backup VÁLIDO — {0} arquivo(s), {1}, destino {2}, manifesto {3} (SHA-256 {4}), RunId {5}.' -f `
        $manOrigem.Arquivos, (Format-Bytes $manOrigem.Bytes), $destino, $arqMan, $hashMan, $Script:Estado.RunId) 'OK'
    return $true
}

function Invoke-RevalidacaoImediata {
    <#
      Reconsulta TUDO no instante da exclusão e REFAZ A DECISÃO ÚNICA
      (Get-DecisaoPoliticaPerfil). Dados coletados minutos antes não são
      reaproveitados; AD sem cache. Qualquer divergência => ABORTA o alvo.
      7.5 — -Regra é a regra do PLANO (ou do nome de política antigo): se a
      regra efetiva agora for OUTRA, o alvo é abortado para replanejamento
      ([REPLANEJAR]) — nunca se executa uma regra diferente da confirmada
      (uma remoção confirmada COM backup jamais vira remoção sem backup).
    #>
    param($Usuario, [int]$Dias, [string]$Regra = '')
    if (-not $Regra) { $Regra = ConvertTo-RegraPerfil $Script:Estado.PoliticaAtiva }
    $Regra = ConvertTo-RegraPerfil $Regra
    $rot = $Script:RotulosRegra[$Regra]

    Write-Log ('Revalidando dados críticos no momento da execução (regra {0})...' -f $rot) 'INFO'

    if (-not (Test-Administrator)) { Write-Log 'ABORTADO: privilégios administrativos ausentes agora.' 'ERRO'; return $null }
    $travas = Get-DecisaoAutorizacaoExclusao -Politica $Regra
    if (-not $travas.Autorizado) { Write-Log ("ABORTADO: trava de exclusão ativa para a regra '{0}': {1}" -f $rot, ($travas.Motivos -join ' / ')) 'ERRO'; return $null }
    if ($Script:Estado.DestrutivoBloqueado) { Write-Log 'ABORTADO: operações destrutivas travadas.' 'ERRO'; return $null }

    # 1) contexto atual
    $sidAtual = $null
    try { $sidAtual = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value } catch { }
    if (-not $sidAtual) { Write-Log 'ABORTADO: não foi possível determinar o SID do contexto atual.' 'ERRO'; return $null }
    $Script:Ambiente.UsuarioSID = $sidAtual

    # 2) perfil atual
    $perfil = $null
    try { $perfil = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop } catch { }
    if (-not $perfil) { Write-Log 'ABORTADO: perfil não existe mais (removido por outro processo).' 'AVISO'; return $null }
    if ((Get-CaminhoNormalizado $perfil.LocalPath) -ine (Get-CaminhoNormalizado $Usuario.Perfil)) {
        Write-Log 'ABORTADO: o caminho do perfil mudou desde a seleção.' 'ERRO'; return $null
    }

    # 3) sessões, grupos, contas e identidade — tudo relido agora
    $null = Update-SessoesAmbiente
    $admins       = Get-SidsAdministradores
    $contasLocais = Get-ContasLocaisMap
    $machineSid   = Get-MachineSid
    $tipoAgora    = Get-TipoIdentidade -Sid $Usuario.SID -ContasLocais $contasLocais -MachineSid $machineSid
    if ($tipoAgora -ne $Usuario.Tipo) {
        Write-Log ("ABORTADO: tipo de identidade mudou ({0} -> {1})." -f $Usuario.Tipo, $tipoAgora) 'ERRO'; return $null
    }

    # 3b) evidência temporal: se expirou, é recoletada AGORA; sem ela não há exclusão por idade
    if (-not (Test-ReferenciaTemporalVigente)) {
        Write-Log 'Evidência temporal expirada ou ausente — revalidando o relógio antes da exclusão.' 'INFO'
        $null = Test-ReferenciaTemporal -Perfis @($perfil)
        if (-not (Test-ReferenciaTemporalVigente)) {
            Write-Log ('ABORTADO [RELOGIO]: {0}' -f $Script:Estado.MotivoReferenciaTemporal) 'ERRO'; return $null
        }
    }
    $ref = Get-ReferenciaTemporalDecisao

    # 4) evidências frescas: uso local, proteções e — conta de domínio — AD SEM cache
    $uso = Get-UltimoUsoPerfil -Perfil $perfil -ContasLocais $contasLocais
    $loc = Get-AvaliacaoUsoLocal -Uso $uso -AgoraUtc $ref.AgoraUtc
    $deps = Get-DependenciasDeContas
    $privAD = $null; $evidAD = $null; $limiteUtc = Get-LimiteInatividadeMesesUtc -AgoraUtc ([datetime]$ref.AgoraUtc)
    if ($tipoAgora -eq 'Domínio') { $privAD = Get-PrivilegioContaAD -Sid $Usuario.SID }
    $prot = @(Get-MotivosProtecaoPerfil -Perfil $perfil -Admins $admins -ContasLocais $contasLocais -MachineSid $machineSid -Dependencias $deps -Tipo $tipoAgora -PrivilegioAD $privAD)
    # atividade no AD: a AD >9 meses depende dela e ela PRECEDE a Local >180 dias (a
    # Local >365 dias tem a maior precedência e dispensa a consulta). Alvo já
    # bloqueado por proteção não precisa da consulta — ele é abortado de qualquer forma.
    if ($tipoAgora -eq 'Domínio' -and $Regra -ne 'Local365' -and $prot.Count -eq 0) {
        $evidAD = Get-EvidenciaAtividadeAD -Sid $Usuario.SID -LimiteUtc $limiteUtc -AgoraUtc ([datetime]$ref.AgoraUtc)
    }
    $ev = [pscustomobject]@{ Tipo = $tipoAgora; SemPerfil = $false; Local = $loc; AD = $(if ($evidAD) { $evidAD.Avaliacao } else { $null }); Protecoes = $prot }
    $dec = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes (Get-PermissoesPoliticas -Tipo $tipoAgora) -Escopo $Regra

    # 5) proteção nova (administrador, sessão, processo de dependência...) vem PRIMEIRO no motivo;
    #    depois, mesma decisão do plano? regra diferente => replanejar
    if (@($dec.Protecoes).Count) { Write-Log ("ABORTADO na revalidação: {0}" -f (@($dec.Protecoes) -join ' / ')) 'ERRO'; return $null }
    if ($dec.Regra -ne $Regra) {
        if ($dec.Regra -eq 'Nenhuma') { Write-Log ("ABORTADO na revalidação: a regra {0} não se sustenta mais — {1}" -f $rot, (@($dec.Motivos) -join ' / ')) 'AVISO' }
        else {
            Write-Log ("ABORTADO [REPLANEJAR]: a regra efetiva mudou de {0} para {1} desde a confirmação{2} — reavalie o alvo." -f $rot, $dec.Rotulo,
                $(if ($Regra -eq 'Local180') { ' (uma remoção confirmada COM backup nunca vira remoção sem backup)' } else { '' })) 'AVISO'
        }
        return $null
    }
    if ($dec.Estado -ne 'Autorizado') { Write-Log ("ABORTADO na revalidação: {0}" -f (@($dec.Motivos) -join ' / ')) 'ERRO'; return $null }

    # 6) caminho + ProfileList
    if (-not (Assert-CaminhoPerfil -Caminho $perfil.LocalPath -SidEsperado $Usuario.SID)) { return $null }

    # 7) processos por SID
    $procs = Get-ProcessosPorSid -Sid $Usuario.SID
    if (-not $procs.Confiavel) { Write-Log ('ABORTADO: processos do usuário não verificáveis ({0}).' -f $procs.Erro) 'ERRO'; return $null }

    Write-Log ('Revalidação aprovada ({0}): SID, identidade, privilégios, sessão, caminho, ProfileList e idade conferem{1}.' -f $rot, $(if ($evidAD -or $privAD) { '; AD reconsultado sem cache' } else { '' })) 'OK'
    return [pscustomobject]@{ Perfil = $perfil; Processos = @($procs.Processos); Uso = $uso; Tipo = $tipoAgora; ContasLocais = $contasLocais
                              EvidenciaAD = $evidAD; LimiteUtc = $limiteUtc; Decisao = $dec; PrivilegioAD = $privAD }
}

function Remove-OrphanProfileRegistry {
    param($Usuario)
    $chave = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($Usuario.SID)"

    if (-not (Test-Path -LiteralPath $chave)) { Write-Log 'ProfileList já removida pelo Windows.' 'OK'; return $true }

    $img = $null
    try { $img = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath } catch { }
    $confere = $img -and ((Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($img))) -ieq (Get-CaminhoNormalizado $Usuario.Perfil))

    if (-not $confere)                              { Write-Log "Chave PRESERVADA: ProfileImagePath ('$img') não corresponde ao perfil tratado." 'AVISO'; return $false }
    if (Test-Path -LiteralPath $Usuario.Perfil)     { Write-Log 'Chave PRESERVADA: a pasta do perfil ainda existe (associação não está órfã).' 'AVISO'; return $false }

    if ($Script:Estado.Simulacao) { Write-Log "[SIMULAÇÃO] Chave órfã seria removida: ProfileList\$($Usuario.SID)" 'SIM'; return $true }
    if (-not (Assert-OperationAllowed -Operacao Registro -Tipo $Usuario.Tipo)) { return $false }

    # Revalidação IMEDIATA (as três condições são relidas no instante do Remove-Item)
    try {
        if (-not (Test-Path -LiteralPath $chave)) { Write-Log 'Chave já não existe (removida entre a verificação e a exclusão).' 'OK'; return $true }
        $imgAgora = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath
        $confereAgora = $imgAgora -and ((Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($imgAgora))) -ieq (Get-CaminhoNormalizado $Usuario.Perfil))
        if (-not $confereAgora) { Write-Log 'ABORTADO: ProfileImagePath mudou entre a verificação e a exclusão da chave.' 'ERRO'; return $false }
        if (Test-Path -LiteralPath $Usuario.Perfil) { Write-Log 'ABORTADO: a pasta do perfil reapareceu; a chave não está órfã.' 'ERRO'; return $false }
        $padraoChave = [regex]::Escape("ProfileList\$($Usuario.SID)") + '$'
        if ($chave -notmatch $padraoChave) { Write-Log 'ABORTADO: caminho de chave não corresponde exatamente ao SID tratado.' 'ERRO'; return $false }
    } catch { Write-Log ('ABORTADO: revalidação da chave falhou ({0}).' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }

    try {
        Remove-Item -LiteralPath $chave -Recurse -Force -ErrorAction Stop
        Write-Log "Chave órfã removida (SID conferido, ProfileImagePath conferido, pasta ausente): ProfileList\$($Usuario.SID)" 'OK'
        return $true
    } catch { Write-Log ('Falha ao remover a chave órfã: {0}' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }
}

function Remove-UserProfileControlled {
    <#
      Fluxo completo de exclusão de UM perfil. Qualquer dúvida => aborta.
      7.5 — a REGRA do alvo vem do plano (-Decisao, da decisão única) ou, em
      chamada direta, de -Politica (nomes antigos: Manual -> Local180,
      Inativos365 -> Local365, Inativos9MesesAD -> AD9Meses). Durante a execução
      $Script:Estado.PoliticaAtiva = regra, para que autorização, revalidação e
      Assert-OperationAllowed avaliem as travas DELA. Chamar o executor
      diretamente não pula nada: a decisão é REFEITA do zero antes da primeira
      mutação, depois do backup e na revalidação final; regra diferente da
      confirmada => ABORTA ([REPLANEJAR]). O backup é o da REGRA: Local180
      sempre (falha => nenhuma remoção); AD9Meses e Local365 nunca chamam o
      backup, mesmo com chaves legadas ligadas.
    #>
    param($Usuario, [int]$Dias,
          [ValidateSet('Manual', 'Inativos365', 'Inativos9MesesAD', 'Local180', 'AD9Meses', 'Local365')][string]$Politica = 'Manual',
          $Decisao = $null)

    $regra = if ($Decisao -and $Decisao.Regra -and "$($Decisao.Regra)" -ne 'Nenhuma') { ConvertTo-RegraPerfil "$($Decisao.Regra)" } else { ConvertTo-RegraPerfil $Politica }
    $rotRegra = $Script:RotulosRegra[$regra]
    $politicaAnterior = $Script:Estado.PoliticaAtiva
    $Script:Estado.PoliticaAtiva = $regra
    try {
        Write-Titulo ("EXCLUSÃO: {0} ({1}) — regra {2}" -f $Usuario.Nome, $Usuario.Tipo, $rotRegra)

        if ($regra -eq 'AD9Meses' -and "$($Usuario.Tipo)" -ne 'Domínio') {
            Write-Log ('ABORTADO [ESCOPO]: a política AD só remove perfis de conta de domínio (tipo: {0}).' -f $Usuario.Tipo) 'ERRO'
            $Script:Stats.UsuariosAbortados++; return $false
        }

        $rev = Invoke-RevalidacaoImediata -Usuario $Usuario -Dias $Dias -Regra $regra
        if (-not $rev) { $Script:Stats.UsuariosAbortados++; return $false }

        # ---------- processos ----------
        if ($rev.Processos.Count -gt 0) {
            $amostra = ($rev.Processos | Select-Object -First 8 | ForEach-Object { "$($_.Nome)($($_.ProcessId))" }) -join ', '
            Write-Log ("EXCLUSÃO BLOQUEADA: {0} processo(s) do SID {1}: {2}" -f $rev.Processos.Count, $Usuario.SID, $amostra) 'AVISO'
            # 7.5 — só a Local >180 dias (antiga exclusão assistida, com backup) admite o
            # encerramento forçado, e apenas com operador; as regras SEM backup nunca.
            if ($regra -ne 'Local180') { Write-Log 'As regras sem backup (AD >9 meses, Local >365 dias) NUNCA encerram processos. Perfil preservado.' 'SKIP'; $Script:Stats.UsuariosAbortados++; return $false }

            if (-not $Script:Config.ForcarEncerramentoProcessos) { Write-Log 'ForcarEncerramentoProcessos=false — perfil preservado.' 'SKIP'; $Script:Stats.UsuariosAbortados++; return $false }
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -or $Silencioso -or $NaoPausar) {
                Write-Log 'Sem operador presente — encerramento forçado proibido. Perfil preservado.' 'SKIP'; $Script:Stats.UsuariosAbortados++; return $false
            }

            Write-Host ''
            Write-Host '  Opção avançada: encerrar à força os processos deste usuário?' -ForegroundColor Red
            if ((Read-Host '  Digite ENCERRAR para confirmar') -cne 'ENCERRAR') {
                Write-Log 'Operador optou por não encerrar processos. Perfil preservado.' 'SKIP'; $Script:Stats.UsuariosAbortados++; return $false
            }
            foreach ($pr in $rev.Processos) {
                if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Encerraria {0} (PID {1})" -f $pr.Nome, $pr.ProcessId) 'SIM'; continue }
                try { Stop-Process -Id $pr.ProcessId -Force -ErrorAction Stop; Write-Log ("Processo encerrado: {0} (PID {1})" -f $pr.Nome, $pr.ProcessId) 'INFO' }
                catch { Write-Log ("Processo não encerrado: {0} (PID {1}) — {2}" -f $pr.Nome, $pr.ProcessId, (Get-ErroDescricao $_)) 'AVISO' }
            }
            Start-Sleep -Seconds 3

            # Revalidação COMPLETA pós-encerramento: sessões, Loaded, processos por
            # SID, associação administrativa (inclusive aninhada), perfil e caminho.
            Write-Log 'Revalidando integralmente após o encerramento de processos (sessões, Loaded, processos por SID, administradores, perfil)...' 'INFO'
            $rev = Invoke-RevalidacaoImediata -Usuario $Usuario -Dias $Dias -Regra $regra
            if (-not $rev) { $Script:Stats.UsuariosAbortados++; return $false }
            if ($rev.Processos.Count -gt 0) { Write-Log 'ABORTADO: ainda há processos do usuário após o encerramento.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }
        }

        # ---------- backup: decidido pela REGRA (nunca por chave global) ----------
        # Autorização da regra conferida ANTES de copiar: nada é copiado para uma
        # exclusão que não poderia acontecer (defesa em profundidade).
        if (-not (Assert-OperationAllowed -Operacao Perfil -Tipo $rev.Tipo)) { $Script:Stats.UsuariosAbortados++; return $false }
        $houveBackup = ($regra -eq 'Local180')
        if ($houveBackup) {
            # Local >180 dias: backup VERIFICADO obrigatório; qualquer falha => nenhuma remoção
            if (-not (Backup-UserProfile -Usuario $Usuario -Regra $regra)) {
                Write-Log 'ABORTADO [BACKUP]: a Local >180 dias exige backup verificado e ele não foi concluído. Nenhuma remoção; perfil preservado.' 'ERRO'
                $Script:Stats.UsuariosComFalha++; return $false
            }
        } else {
            Write-Log ('Regra {0}: SEM BACKUP (BackupRealizado=false; sem cópia temporária e sem Lixeira).' -f $rotRegra) 'AVISO'
        }

        # 7.2.0 — o backup pode levar minutos. NADA coletado antes dele é reutilizado:
        # sessão, processo, grupo administrativo, idade, AD, identidade e caminho
        # são reconsultados do zero — e a regra efetiva precisa continuar a mesma.
        if ($houveBackup) {
            Write-Log 'Backup concluído — revalidando integralmente antes de qualquer remoção...' 'INFO'
            $rev = Invoke-RevalidacaoImediata -Usuario $Usuario -Dias $Dias -Regra $regra
            if (-not $rev) { Write-Log 'ABORTADO após o backup: o estado da máquina mudou. Perfil preservado.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }
            if ($rev.Processos.Count -gt 0) { Write-Log 'ABORTADO após o backup: surgiram processos do usuário. Perfil preservado.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }
        }

        # Revalidação FINAL, imediatamente antes da primeira operação destrutiva.
        $rev = Invoke-RevalidacaoImediata -Usuario $Usuario -Dias $Dias -Regra $regra
        if (-not $rev) { $Script:Stats.UsuariosAbortados++; return $false }
        if ($rev.Processos.Count -gt 0) { Write-Log 'ABORTADO: processos do usuário na revalidação final.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }

        # ---------- conta local (somente identidades locais) ----------
        # FLUXO OBRIGATÓRIO (7.1.1): para identidade Local, o perfil só pode ser
        # removido DEPOIS de comprovada a remoção da conta. Se a conta permanecer,
        # abortar preserva os dados do usuário, que continuaria conseguindo logar.
        $contaRemovida = $true
        $identidadeCorporativaPreservada = $true

        # 7.4.0 — autorização central com o TIPO revalidado, antes da primeira
        # operação destrutiva de QUALQUER identidade (domínio/Entra inclusive).
        if (-not (Assert-OperationAllowed -Operacao Perfil -Tipo $rev.Tipo)) { $Script:Stats.UsuariosAbortados++; return $false }

        if ($rev.Tipo -eq 'Local') {
            if (-not (Assert-OperationAllowed -Operacao Conta -Tipo 'Local')) { $Script:Stats.UsuariosAbortados++; return $false }

            if ($Script:Estado.Simulacao) {
                Write-Log "[SIMULAÇÃO] Conta local seria removida: $($Usuario.Nome)" 'SIM'
                Write-Log '[SIMULAÇÃO] A confirmação de remoção da conta seria exigida antes de tocar no perfil.' 'SIM'
            } else {
                $contaRemovida = $false
                $metodo = 'Remove-LocalUser'
                try {
                    if (Test-ComandoDisponivel -Nome 'Remove-LocalUser') {
                        Remove-LocalUser -SID $Usuario.SID -ErrorAction Stop
                    } else {
                        $metodo = 'net user /delete'
                        $nomeConta = if ($rev.ContasLocais.Contains($Usuario.SID)) { $rev.ContasLocais[$Usuario.SID].Nome } else { $Usuario.Nome }
                        $r = Invoke-NativeCommand -Arquivo 'net.exe' -Argumentos @('user', $nomeConta, '/delete')
                        if (-not $r.Sucesso) { throw "net user retornou $($r.Codigo): $($r.Saida)" }
                    }
                    Write-Log ("Comando de remoção da conta executado ({0})." -f $metodo) 'INFO'
                } catch {
                    Write-Log ('Falha ao remover a conta local ({0}): {1}' -f $metodo, (Get-ErroDescricao $_)) 'ERRO'
                }

                # CONFIRMAÇÃO INDEPENDENTE: não basta o comando não ter lançado erro.
                try {
                    $aindaExiste = Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop
                    $contaRemovida = ($null -eq $aindaExiste)
                } catch {
                    Write-Log ('Não foi possível confirmar a remoção da conta ({0}).' -f (Get-ErroDescricao $_)) 'ERRO'
                    $contaRemovida = $false
                }

                if (-not $contaRemovida) {
                    Write-Log 'ABORTADO: conta local não foi removida. Perfil preservado para impedir perda de dados.' 'ERRO'
                    Write-Log ("Nada foi alterado no perfil {0}: pasta, ProfileList e arquivos permanecem intactos." -f $Usuario.Perfil) 'AVISO'
                    $Script:Stats.UsuariosComFalha++
                    return $false
                }
                Write-Log "Conta local removida e confirmada ausente: $($Usuario.Nome)" 'OK'
            }
        } elseif ($rev.Tipo -eq 'Órfão local') {
            # Ramo próprio: não existe conta a remover; o alvo é somente o resíduo.
            Write-Log 'Perfil ÓRFÃO LOCAL: não há conta correspondente no SAM. Nenhuma remoção de conta será tentada.' 'INFO'
            Write-Log 'Serão tratados apenas a pasta do perfil e a associação ProfileList residual.' 'INFO'
        } else {
            Write-Log ("Identidade {0}: a identidade corporativa permanece INTACTA — nenhuma operação é enviada ao Active Directory ou ao Microsoft Entra ID." -f $rev.Tipo) 'INFO'
            Write-Log 'Somente o perfil local desta máquina será removido.' 'INFO'
        }

        # ---------- perfil pelo mecanismo suportado ----------
        # Após a remoção da conta, Win32_UserProfile e o caminho são consultados de
        # novo: a conta sair pode alterar o estado do provedor de perfis.
        if (-not $Script:Estado.Simulacao) {
            $perfilAgora = $null
            try { $perfilAgora = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop } catch { }
            if (-not $perfilAgora) {
                Write-Log 'O perfil já não consta em Win32_UserProfile após a remoção da conta.' 'INFO'
            } else {
                $rev.Perfil = $perfilAgora
                if ((Get-CaminhoNormalizado $perfilAgora.LocalPath) -ine (Get-CaminhoNormalizado $Usuario.Perfil)) {
                    Write-Log 'ABORTADO: o caminho do perfil mudou após a remoção da conta.' 'ERRO'
                    $Script:Stats.UsuariosComFalha++; return $false
                }
            }
            if ((Test-Path -LiteralPath $Usuario.Perfil) -and
                -not (Assert-NoUnsafeReparsePointChain -Caminho $Usuario.Perfil -Ancora $Script:RaizPerfis -Rotulo 'Perfil' -ConfirmarResolucao)) {
                Write-Log 'ABORTADO: cadeia de caminho do perfil deixou de ser segura. Pasta preservada.' 'ERRO'
                $Script:Stats.UsuariosComFalha++; return $false
            }
        }

        $perfilRemovido = $false
        if ($Script:Estado.Simulacao) {
            Write-Log "[SIMULAÇÃO] Perfil seria removido via Win32_UserProfile: $($Usuario.Perfil)" 'SIM'
            $perfilRemovido = $true
        } else {
            try {
                Remove-CimInstance -InputObject $rev.Perfil -ErrorAction Stop
                $perfilRemovido = $true
                Write-Log 'Perfil removido via Win32_UserProfile (mecanismo oficial).' 'OK'
            } catch { Write-Log ('Mecanismo oficial falhou: {0}' -f (Get-ErroDescricao $_)) 'AVISO' }

            if (-not $perfilRemovido -and (Test-Path -LiteralPath $Usuario.Perfil)) {
                Write-Log 'Acionando fallback controlado de remoção de perfil...' 'AVISO'
                # O vínculo SID->caminho foi validado na revalidação que antecedeu a
                # remoção oficial; se esta apagou só a chave, o resto é resíduo.
                $fb = Remove-UserProfileFallbackSafely -CaminhoPerfil $Usuario.Perfil -SidEsperado $Usuario.SID -VinculoPreValidado -Tipo $rev.Tipo
                $Script:Stats.ArquivosRemovidos += $fb.Removidos
                $Script:Stats.ArquivosIgnorados += $fb.Ignorados
                $Script:Stats.EspacoLiberado    += $fb.Bytes
                $perfilRemovido = $fb.Completo
                if (-not $perfilRemovido) { Write-Log 'Fallback não conseguiu remover toda a árvore do perfil.' 'AVISO' }
            }
        }

        # ---------- registro ----------
        Remove-OrphanProfileRegistry -Usuario $Usuario | Out-Null

        # ---------- verificação final ----------
        if ($Script:Estado.Simulacao) {
            Write-Log '[SIMULAÇÃO] Nada foi alterado; verificação final dispensada.' 'SIM'
            $Script:Stats.UsuariosExcluidos++
            return $true
        }

        $vPastaAusente  = -not (Test-Path -LiteralPath $Usuario.Perfil)
        $vChaveAusente  = -not (Test-Path -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($Usuario.SID)")
        $vPerfilAusente = $true
        try { $vPerfilAusente = -not (Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { $vPerfilAusente = $false }

        if ($rev.Tipo -eq 'Local') {
            $vConta = $true
            try { $vConta = -not (Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { $vConta = $false }
            $ok = $vConta -and $vPerfilAusente -and $vPastaAusente -and $vChaveAusente
            Write-Log ('Verificação final (conta local) — conta ausente: {0} | perfil ausente: {1} | pasta ausente: {2} | ProfileList ausente: {3}' -f `
                $vConta, $vPerfilAusente, $vPastaAusente, $vChaveAusente) $(if ($ok) { 'OK' } else { 'AVISO' })
        } else {
            $ok = $identidadeCorporativaPreservada -and $vPerfilAusente -and $vPastaAusente -and $vChaveAusente
            Write-Log ('Verificação final ({0}) — identidade corporativa preservada: {1} | perfil local ausente: {2} | pasta ausente: {3} | ProfileList local ausente: {4}' -f `
                $rev.Tipo, $identidadeCorporativaPreservada, $vPerfilAusente, $vPastaAusente, $vChaveAusente) $(if ($ok) { 'OK' } else { 'AVISO' })
        }

        if ($ok) { $Script:Stats.UsuariosExcluidos++; return $true }
        Write-Log 'Resultado: SUCESSO PARCIAL/FALHA — alguma condição de verificação não foi satisfeita.' 'AVISO'
        $Script:Stats.UsuariosComFalha++
        return $false
    } finally {
        $Script:Estado.PoliticaAtiva = $politicaAnterior
    }
}

$Script:DiasPoliticaInativos = 365   # decisão confirmada pelo solicitante; não configurável

function Remove-ContaLocalSemPerfil {
    <#
      Conta local COMUM sem perfil em disco. 7.5 — só pela regra Local >365
      dias, com LastLogon do SAM comprovadamente anterior ao corte e
      PermitirRemoverContaLocal=true; nenhum backup (não há perfil) e nenhuma
      pasta fictícia. Revalida TUDO e refaz a decisão única imediatamente
      antes; confirma a ausência por SID depois. Sem LastLogon => nunca.
    #>
    param($Conta, $Decisao = $null)
    $anterior = $Script:Estado.PoliticaAtiva
    $Script:Estado.PoliticaAtiva = 'Local365'
    try {
        Write-Titulo ("EXCLUSÃO DE CONTA SEM PERFIL: {0}" -f $Conta.Nome)
        if (-not (Assert-OperationAllowed -Operacao Conta -Tipo 'Local')) { $Script:Stats.UsuariosAbortados++; return $false }

        # revalidação fresca
        $admins = Get-SidsAdministradores
        $inv = Update-SessoesAmbiente
        if (-not $inv.Completo) {
            Write-Log 'ABORTADO [SESSAO_INDET]: inventário de sessões incompleto — ausência de sessão não comprovada.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false
        }
        $perfilAgora = $null
        try { $perfilAgora = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Conta.SID)'" -ErrorAction Stop } catch { Write-Log 'ABORTADO: não foi possível confirmar a ausência de perfil.' 'ERRO'; $Script:Stats.UsuariosAbortados++; return $false }
        if ($perfilAgora) { Write-Log 'ABORTADO: a conta passou a ter perfil — tratada pelo fluxo de perfil.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }
        $mapa = Get-ContasLocaisMap
        # mapa INCOMPLETO nunca prova que a conta "já não existe"
        if ($Script:ContasLocaisCompleto -ne $true) {
            Write-Log 'ABORTADO: inventário de contas locais incompleto — existência/LastLogon não verificáveis.' 'ERRO'; $Script:Stats.UsuariosAbortados++; return $false
        }
        if (-not $mapa.ContainsKey($Conta.SID)) {
            $ausente = Test-ContaLocalAusentePorSid -Sid $Conta.SID
            if ($ausente -eq $true) { Write-Log 'A conta já não existe (ausência confirmada por SID).' 'INFO'; return $true }
            Write-Log 'ABORTADO: a conta sumiu do inventário mas a ausência não foi confirmada por SID.' 'ERRO'; $Script:Stats.UsuariosAbortados++; return $false
        }
        # evidência temporal vigente (revalidada se expirou)
        if (-not (Test-ReferenciaTemporalVigente)) {
            $null = Test-ReferenciaTemporal -Perfis @()
            if (-not (Test-ReferenciaTemporalVigente)) {
                Write-Log ('ABORTADO [RELOGIO]: {0}' -f $Script:Estado.MotivoReferenciaTemporal) 'ERRO'; $Script:Stats.UsuariosAbortados++; return $false
            }
        }
        $ref = Get-ReferenciaTemporalDecisao
        $ev = Get-EvidenciaContaSemPerfil -Sid $Conta.SID -Conta $mapa[$Conta.SID] -Admins $admins -Dependencias (Get-DependenciasDeContas) -Referencia $ref
        $dec = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes (Get-PermissoesPoliticas -Tipo 'Local' -SemPerfil $true) -Escopo 'Local365'
        if ($dec.Regra -ne 'Local365' -or $dec.Estado -ne 'Autorizado') {
            Write-Log ('ABORTADO na revalidação ({0}): {1}' -f $(if ($dec.Regra -ne 'Local365') { 'regra Local >365 dias não se sustenta' } else { $dec.Estado }), (@($dec.Motivos) -join ' / ')) 'AVISO'
            $Script:Stats.UsuariosAbortados++; return $false
        }

        if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Conta local sem perfil seria removida: {0} (BackupRealizado=false)" -f $Conta.Nome) 'SIM'; $Script:Stats.UsuariosExcluidos++; return $true }
        try {
            if (Test-ComandoDisponivel -Nome 'Remove-LocalUser') { Remove-LocalUser -SID $Conta.SID -ErrorAction Stop }
            else { $r = Invoke-NativeCommand -Arquivo 'net.exe' -Argumentos @('user', $Conta.Nome, '/delete'); if (-not $r.Sucesso) { throw "net user retornou $($r.Codigo)" } }
        } catch { Write-Log ('Falha ao remover a conta: {0}' -f (Get-ErroDescricao $_)) 'ERRO' }
        $ausente = Test-ContaLocalAusentePorSid -Sid $Conta.SID
        if ($ausente -eq $true) { Write-Log ("Conta removida e confirmada ausente: {0} (BackupRealizado=false, regra Local >365 dias)" -f $Conta.Nome) 'OK'; $Script:Stats.UsuariosExcluidos++; return $true }
        Write-Log 'Conta NÃO confirmada como removida.' 'ERRO'; $Script:Stats.UsuariosComFalha++; return $false
    } finally { $Script:Estado.PoliticaAtiva = $anterior }
}

$Script:CodigosAutorizacao = @('DESTRUTIVO', 'TRAVA', 'DOMINIO', 'ENTRA', 'BACKUP')   # rc8 — BACKUP: exclusão assistida sem backup

function Get-MotivosContaSemPerfil {
    <#
      Motivos de uma conta local COMUM sem perfil (vazio = autorizada).
      7.5 — compõe a decisão única no escopo Local >365 dias: autorização da
      regra (inclui PermitirRemoverContaLocal), proteções não temporais e o
      motivo temporal (LastLogon do SAM; sem ele, [SEM_FONTE]).
    #>
    param([string]$Sid, $Conta, $Admins, $Dependencias)
    $m = @()
    $m += @((Get-DecisaoAutorizacaoExclusao -Politica 'Local365' -Tipo 'Local' -SemPerfil).Motivos)
    $ref = Get-ReferenciaTemporalDecisao
    $ev = Get-EvidenciaContaSemPerfil -Sid $Sid -Conta $Conta -Admins $Admins -Dependencias $Dependencias -Referencia $ref
    $m += @($ev.Protecoes)
    $d = Get-DecisaoPoliticaPerfil -Evidencia ([pscustomobject]@{ Tipo = 'Local'; SemPerfil = $true; Local = $ev.Local; AD = $null; Protecoes = @() }) -Referencia $ref -Escopo 'Local365'
    $m += @(Get-MotivosTemporaisRegra -Decisao $d -Regra 'Local365')
    return @($m | Select-Object -Unique)
}

function Confirm-PoliticaInativos365 {
    <# 7.5 — compatibilidade: confirmação única do plano ("EXCLUIR <n>"), a mesma de todas as regras. #>
    param([object[]]$Perfis = @(), [object[]]$Contas = @())
    return (Confirm-UserDeletion -Selecionados (@($Perfis) + @($Contas)))
}

function Invoke-PoliticaInativos365 {
    <#
      7.5 — atalho LEGADO da regra Local >365 dias (tarefa ExcluirInativos365 e
      levantamentos antigos), pelo FLUXO ÚNICO. SEM backup (regra), inclui
      contas locais comuns sem perfil só com LastLogon confiável e
      PermitirRemoverContaLocal. Autorização: PermitirPoliticaLocal365 (a
      chave ExcluirInativos365SemBackup é legada e não autoriza nada).
      -SomenteLevantamento / Auditoria: só avalia (sem consulta AD).
    #>
    param([string]$Origem = 'Menu', [switch]$SomenteLevantamento)
    $so = $SomenteLevantamento -or ($Script:Estado.ModoEfetivo -eq 'Auditoria')
    Invoke-PoliticasPerfis -Escopo 'Local365' -Acao $(if ($so) { 'Avaliar' } else { 'Remover' }) -Origem $Origem -ConsultarAD:(-not $so) -NomeModulo 'Perfis inativos 365'
}

function Invoke-GestaoUsuarios {
    <#
      7.5 — atalho LEGADO da exclusão assistida, agora pelo FLUXO ÚNICO
      (Invoke-PoliticasPerfis):
        -SomenteAuditoria : avaliação de TODAS as regras, sem consulta ao AD e
                            sem remover (auditoria, interface doméstica,
                            tarefa AuditoriaUsuarios);
        sem o switch      : exclusão no escopo Local >180 dias (backup
                            verificado obrigatório), com consulta AD somente
                            leitura (privilégio e precedência da AD >9 meses).
      Interface doméstica, sessão sem elevação: só avaliação.
    #>
    param([switch]$SomenteAuditoria)
    if ($SomenteAuditoria -or $Interface -eq 'Domestico' -or -not $Script:Ambiente.Administrador) {
        if (-not $SomenteAuditoria) {
            Write-Log $(if ($Interface -eq 'Domestico') { 'Interface doméstica não executa exclusão de perfis — só a avaliação.' } else { 'Exclusão de perfis exige elevação — exibindo apenas a avaliação.' }) 'AVISO'
        }
        Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Avaliar' -Origem 'Menu' -NomeModulo 'Perfis de usuário'
        if (-not $SomenteAuditoria) { Set-StatusModulo 'Perfis de usuário' $(if ($Interface -eq 'Domestico') { 'BLOQUEADO' } else { 'IGNORADO' }) -Realizado $false }
        return
    }
    Invoke-PoliticasPerfis -Escopo 'Local180' -Acao 'Remover' -Origem 'Menu' -ConsultarAD -NomeModulo 'Perfis de usuário'
}

# =============================================================================
#  SEÇÃO 10b — rc6: POLÍTICA Inativos9MesesAD
#  Remove SOMENTE o perfil LOCAL (pasta + ProfileList) de uma conta de DOMÍNIO
#  identificada pelo SID, quando o uso LOCAL e o último logon no AD são ambos
#  anteriores a (agora validado − 9 meses de calendário). A conta no AD é
#  PRESERVADA: nada é gravado no AD (nenhum Remove-ADUser, Disable-ADAccount
#  ou escrita LDAP). Contas locais, Entra ID, órfãos e contas sem perfil ficam
#  FORA do escopo. A política 365 (depreciada) não é reaproveitada.
#
#  Referências (consultadas em 27/09/2026):
#   - learn.microsoft.com/windows/win32/adschema/a-lastlogon — NÃO replicado:
#     cada DC guarda o seu; o valor real é o MAIOR entre os DCs do domínio;
#   - .../a-lastlogontimestamp — replicado, atualizado só quando o valor
#     anterior é mais antigo que ms-DS-Logon-Time-Sync-Interval (padrão 14
#     dias menos até 5 dias aleatórios): serve de triagem/preservação, NUNCA
#     de prova isolada de inatividade;
#   - .../a-msds-logontimesyncinterval.
#  Leitura: System.DirectoryServices(.Protocols) do próprio .NET, com as
#  credenciais do processo (Negotiate, assinatura e selagem LDAP). Não exige
#  RSAT, não instala nada, não armazena senha e não desativa validação.
#  Consultas SEQUENCIAIS (concorrência 1), tempo-limite por operação
#  (TimeoutConsultaADSegundos), sem repetição automática e com teto total
#  (TempoMaximoAvaliacaoADMinutos). DC sem resposta = cobertura incompleta =
#  perfil PRESERVADO.
# =============================================================================

$Script:MesesPoliticaInativosAD = 9     # premissa do solicitante: NOVE meses de calendário (não 270 dias); não configurável
$Script:NomeModuloInativosAD   = 'Perfis AD inativos 9 meses'
$Script:CodigosAutorizacaoAD   = @('DESTRUTIVO', 'TRAVA', 'DOMINIO', 'BACKUP')
$Script:ToleranciaFuturoADSeg  = 300    # carimbo do AD além de agora + 5 min é tratado como inválido
$Script:PrazoAvaliacaoADSeg    = $null  # teto da rodada (segundos monotônicos); $null = sem rodada ativa
$Script:JanelaResidualAD = 'A leitura do AD e a remoção local NÃO são atômicas: um logon ocorrido entre a última revalidação e a remoção não é detectado (janela residual de segundos, após a revalidação final).'

function Get-LimiteInatividadeMesesUtc {
    <# PURA (rc6): agora (UTC) menos N meses de CALENDÁRIO — nunca "N x 30 dias". #>
    param([Parameter(Mandatory = $true)][datetime]$AgoraUtc, [int]$Meses = $Script:MesesPoliticaInativosAD)
    $a = if ($AgoraUtc.Kind -eq [DateTimeKind]::Local) { $AgoraUtc.ToUniversalTime() } else { [datetime]::SpecifyKind($AgoraUtc, [DateTimeKind]::Utc) }
    return [datetime]::SpecifyKind($a.AddMonths(-$Meses), [DateTimeKind]::Utc)
}

function ConvertFrom-FileTimeAD {
    <#
      PURA (rc6): valor FILETIME do AD (lastLogon / lastLogonTimestamp) -> UTC.
        Ausente  valor nulo/vazio;
        Zero     0 ou 0x7FFFFFFFFFFFFFFF ("nunca"): AUSÊNCIA de prova, não inatividade;
        Invalido texto não numérico, negativo ou fora do calendário;
        Valido   Utc preenchido.
    #>
    param($Valor)
    $obj = { param($E, $U = $null) [pscustomobject]@{ Estado = $E; Utc = $U } }
    if ($null -eq $Valor -or "$Valor".Trim() -eq '') { return (& $obj 'Ausente') }
    $n = [long]0
    if (-not [long]::TryParse("$Valor".Trim(), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$n)) { return (& $obj 'Invalido') }
    if ($n -eq 0 -or $n -eq [long]::MaxValue) { return (& $obj 'Zero') }
    if ($n -lt 0) { return (& $obj 'Invalido') }
    try { return (& $obj 'Valido' ([datetime]::FromFileTimeUtc($n))) } catch { return (& $obj 'Invalido') }
}

function Get-AvaliacaoUsoLocalLimite {
    <#
      PURA (rc6): o uso LOCAL é estritamente anterior ao limite? Usa a data
      CONSERVADORA de Get-UltimoUsoPerfil (a mais recente entre fonte confiável
      e auxiliar): fonte auxiliar recente impede a remoção; ausência de fonte
      confiável não prova abandono; data futura é inconsistência.
    #>
    param($Uso, [Parameter(Mandatory = $true)][datetime]$LimiteUtc, [Parameter(Mandatory = $true)][datetime]$AgoraUtc)
    $obj = { param($A, $C, $M, $U = $null) [pscustomobject]@{ Anterior = [bool]$A; Codigo = $C; Motivo = $M; UltimoUsoUtc = $U } }
    if (-not $Uso -or -not $Uso.TemFonteConfiavel -or -not $Uso.DataConservadora) {
        return (& $obj $false 'LOCAL_SEM_FONTE' 'sem fonte confiável de último uso local — ausência de fonte não prova abandono')
    }
    $u = ([datetime]$Uso.DataConservadora).ToUniversalTime()
    if ($u -gt $AgoraUtc.AddMinutes(5)) { return (& $obj $false 'LOCAL_DATA_FUTURA' ('último uso local no futuro ({0:u}) — relógio ou dado inconsistente' -f $u) $u) }
    if ($u -ge $LimiteUtc) { return (& $obj $false 'LOCAL_RECENTE' ('uso local em {0:u} ({1}) não é anterior ao limite {2:u}' -f $u, $Uso.FonteConfiavel, $LimiteUtc) $u) }
    return (& $obj $true 'LOCAL_ANTERIOR' ('uso local em {0:u} anterior ao limite {1:u}' -f $u, $LimiteUtc) $u)
}

function Get-AvaliacaoAtividadeAD {
    <#
      PURA (rc6): evidência bruta da consulta AD -> estado da atividade.
        AtivoRecente      alguma evidência VÁLIDA >= limite (basta UMA para preservar);
        InativoConfirmado identidade exata por objectSid, topologia completa,
                          TODOS os DCs esperados responderam com o mesmo objectSid,
                          maior lastLogon válido e não nulo < limite, e
                          lastLogonTimestamp (se válido) < limite;
        Desconhecido      identidade ambígua/ausente/divergente, cobertura
                          incompleta, zero/nulo, data inválida ou cancelamento;
        Falha             adaptador indisponível, domínio não resolvido ou busca
                          do objeto falhou.
      Só InativoConfirmado permite a política; os demais PRESERVAM o perfil.
      Enabled (userAccountControl) é registrado à parte: desabilitada NÃO é
      sinônimo de inativa.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, $Topologia = $null, $Busca = $null, [object[]]$Leituras = @(),
          [Parameter(Mandatory = $true)][datetime]$LimiteUtc, [Parameter(Mandatory = $true)][datetime]$AgoraUtc,
          [bool]$Cancelado = $false, [string]$ErroAdaptador = '', [int]$ToleranciaFuturoSeg = $Script:ToleranciaFuturoADSeg)
    $r = [ordered]@{ Estado = 'Desconhecido'; Codigo = 'AD_INDET'; Motivo = ''; Sid = $Sid; LimiteUtc = $LimiteUtc
                     DominioSid = $null; DominioDns = $null; OrigemTopologia = $null; ObjetoDn = $null; Conta = $null; Habilitada = $null
                     LastLogonTimestampUtc = $null; MaiorLastLogonUtc = $null; DcMaiorLastLogon = $null; MaiorLogonUtc = $null; FonteMaiorLogon = $null
                     DcsEsperados = @(); DcsRespondentes = @(); DcsSemResposta = @(); Rodcs = @(); Completo = $false
                     # 7.5 — três dimensões SEPARADAS: cobertura (quantos DCs esperados
                     # responderam), validade dos dados e atividade. "Completo" = cobertura
                     # completa, qualquer que seja a atividade (antes, AtivoRecente saía
                     # antes de marcar a cobertura e aparecia sempre como "Parcial").
                     Cobertura = 'Nenhuma'; DadosValidos = $null; Atividade = 'Indeterminada'
                     Privilegiada = $null }   # rc8 — adminCount: só VETO na 7.5 (null = identidade não resolvida)
    $fim = { param($E, $C, $M) $r.Estado = $E; $r.Codigo = $C; $r.Motivo = $M; return [pscustomobject]$r }
    if ($ErroAdaptador) { return (& $fim 'Falha' 'AD_ADAPTADOR' ('adaptador LDAP indisponível ({0}); RSAT não é exigido e nada foi instalado' -f $ErroAdaptador)) }
    if (-not $Topologia) { return (& $fim 'Falha' 'AD_DESCOBERTA' 'topologia do domínio não consultada') }
    $r.DominioSid = $Topologia.DominioSid; $r.DominioDns = $Topologia.DominioDns; $r.OrigemTopologia = $Topologia.Origem
    $errosTopo = (@($Topologia.Erros) | Select-Object -First 3) -join '; '
    if (-not $Topologia.Encontrado) {
        return (& $fim 'Falha' 'AD_DOMINIO_NAO_RESOLVIDO' ('domínio do SID ({0}) não resolvido na floresta nem nas confianças{1}' -f $Topologia.DominioSid, $(if ($errosTopo) { ": $errosTopo" } else { '' })))
    }
    $esperados = @(@($Topologia.DCs) | Where-Object { $_ -and "$($_.Nome)" } | ForEach-Object { "$($_.Nome)" } | Select-Object -Unique)
    $r.DcsEsperados = $esperados
    $r.Rodcs = @(@($Topologia.DCs) | Where-Object { $_ -and $_.RODC -eq $true } | ForEach-Object { "$($_.Nome)" })

    # ---- identidade: correspondência EXATA por objectSid, nunca por nome ----
    if (-not $Busca -or $Busca.Sucesso -ne $true) {
        return (& $fim 'Falha' 'AD_CONSULTA_FALHOU' ('busca do objeto por objectSid falhou: {0}' -f $(if ($Busca) { $Busca.Erro } else { 'não executada' })))
    }
    $objs = @(@($Busca.Objetos) | Where-Object { $_ })
    $porHist = @($objs | Where-Object { @($_.SidHistorico) -contains $Sid })
    if ($porHist.Count) { return (& $fim 'Desconhecido' 'AD_SIDHISTORY' ('o SID do perfil consta em sIDHistory de {0} (conta migrada): identidade ambígua — perfil preservado' -f (($porHist | ForEach-Object { $_.Dn }) -join '; '))) }
    $porSid = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
    if ($porSid.Count -eq 0) { return (& $fim 'Desconhecido' 'AD_OBJETO_AUSENTE' ('nenhum objeto com objectSid = {0} no domínio {1} (conta removida, SID divergente ou domínio errado)' -f $Sid, $Topologia.DominioDns)) }
    if ($objs.Count -gt 1) { return (& $fim 'Desconhecido' 'AD_AMBIGUO' ('{0} objetos correspondem ao SID — identidade ambígua' -f $objs.Count)) }
    $o = $porSid[0]
    $r.ObjetoDn = $o.Dn; $r.Conta = $o.Sam
    $r.Privilegiada = ConvertTo-PrivilegioAdminCount $(if ($o.PSObject.Properties['AdminCount']) { $o.AdminCount } else { $null })
    $uac = [long]0
    if ($null -ne $o.Uac -and [long]::TryParse("$($o.Uac)", [ref]$uac)) { $r.Habilitada = -not [bool]($uac -band 2) }

    # ---- carimbos ----
    $validos = New-Object System.Collections.ArrayList; $invalidos = @()
    $limFuturo = $AgoraUtc.AddSeconds($ToleranciaFuturoSeg)
    $lt = ConvertFrom-FileTimeAD $o.LastLogonTimestamp
    if ($lt.Estado -eq 'Valido') {
        if ($lt.Utc -gt $limFuturo) { $invalidos += ('lastLogonTimestamp no futuro ({0:u})' -f $lt.Utc) }
        else { $r.LastLogonTimestampUtc = $lt.Utc; [void]$validos.Add([pscustomobject]@{ Utc = $lt.Utc; Fonte = 'lastLogonTimestamp (replicado)' }) }
    } elseif ($lt.Estado -eq 'Invalido') { $invalidos += 'lastLogonTimestamp ilegível' }
    $resp = @(); $semResp = @(); $maiorLL = $null; $dcMaior = $null
    foreach ($nomeDc in $esperados) {
        $lei = @(@($Leituras) | Where-Object { $_ -and "$($_.Servidor)" -ieq $nomeDc }) | Select-Object -First 1
        if (-not $lei -or $lei.Sucesso -ne $true) { $semResp += ('{0} ({1})' -f $nomeDc, $(if ($lei -and $lei.Erro) { $lei.Erro } else { 'não consultado' })); continue }
        if ("$($lei.SidObjeto)" -ne $Sid) {
            $r.DcsRespondentes = $resp; $r.Cobertura = $(if ($resp.Count) { 'Parcial' } else { 'Nenhuma' }); $r.DadosValidos = $false
            return (& $fim 'Desconhecido' 'AD_SID_DIVERGENTE' ('o DC {0} devolveu objectSid "{1}" para o objeto — identidade divergente' -f $nomeDc, $lei.SidObjeto))
        }
        $resp += $nomeDc
        $v = ConvertFrom-FileTimeAD $lei.LastLogon
        if ($v.Estado -eq 'Valido') {
            if ($v.Utc -gt $limFuturo) { $invalidos += ('lastLogon no futuro em {0} ({1:u})' -f $nomeDc, $v.Utc); continue }
            [void]$validos.Add([pscustomobject]@{ Utc = $v.Utc; Fonte = "lastLogon@$nomeDc" })
            if ($null -eq $maiorLL -or $v.Utc -gt $maiorLL) { $maiorLL = $v.Utc; $dcMaior = $nomeDc }
        } elseif ($v.Estado -eq 'Invalido') { $invalidos += "lastLogon ilegível em $nomeDc" }
    }
    $r.DcsRespondentes = $resp; $r.DcsSemResposta = $semResp; $r.MaiorLastLogonUtc = $maiorLL; $r.DcMaiorLastLogon = $dcMaior
    $maior = @($validos | Sort-Object Utc -Descending) | Select-Object -First 1
    if ($maior) { $r.MaiorLogonUtc = $maior.Utc; $r.FonteMaiorLogon = $maior.Fonte }
    # 7.5 — cobertura e validade calculadas ANTES da atividade (dimensões separadas)
    $r.Cobertura = if ($Topologia.Completo -and $esperados.Count -gt 0 -and $semResp.Count -eq 0 -and -not $Cancelado) { 'Completa' } elseif ($resp.Count -gt 0) { 'Parcial' } else { 'Nenhuma' }
    $r.Completo = ($r.Cobertura -eq 'Completa')
    $r.DadosValidos = ($invalidos.Count -eq 0)

    # Uma evidência recente basta para PRESERVAR (mesmo com cobertura parcial);
    # a cobertura registrada continua a real (completa ou parcial).
    if ($maior -and $maior.Utc -ge $LimiteUtc) {
        $r.Atividade = 'Recente'
        return (& $fim 'AtivoRecente' 'AD_RECENTE' ('logon no AD em {0:u} ({1}) não é anterior ao limite {2:u} (cobertura {3})' -f $maior.Utc, $maior.Fonte, $LimiteUtc, $r.Cobertura.ToLowerInvariant()))
    }
    if ($Cancelado) { return (& $fim 'Desconhecido' 'AD_CANCELADO' 'consulta cancelada pelo operador antes de cobrir todos os DCs') }
    if ($invalidos.Count) { return (& $fim 'Desconhecido' 'AD_DATA_INVALIDA' ($invalidos -join '; ')) }
    if (-not $Topologia.Completo) { return (& $fim 'Desconhecido' 'AD_DESCOBERTA_INCOMPLETA' ('descoberta dos controladores incompleta{0}' -f $(if ($errosTopo) { ": $errosTopo" } else { '' }))) }
    if ($esperados.Count -eq 0) { return (& $fim 'Desconhecido' 'AD_SEM_DC' 'nenhum controlador de domínio descoberto') }
    if ($semResp.Count) {
        return (& $fim 'Desconhecido' 'AD_COBERTURA_INCOMPLETA' ('{0} de {1} DC(s) sem resposta — ausência de atividade não comprovada: {2}' -f $semResp.Count, $esperados.Count, (($semResp | Select-Object -First 3) -join '; ')))
    }
    if ($null -eq $maiorLL) { return (& $fim 'Desconhecido' 'AD_SEM_LOGON' 'nenhum DC registra lastLogon (zero/nulo = ausência de prova: conta nunca logada ou dado perdido; lastLogonTimestamp sozinho não basta)') }
    $r.Atividade = 'Inativa'
    # 7.5 — texto sem ambiguidade com e sem lastLogonTimestamp (antes: "… e lastLogonTimestamp ausente anteriores ao limite")
    $txtLlt = if ($r.LastLogonTimestampUtc) { ' e lastLogonTimestamp {0:u}, ambos anteriores ao limite {1:u}' -f $r.LastLogonTimestampUtc, $LimiteUtc } else { ', anterior ao limite {0:u} (lastLogonTimestamp ausente)' -f $LimiteUtc }
    return (& $fim 'InativoConfirmado' 'AD_INATIVO' ('maior lastLogon {0:u} em {1} ({2} de {2} DC(s) responderam){3}' -f $maiorLL, $dcMaior, $esperados.Count, $txtLlt))
}

function Initialize-AdaptadorLDAP {
    <# EFEITO (rc6): carrega System.DirectoryServices(.Protocols) do próprio .NET (GAC no 5.1; runtime no 7). Nada é instalado; RSAT não é exigido. #>
    try {
        Add-Type -AssemblyName System.DirectoryServices -ErrorAction Stop
        Add-Type -AssemblyName System.DirectoryServices.Protocols -ErrorAction Stop
        return [pscustomobject]@{ Disponivel = $true; Erro = $null }
    } catch { return [pscustomobject]@{ Disponivel = $false; Erro = $_.Exception.Message } }
}

function Invoke-ComTempoLimite {
    <#
      EFEITO (rc6): executa -Bloco num runspace PRÓPRIO e espera no máximo
      -TimeoutSeg. Tempo esgotado => Concluido=$false (o bloco é sinalizado
      para parar e o resultado é descartado). Toda operação de rede da consulta
      AD passa por aqui: nenhuma pode prender a ferramenta indefinidamente.
    #>
    param([Parameter(Mandatory = $true)][scriptblock]$Bloco, [object[]]$Argumentos = @(), [int]$TimeoutSeg = 15)
    $ps = $null; $h = $null
    try {
        $ps = [powershell]::Create()
        [void]$ps.AddScript($Bloco.ToString())
        foreach ($a in @($Argumentos)) { [void]$ps.AddArgument($a) }
        $h = $ps.BeginInvoke()
        if (-not $h.AsyncWaitHandle.WaitOne([TimeSpan]::FromSeconds([Math]::Max(1, $TimeoutSeg)))) {
            try { [void]$ps.BeginStop($null, $null) } catch { }
            return [pscustomobject]@{ Concluido = $false; Resultado = @(); Erro = ('tempo limite de {0} s esgotado' -f $TimeoutSeg) }
        }
        $saida = @($ps.EndInvoke($h))
        $erros = @($ps.Streams.Error | ForEach-Object { "$_" })
        return [pscustomobject]@{ Concluido = $true; Resultado = $saida; Erro = $(if ($erros.Count) { $erros -join ' | ' } else { $null }) }
    } catch {
        $msg = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
        return [pscustomobject]@{ Concluido = $false; Resultado = @(); Erro = $msg }
    } finally {
        if ($ps -and $h -and $h.IsCompleted) { $ps.Dispose() }
    }
}

function Get-TopologiaDominioAD {
    <#
      EFEITO (rede, somente leitura; rc6): localiza o domínio cujo objectSid é
      -SidDominio — na floresta atual e, se preciso, nos domínios de confiança
      — e lista TODOS os seus controladores (Domain.DomainControllers, que vem
      do contêiner de configuração: inclui RODCs, marcados por msDS-isRODC
      quando legível). Nunca usa o domínio da conta que executa nem o nome da
      pasta. Completo=$false em qualquer erro de enumeração.
    #>
    param([Parameter(Mandatory = $true)][string]$SidDominio, [int]$TimeoutSeg = 30)
    $bloco = {
        param($SidDominio)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices
        $res = [ordered]@{ Encontrado = $false; DominioSid = $SidDominio; DominioDns = $null; Pdc = $null; DCs = @(); Completo = $false; Origem = $null; Erros = @()
                           RaizFlorestaSid = $null; RaizFlorestaDns = $null; DominiosFloresta = $null }   # 7.5 — contexto de floresta (privilégio)
        $sidDe = { param($d) $de = $d.GetDirectoryEntry(); try { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$de.Properties['objectSid'].Value, 0)).Value } finally { $de.Dispose() } }
        $dom = $null; $floresta = $null
        try { $floresta = [System.DirectoryServices.ActiveDirectory.Forest]::GetCurrentForest() } catch { $res.Erros += ('floresta atual: ' + $_.Exception.Message) }
        if ($floresta) {
            foreach ($d in @($floresta.Domains)) {
                try { if ((& $sidDe $d) -eq $SidDominio) { $dom = $d; $res.Origem = 'floresta'; break } } catch { $res.Erros += ('{0}: {1}' -f $d.Name, $_.Exception.Message) }
            }
            if (-not $dom) {
                $alvos = @()
                try { $alvos += @($floresta.GetAllTrustRelationships() | ForEach-Object { $_.TargetName }) } catch { $res.Erros += ('confianças da floresta: ' + $_.Exception.Message) }
                try { $alvos += @([System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain().GetAllTrustRelationships() | ForEach-Object { $_.TargetName }) } catch { $res.Erros += ('confianças do domínio: ' + $_.Exception.Message) }
                foreach ($alvo in @($alvos | Select-Object -Unique)) {
                    try {
                        $ctx = New-Object System.DirectoryServices.ActiveDirectory.DirectoryContext([System.DirectoryServices.ActiveDirectory.DirectoryContextType]::Domain, $alvo)
                        $d = [System.DirectoryServices.ActiveDirectory.Domain]::GetDomain($ctx)
                        if ((& $sidDe $d) -eq $SidDominio) { $dom = $d; $res.Origem = ('confiança ({0})' -f $alvo); break }
                    } catch { $res.Erros += ('{0}: {1}' -f $alvo, $_.Exception.Message) }
                }
            }
        }
        if (-not $dom) { return [pscustomobject]$res }
        $res.Encontrado = $true; $res.DominioDns = $dom.Name
        try { $res.Pdc = $dom.PdcRoleOwner.Name } catch { $res.Erros += ('PDC: ' + $_.Exception.Message) }
        # 7.5 — raiz da floresta do domínio do SID (Enterprise/Schema Admins moram nela)
        try {
            $fl = if ($res.Origem -eq 'floresta') { $floresta } else { $dom.Forest }
            $raiz = $fl.RootDomain
            $res.RaizFlorestaDns = $raiz.Name; $res.RaizFlorestaSid = & $sidDe $raiz; $res.DominiosFloresta = @($fl.Domains).Count
        } catch { $res.Erros += ('raiz da floresta: ' + $_.Exception.Message) }
        try {
            $lista = @()
            foreach ($dc in @($dom.DomainControllers)) {
                $rodc = $null
                try {
                    $srv = $dc.GetDirectoryEntry()
                    # rc7 — msDS-isRODC é atributo CONSTRUÍDO: só vem quando pedido
                    # explicitamente (RefreshCache); sem isso o valor era sempre nulo.
                    try {
                        $ntds = $srv.Children.Find('CN=NTDS Settings')
                        try { $ntds.RefreshCache([string[]]@('msDS-isRODC')); $v = $ntds.Properties['msDS-isRODC'].Value; if ($null -ne $v) { $rodc = [bool]$v } } finally { $ntds.Dispose() }
                    } finally { $srv.Dispose() }
                } catch { }
                $site = $null; try { $site = $dc.SiteName } catch { }
                $lista += [pscustomobject]@{ Nome = $dc.Name; Site = $site; RODC = $rodc }
            }
            $res.DCs = $lista; $res.Completo = ($lista.Count -gt 0)
        } catch { $res.Erros += ('controladores do domínio: ' + $_.Exception.Message) }
        [pscustomobject]$res
    }
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($SidDominio) -TimeoutSeg $TimeoutSeg
    if (-not $r.Concluido -or @($r.Resultado).Count -ne 1) {
        return [pscustomobject]@{ Encontrado = $false; DominioSid = $SidDominio; DominioDns = $null; Pdc = $null; DCs = @(); Completo = $false; Origem = $null
                                  RaizFlorestaSid = $null; RaizFlorestaDns = $null; DominiosFloresta = $null
                                  Erros = @(('descoberta interrompida: {0}' -f $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }))) }
    }
    return @($r.Resultado)[0]
}

function Read-ObjetoADPorSid {
    <#
      EFEITO (rede, somente leitura; rc6): no DC -Servidor, busca no domínio
      -DominioDns os objetos com objectSid OU sIDHistory iguais a -Sid (filtro
      binário exato). Devolve TODOS (até 5) para o chamador detectar ambiguidade.
    #>
    param([Parameter(Mandatory = $true)][string]$Servidor, [Parameter(Mandatory = $true)][string]$DominioDns, [Parameter(Mandatory = $true)][string]$Sid, [int]$TimeoutSeg = 15)
    $bloco = {
        param($Servidor, $DominioDns, $Sid, $TimeoutSeg)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices.Protocols
        $t = [TimeSpan]::FromSeconds($TimeoutSeg)
        $so = New-Object System.Security.Principal.SecurityIdentifier($Sid)
        $b = New-Object byte[] ($so.BinaryLength); $so.GetBinaryForm($b, 0)
        $esc = -join ($b | ForEach-Object { '\{0:x2}' -f $_ })
        $base = 'DC=' + (($DominioDns.TrimEnd('.') -split '\.') -join ',DC=')
        $c = New-Object System.DirectoryServices.Protocols.LdapConnection((New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($Servidor, 389, $false, $false)))
        try {
            $c.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
            $c.SessionOptions.ProtocolVersion = 3; $c.SessionOptions.Signing = $true; $c.SessionOptions.Sealing = $true
            $c.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
            $c.Timeout = $t
            $c.Bind()
            $atr = [string[]]@('objectSid', 'sIDHistory', 'objectGUID', 'sAMAccountName', 'userAccountControl', 'lastLogonTimestamp', 'objectClass', 'adminCount', 'primaryGroupID')   # rc8 — adminCount; 7.5 — grupo primário
            $req = New-Object System.DirectoryServices.Protocols.SearchRequest($base, ('(|(objectSid={0})(sIDHistory={0}))' -f $esc), [System.DirectoryServices.Protocols.SearchScope]::Subtree, $atr)
            $req.SizeLimit = 5; $req.TimeLimit = $t
            $resp = [System.DirectoryServices.Protocols.SearchResponse]$c.SendRequest($req, $t)
            $objs = @()
            foreach ($e in $resp.Entries) {
                $a = $e.Attributes
                $bin = { param($n) if ($a.Contains($n)) { @($a[$n].GetValues([byte[]])) } else { @() } }
                $txt = { param($n) if ($a.Contains($n)) { "$(@($a[$n].GetValues([string]))[0])" } else { $null } }
                $sb = @(& $bin 'objectSid') | Select-Object -First 1
                $gb = @(& $bin 'objectGUID') | Select-Object -First 1
                $objs += [pscustomobject]@{
                    Dn = $e.DistinguishedName; Sam = (& $txt 'sAMAccountName')
                    Guid = $(if ($gb) { ([guid]::new([byte[]]$gb)).ToString() } else { $null })
                    SidObjeto = $(if ($sb) { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$sb, 0)).Value } else { $null })
                    SidHistorico = @(@(& $bin 'sIDHistory') | ForEach-Object { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$_, 0)).Value })
                    Uac = (& $txt 'userAccountControl'); LastLogonTimestamp = (& $txt 'lastLogonTimestamp'); AdminCount = (& $txt 'adminCount'); PrimaryGroupId = (& $txt 'primaryGroupID')
                    Classes = @($(if ($a.Contains('objectClass')) { $a['objectClass'].GetValues([string]) }))
                }
            }
            [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; Objetos = @($objs); Erro = $null }
        } finally { $c.Dispose() }
    }
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($Servidor, $DominioDns, $Sid, $TimeoutSeg) -TimeoutSeg ($TimeoutSeg + 5)
    if ($r.Concluido -and @($r.Resultado).Count -eq 1 -and -not $r.Erro) { return @($r.Resultado)[0] }
    return [pscustomobject]@{ Servidor = $Servidor; Sucesso = $false; Objetos = @(); Erro = $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }) }
}

function Read-LastLogonDC {
    <# EFEITO (rede, somente leitura; rc6): lastLogon e objectSid do objeto <GUID=...> NESTE DC (atributo não replicado). #>
    param([Parameter(Mandatory = $true)][string]$Servidor, [Parameter(Mandatory = $true)][string]$ObjectGuid, [int]$TimeoutSeg = 15)
    $bloco = {
        param($Servidor, $Guid, $TimeoutSeg)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices.Protocols
        $t = [TimeSpan]::FromSeconds($TimeoutSeg)
        $c = New-Object System.DirectoryServices.Protocols.LdapConnection((New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($Servidor, 389, $false, $false)))
        try {
            $c.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
            $c.SessionOptions.ProtocolVersion = 3; $c.SessionOptions.Signing = $true; $c.SessionOptions.Sealing = $true
            $c.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
            $c.Timeout = $t
            $c.Bind()
            $req = New-Object System.DirectoryServices.Protocols.SearchRequest(('<GUID={0}>' -f $Guid), '(objectClass=*)', [System.DirectoryServices.Protocols.SearchScope]::Base, [string[]]@('lastLogon', 'objectSid'))
            $req.TimeLimit = $t
            $resp = [System.DirectoryServices.Protocols.SearchResponse]$c.SendRequest($req, $t)
            if ($resp.Entries.Count -ne 1) { throw ('{0} entrada(s) para o GUID {1}' -f $resp.Entries.Count, $Guid) }
            $a = $resp.Entries[0].Attributes
            $ll = if ($a.Contains('lastLogon')) { "$(@($a['lastLogon'].GetValues([string]))[0])" } else { $null }
            $sb = if ($a.Contains('objectSid')) { @($a['objectSid'].GetValues([byte[]]))[0] } else { $null }
            [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; LastLogon = $ll
                               SidObjeto = $(if ($sb) { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$sb, 0)).Value } else { $null }); Erro = $null }
        } finally { $c.Dispose() }
    }
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($Servidor, $ObjectGuid, $TimeoutSeg) -TimeoutSeg ($TimeoutSeg + 5)
    if ($r.Concluido -and @($r.Resultado).Count -eq 1 -and -not $r.Erro) { return @($r.Resultado)[0] }
    return [pscustomobject]@{ Servidor = $Servidor; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }) }
}

function Test-CancelamentoSolicitado {
    <# EFEITO (teclado; rc6): ESC durante a consulta AD cancela a avaliação. Sem operador ou com entrada redirecionada, nunca. #>
    if ($Silencioso -or $NaoPausar) { return $false }
    try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq [ConsoleKey]::Escape) { return $true } } } catch { }
    return $false
}

function Get-EvidenciaAtividadeAD {
    <#
      rc6 — coleta a evidência de atividade AD de UM perfil (por SID) e a
      decide com Get-AvaliacaoAtividadeAD. Sequencial, com tempo-limite por
      operação e teto da rodada; progresso por DC; ESC cancela. A topologia
      pode vir do -CacheTopologia DA RODADA (chave = SID do domínio, registra
      origem, idade e completude); a revalidação antes da remoção NÃO passa
      cache: topologia e leituras são refeitas.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [Parameter(Mandatory = $true)][datetime]$LimiteUtc, [datetime]$AgoraUtc = (Get-AgoraUtc),
          [hashtable]$CacheTopologia = $null, [string]$Rotulo = '')
    $timeout = [Math]::Max(1, [int]$Script:Config.TimeoutConsultaADSegundos)
    $maxDc = [Math]::Max(1, [int]$Script:Config.MaxControladoresConsultaAD)
    $ev = [ordered]@{ Sid = $Sid; ConsultadoEmParedeUtc = (Get-RelogioParedeUtc).ToString('o'); ConsultadoEmSeg = (Get-SegundosMonotonicos)
                      OrigemTopologia = $null; IdadeTopologiaSeg = $null; Topologia = $null; Busca = $null; Leituras = @(); Cancelado = $false; Avaliacao = $null }
    $sidObj = $null
    try { $sidObj = New-Object Security.Principal.SecurityIdentifier($Sid) } catch { }
    $domSid = if ($sidObj -and $sidObj.AccountDomainSid) { $sidObj.AccountDomainSid.Value } else { $null }
    if (-not $domSid) {
        $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -Topologia ([pscustomobject]@{ Encontrado = $false; DominioSid = $null; DominioDns = $null; DCs = @(); Completo = $false; Origem = $null; Erros = @('SID sem domínio de conta') })
        return [pscustomobject]$ev
    }
    $ad = Initialize-AdaptadorLDAP
    if (-not $ad.Disponivel) { $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -ErroAdaptador $ad.Erro; return [pscustomobject]$ev }

    $topo = $null
    if ($CacheTopologia -and $CacheTopologia.ContainsKey($domSid)) {
        $c = $CacheTopologia[$domSid]
        if ($c.Topologia -and $c.Topologia.Encontrado -and $c.Topologia.Completo) {
            $topo = $c.Topologia; $ev.OrigemTopologia = 'cache da rodada'; $ev.IdadeTopologiaSeg = [Math]::Round((Get-SegundosMonotonicos) - [double]$c.ColetadaEmSeg, 1)
        }
    }
    if (-not $topo) {
        if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura)' -Status ('descobrindo os controladores do domínio {0}' -f $domSid) }
        $topo = Get-TopologiaDominioAD -SidDominio $domSid -TimeoutSeg ([Math]::Min(240, $timeout * 3))
        $ev.OrigemTopologia = 'descoberta'; $ev.IdadeTopologiaSeg = 0
        if ($CacheTopologia -and $topo.Encontrado -and $topo.Completo) { $CacheTopologia[$domSid] = @{ Topologia = $topo; ColetadaEmSeg = (Get-SegundosMonotonicos); Origem = 'descoberta' } }
    }
    $ev.Topologia = $topo
    $dcs = @(@($topo.DCs) | Where-Object { $_ -and "$($_.Nome)" })
    $leituras = New-Object System.Collections.ArrayList
    $cancel = $false
    if ($topo.Encontrado -and $dcs.Count) {
        # Busca do objeto: PDC primeiro; no máximo 2 servidores (sem repetição ilimitada).
        $ordem = @(@($dcs | Where-Object { "$($_.Nome)" -ieq "$($topo.Pdc)" }) + @($dcs | Where-Object { "$($_.Nome)" -ine "$($topo.Pdc)" }) | Select-Object -First 2)
        foreach ($s in $ordem) {
            $ev.Busca = Read-ObjetoADPorSid -Servidor $s.Nome -DominioDns $topo.DominioDns -Sid $Sid -TimeoutSeg $timeout
            if ($ev.Busca.Sucesso) { break }
        }
        # @(...) POR FORA: "$x = if (...) { @(obj) }" desembrulha a lista de um
        # elemento e, no Windows PowerShell 5.1, [pscustomobject] não tem .Count
        # (a consulta nunca passava daqui no 5.1 — perfil sempre preservado).
        $objs = @(if ($ev.Busca -and $ev.Busca.Sucesso) { $ev.Busca.Objetos })
        $unico = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
        if ($objs.Count -eq 1 -and $unico.Count -eq 1 -and $unico[0].Guid -and @($unico[0].SidHistorico).Count -eq 0) {
            $k = 0
            foreach ($dc in $dcs) {
                $k++
                if ($k -gt $maxDc) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: limite MaxControladoresConsultaAD={0}' -f $maxDc) }); continue }
                if ($null -ne $Script:PrazoAvaliacaoADSeg -and (Get-SegundosMonotonicos) -gt $Script:PrazoAvaliacaoADSeg) {
                    [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = 'não consultado: tempo máximo da avaliação esgotado' }); continue
                }
                if ($cancel -or (Test-CancelamentoSolicitado)) {
                    $cancel = $true
                    [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = 'não consultado: cancelado pelo operador' }); continue
                }
                if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura) — ESC cancela' -Status ('{0}: DC {1} de {2} ({3})' -f $(if ($Rotulo) { $Rotulo } else { $Sid }), $k, $dcs.Count, $dc.Nome) -PercentComplete ([int](100 * ($k - 1) / [Math]::Max(1, $dcs.Count))) }
                [void]$leituras.Add((Read-LastLogonDC -Servidor $dc.Nome -ObjectGuid $unico[0].Guid -TimeoutSeg $timeout))
            }
        }
    }
    if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura)' -Completed }
    $ev.Leituras = @($leituras); $ev.Cancelado = $cancel
    $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -Topologia $topo -Busca $ev.Busca -Leituras @($leituras) -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -Cancelado $cancel
    return [pscustomobject]$ev
}

function ConvertTo-PrivilegioAdminCount {
    <#
      PURA (rc8; 7.5): adminCount -> VETO de privilégio.
        $true   adminCount positivo: a conta é ou FOI membro de grupo protegido
                (SDProp) — veto conservador, nunca removida;
        $false  ausente ou 0: SEM VETO. Isso NÃO prova ausência de privilégio
                (conta recém-promovida ainda sem SDProp, grupo aninhado, grupo
                primário) — a prova vem da associação transitiva (tokenGroups);
        $null   ilegível (indeterminado).
    #>
    param($Valor)
    $v = "$Valor".Trim()
    if (-not $v -or $v -eq '0') { return $false }
    if ($v -match '^-?\d+$') { return $true }
    return $null
}

# 7.5 — grupos PROTEGIDOS do AD (Appendix C: Protected Accounts and Groups) e
# vizinhos de mesmo risco. Associação TRANSITIVA por SID (tokenGroups inclui
# aninhamento e o grupo primário) => conta privilegiada, nunca removida.
$Script:RidsGruposProtegidosDominio  = @(512, 516, 520, 521, 526)        # Domain Admins, Domain Controllers, Group Policy Creator Owners, Read-only DCs, Key Admins
$Script:RidsGruposProtegidosFloresta = @(498, 518, 519, 527)             # Enterprise RODCs, Schema Admins, Enterprise Admins, Enterprise Key Admins (raiz da floresta)
$Script:SidsGruposProtegidosBuiltin  = @('S-1-5-32-544', 'S-1-5-32-548', 'S-1-5-32-549', 'S-1-5-32-550', 'S-1-5-32-551', 'S-1-5-32-552', 'S-1-5-32-578')
$Script:NomesGruposProtegidos = @{ '498' = 'Enterprise Read-only Domain Controllers'; '512' = 'Domain Admins'; '516' = 'Domain Controllers'; '518' = 'Schema Admins'; '519' = 'Enterprise Admins'
    '520' = 'Group Policy Creator Owners'; '521' = 'Read-only Domain Controllers'; '526' = 'Key Admins'; '527' = 'Enterprise Key Admins'
    'S-1-5-32-544' = 'Administrators'; 'S-1-5-32-548' = 'Account Operators'; 'S-1-5-32-549' = 'Server Operators'; 'S-1-5-32-550' = 'Print Operators'
    'S-1-5-32-551' = 'Backup Operators'; 'S-1-5-32-552' = 'Replicator'; 'S-1-5-32-578' = 'Hyper-V Administrators' }

function Get-AvaliacaoPrivilegioAD {
    <#
      PURA (rc8; 7.5): privilégio da conta de DOMÍNIO no AD.
      Só responde "sem privilégio" ($false) com PROVA COMPLETA:
        - identidade EXATA e única por objectSid (sem SIDHistory/homônimos);
        - adminCount sem veto (positivo => privilegiada; ilegível => indeterminado);
        - grupo primário (primaryGroupID) legível e fora dos grupos protegidos;
        - associação TRANSITIVA atual lida (tokenGroups: aninhamento e grupo
          primário) sem nenhum grupo protegido: Domain/Enterprise/Schema Admins,
          Key Admins, Domain Controllers, RODCs, GPO Creator Owners,
          Administrators, Account/Server/Print/Backup Operators, Replicator,
          Hyper-V Administrators e os SIDs de SidsProtegidosAdicionais;
        - contexto de floresta verificável: floresta de UM domínio, com a
          conta na raiz (Enterprise/Schema Admins são grupos universais da
          raiz; num domínio filho ou confiável, um DC do domínio da conta não
          garante esses vínculos).
      Qualquer falha ou lacuna => $null (INDETERMINADO: perfil preservado).
      Limites: ACLs delegadas arbitrárias e papéis do Microsoft Entra NÃO são
      detectados.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, $Topologia = $null, $Busca = $null, $Grupos = $null, [string]$ErroAdaptador = '',
          [string[]]$SidsProtegidosAdicionais = @(),
          [int[]]$RidsDominio = $Script:RidsGruposProtegidosDominio, [int[]]$RidsFloresta = $Script:RidsGruposProtegidosFloresta,
          [string[]]$SidsBuiltin = $Script:SidsGruposProtegidosBuiltin, [hashtable]$Nomes = $Script:NomesGruposProtegidos)
    $dominio = if ($Topologia) { $Topologia.DominioDns } else { $null }
    $r = { param($P, $C, $M, $Conta = $null, [string[]]$G = @()) [pscustomobject]@{ Privilegiada = $P; Codigo = $C; Motivo = $M; Conta = $Conta; Dominio = $dominio; GruposProtegidos = @($G); Fonte = 'tokenGroups' } }
    if ($ErroAdaptador) { return (& $r $null 'AD_ADAPTADOR' ('adaptador LDAP indisponível ({0})' -f $ErroAdaptador)) }
    if (-not $Topologia -or -not $Topologia.Encontrado) { return (& $r $null 'AD_DOMINIO_NAO_RESOLVIDO' 'domínio do SID não resolvido') }
    if (-not $Busca -or $Busca.Sucesso -ne $true) { return (& $r $null 'AD_CONSULTA_FALHOU' ('busca do objeto falhou: {0}' -f $(if ($Busca) { $Busca.Erro } else { 'não executada' }))) }
    $objs = @(@($Busca.Objetos) | Where-Object { $_ })
    if (@($objs | Where-Object { @($_.SidHistorico) -contains $Sid }).Count) { return (& $r $null 'AD_SIDHISTORY' 'SID em sIDHistory (conta migrada): identidade ambígua') }
    $porSid = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
    if ($porSid.Count -eq 0) { return (& $r $null 'AD_OBJETO_AUSENTE' 'nenhum objeto com este objectSid') }
    if ($objs.Count -gt 1) { return (& $r $null 'AD_AMBIGUO' ('{0} objetos correspondem ao SID' -f $objs.Count)) }
    $o = $porSid[0]
    # 1) adminCount: VETO conservador
    $veto = ConvertTo-PrivilegioAdminCount $(if ($o.PSObject.Properties['AdminCount']) { $o.AdminCount } else { $null })
    if ($null -eq $veto) { return (& $r $null 'AD_ADMINCOUNT_ILEGIVEL' ('adminCount ilegível: {0}' -f $o.AdminCount) $o.Sam) }
    if ($veto -eq $true) { return (& $r $true 'AD_PRIVILEGIADA' 'adminCount=1 — é ou foi membro de grupo protegido (veto conservador)' $o.Sam) }
    # 2) conjunto protegido (domínio da conta, builtin, raiz da floresta, adicionais)
    $domSid = "$($Topologia.DominioSid)"
    if (-not $domSid) { return (& $r $null 'AD_DOMINIO_NAO_RESOLVIDO' 'SID do domínio da conta ausente na topologia' $o.Sam) }
    $prot = @{}
    foreach ($x in $RidsDominio) { $prot[('{0}-{1}' -f $domSid, $x)] = $Nomes["$x"] }
    foreach ($x in $SidsBuiltin) { $prot[$x] = $Nomes[$x] }
    $raiz = "$($Topologia.RaizFlorestaSid)"
    if ($raiz) { foreach ($x in $RidsFloresta) { $prot[('{0}-{1}' -f $raiz, $x)] = $Nomes["$x"] } }
    foreach ($x in @($SidsProtegidosAdicionais)) { if ($x) { $prot["$x".ToUpperInvariant()] = 'SID protegido configurado' } }
    # 3) grupo primário
    $pg = if ($o.PSObject.Properties['PrimaryGroupId']) { "$($o.PrimaryGroupId)".Trim() } else { '' }
    if ($pg -notmatch '^\d+$') { return (& $r $null 'AD_GRUPO_PRIMARIO_ILEGIVEL' 'primaryGroupID ausente ou ilegível — associação não verificável' $o.Sam) }
    $pgSid = '{0}-{1}' -f $domSid, $pg
    if ($prot.ContainsKey($pgSid)) { return (& $r $true 'AD_PRIVILEGIADA' ('grupo PRIMÁRIO protegido: {0} ({1})' -f $prot[$pgSid], $pgSid) $o.Sam @($pgSid)) }
    # 4) associação transitiva atual (tokenGroups)
    if (-not $Grupos -or $Grupos.Sucesso -ne $true) { return (& $r $null 'AD_GRUPOS_NAO_VERIFICADOS' ('associação transitiva a grupos protegidos não lida (tokenGroups): {0}' -f $(if ($Grupos -and $Grupos.Erro) { $Grupos.Erro } else { 'não consultada' })) $o.Sam) }
    if ("$($Grupos.SidObjeto)" -ne $Sid) { return (& $r $null 'AD_SID_DIVERGENTE' ('a leitura de grupos devolveu outro objectSid ({0})' -f $Grupos.SidObjeto) $o.Sam) }
    $achados = @(@($Grupos.TokenGroups) | Where-Object { $_ -and $prot.ContainsKey("$_".ToUpperInvariant()) } | ForEach-Object { "$_".ToUpperInvariant() } | Select-Object -Unique)
    if ($achados.Count) { return (& $r $true 'AD_PRIVILEGIADA' ('membro (transitivo) de grupo protegido: {0}' -f (($achados | ForEach-Object { '{0} ({1})' -f $prot[$_], $_ }) -join ', ')) $o.Sam $achados) }
    # 5) contexto de floresta
    if (-not $raiz) { return (& $r $null 'AD_FLORESTA_INDET' 'raiz da floresta não identificada: Enterprise/Schema Admins não verificáveis' $o.Sam) }
    if ($raiz -ne $domSid -or [int]("0$($Topologia.DominiosFloresta)") -ne 1) {
        return (& $r $null 'AD_FLORESTA_MULTIDOMINIO' ('floresta com mais de um domínio ou conta fora da raiz ({0}): vínculos a grupos universais de outros domínios (ex.: Enterprise/Schema Admins) não são garantidos por um DC do domínio da conta' -f $Topologia.DominioDns) $o.Sam)
    }
    return (& $r $false 'AD_SEM_PRIVILEGIO' ('tokenGroups ({0} grupo(s), transitivo, inclui o primário {1}) sem grupo protegido; adminCount sem veto; floresta de domínio único' -f @($Grupos.TokenGroups).Count, $pgSid) $o.Sam)
}

function Test-PrecisaPrivilegioAD {
    <#
      PURA (rc8): o levantamento (Manual/Inativos365) consulta o privilégio no
      AD só quando ele é o ÚNICO motivo restante de um perfil de domínio —
      assim nenhuma consulta de rede é feita para perfis já bloqueados.
    #>
    param([string]$Tipo, [object[]]$Motivos = @())
    if ($Tipo -ne 'Domínio') { return $false }
    $c = @(@($Motivos) | ForEach-Object { if ("$_" -match '^\[([A-Z_]+)\]') { $Matches[1] } })
    return (($c -contains 'AD_PRIVILEGIO_INDET') -and (@($c | Where-Object { $_ -ne 'AD_PRIVILEGIO_INDET' }).Count -eq 0))
}

function Get-PrivilegioContaAD {
    <#
      EFEITO (rede, somente leitura; rc8; 7.5): privilégio da conta de domínio
      -Sid no AD, pelo adaptador LDAP da política (assinatura + selagem,
      tempo-limite, sem RSAT, NENHUMA escrita):
        1. topologia do domínio do SID (com a raiz da floresta);
        2. objeto por objectSid (adminCount, primaryGroupID) — PDC primeiro,
           no máximo 2 servidores;
        3. tokenGroups do MESMO objeto no MESMO DC (associação transitiva
           atual, inclusive grupo primário).
      Decisão pura em Get-AvaliacaoPrivilegioAD. -CacheTopologia reaproveita a
      descoberta SÓ na rodada; a revalidação antes da remoção chama sem cache.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [hashtable]$CacheTopologia = $null)
    $timeout = [Math]::Max(1, [int]$Script:Config.TimeoutConsultaADSegundos)
    $extras = @($Script:Config.SidsProtegidosAdicionais)
    $sidObj = $null; try { $sidObj = New-Object Security.Principal.SecurityIdentifier($Sid) } catch { }
    $domSid = if ($sidObj -and $sidObj.AccountDomainSid) { $sidObj.AccountDomainSid.Value } else { $null }
    if (-not $domSid) { return (Get-AvaliacaoPrivilegioAD -Sid $Sid -Topologia ([pscustomobject]@{ Encontrado = $false; DominioDns = $null }) -SidsProtegidosAdicionais $extras) }
    $ad = Initialize-AdaptadorLDAP
    if (-not $ad.Disponivel) { return (Get-AvaliacaoPrivilegioAD -Sid $Sid -ErroAdaptador $ad.Erro -SidsProtegidosAdicionais $extras) }
    $topo = $null
    if ($CacheTopologia -and $CacheTopologia.ContainsKey($domSid)) {
        $c = $CacheTopologia[$domSid]
        $topo = if ($c -is [hashtable] -and $c.ContainsKey('Topologia')) { $c.Topologia } else { $c }
    }
    if (-not $topo) {
        $topo = Get-TopologiaDominioAD -SidDominio $domSid -TimeoutSeg ([Math]::Min(240, $timeout * 3))
        if ($CacheTopologia -and $topo.Encontrado -and $topo.Completo) { $CacheTopologia[$domSid] = @{ Topologia = $topo; ColetadaEmSeg = (Get-SegundosMonotonicos); Origem = 'descoberta' } }
    }
    $busca = $null; $grupos = $null
    if ($topo.Encontrado) {
        $dcs = @(@($topo.DCs) | Where-Object { $_ -and "$($_.Nome)" })
        $ordem = @(@($dcs | Where-Object { "$($_.Nome)" -ieq "$($topo.Pdc)" }) + @($dcs | Where-Object { "$($_.Nome)" -ine "$($topo.Pdc)" }) | Select-Object -First 2)
        foreach ($s in $ordem) { $busca = Read-ObjetoADPorSid -Servidor $s.Nome -DominioDns $topo.DominioDns -Sid $Sid -TimeoutSeg $timeout; if ($busca.Sucesso) { break } }
        $objs = @(if ($busca -and $busca.Sucesso) { $busca.Objetos })
        $unico = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
        if ($objs.Count -eq 1 -and $unico.Count -eq 1 -and $unico[0].Guid) {
            $grupos = Read-GruposTokenAD -Servidor $busca.Servidor -ObjectGuid $unico[0].Guid -TimeoutSeg $timeout
        }
    }
    $av = Get-AvaliacaoPrivilegioAD -Sid $Sid -Topologia $topo -Busca $busca -Grupos $grupos -SidsProtegidosAdicionais $extras
    Write-Log ('Privilégio no AD de {0}: {1} [{2}] ({3})' -f $Sid, $(if ($av.Privilegiada -eq $true) { 'PRIVILEGIADA' } elseif ($av.Privilegiada -eq $false) { 'sem privilégio (verificado)' } else { 'INDETERMINADO' }), $av.Codigo, $av.Motivo) 'DETAL' -SemConsole
    return $av
}

function Read-GruposTokenAD {
    <#
      EFEITO (rede, somente leitura; 7.5): tokenGroups — atributo CONSTRUÍDO
      com os grupos de segurança TRANSITIVOS do objeto (aninhamento e grupo
      primário) — e objectSid do objeto <GUID=...> NESTE DC. Só existe em busca
      de escopo Base. Nenhuma escrita LDAP.
    #>
    param([Parameter(Mandatory = $true)][string]$Servidor, [Parameter(Mandatory = $true)][string]$ObjectGuid, [int]$TimeoutSeg = 15)
    $bloco = {
        param($Servidor, $Guid, $TimeoutSeg)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices.Protocols
        $t = [TimeSpan]::FromSeconds($TimeoutSeg)
        $c = New-Object System.DirectoryServices.Protocols.LdapConnection((New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($Servidor, 389, $false, $false)))
        try {
            $c.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
            $c.SessionOptions.ProtocolVersion = 3; $c.SessionOptions.Signing = $true; $c.SessionOptions.Sealing = $true
            $c.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
            $c.Timeout = $t
            $c.Bind()
            $req = New-Object System.DirectoryServices.Protocols.SearchRequest(('<GUID={0}>' -f $Guid), '(objectClass=*)', [System.DirectoryServices.Protocols.SearchScope]::Base, [string[]]@('tokenGroups', 'objectSid'))
            $req.TimeLimit = $t
            $resp = [System.DirectoryServices.Protocols.SearchResponse]$c.SendRequest($req, $t)
            if ($resp.Entries.Count -ne 1) { throw ('{0} entrada(s) para o GUID {1}' -f $resp.Entries.Count, $Guid) }
            $a = $resp.Entries[0].Attributes
            if (-not $a.Contains('tokenGroups')) { throw 'tokenGroups não retornado pelo DC' }
            $tg = @($a['tokenGroups'].GetValues([byte[]]) | ForEach-Object { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$_, 0)).Value })
            if ($tg.Count -eq 0) { throw 'tokenGroups vazio (a conta sempre tem ao menos o grupo primário)' }
            $sb = if ($a.Contains('objectSid')) { @($a['objectSid'].GetValues([byte[]]))[0] } else { $null }
            [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; TokenGroups = @($tg)
                               SidObjeto = $(if ($sb) { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$sb, 0)).Value } else { $null }); Erro = $null }
        } finally { $c.Dispose() }
    }
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($Servidor, $ObjectGuid, $TimeoutSeg) -TimeoutSeg ($TimeoutSeg + 5)
    if ($r.Concluido -and @($r.Resultado).Count -eq 1 -and -not $r.Erro) { return @($r.Resultado)[0] }
    return [pscustomobject]@{ Servidor = $Servidor; Sucesso = $false; TokenGroups = @(); SidObjeto = $null; Erro = $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }) }
}
function ConvertTo-ResumoEvidenciaAD {
    <# PURA (rc6): resumo da evidência AD para o relatório por alvo (sem objetos .NET). #>
    param($Evidencia, [double]$AgoraSeg = 0)
    if (-not $Evidencia -or -not $Evidencia.Avaliacao) { return $null }
    $a = $Evidencia.Avaliacao
    $fmt = { param($d) if ($d) { ([datetime]$d).ToString('o') } else { $null } }
    return [pscustomobject]@{
        Estado = $a.Estado; Codigo = $a.Codigo; Motivo = $a.Motivo; Dominio = $a.DominioDns; DominioSid = $a.DominioSid; Objeto = $a.ObjetoDn; Conta = $a.Conta
        Habilitada = $a.Habilitada; LastLogonTimestampUtc = (& $fmt $a.LastLogonTimestampUtc); MaiorLastLogonUtc = (& $fmt $a.MaiorLastLogonUtc)
        DcMaiorLastLogon = $a.DcMaiorLastLogon; MaiorLogonUtc = (& $fmt $a.MaiorLogonUtc); FonteMaiorLogon = $a.FonteMaiorLogon
        DcsEsperados = @($a.DcsEsperados); DcsRespondentes = @($a.DcsRespondentes); DcsSemResposta = @($a.DcsSemResposta); Rodcs = @($a.Rodcs)
        CoberturaCompleta = [bool]$a.Completo; OrigemDominio = $a.OrigemTopologia; OrigemTopologia = $Evidencia.OrigemTopologia; IdadeTopologiaSeg = $Evidencia.IdadeTopologiaSeg
        ConsultadoEmParedeUtc = $Evidencia.ConsultadoEmParedeUtc; IdadeEvidenciaSeg = $(if ($AgoraSeg -gt 0) { [Math]::Round($AgoraSeg - [double]$Evidencia.ConsultadoEmSeg, 1) } else { $null })
        Cancelado = [bool]$Evidencia.Cancelado
        Privilegiada = $(if ($a.PSObject.Properties['Privilegiada']) { $a.Privilegiada } else { $null })   # rc8 — adminCount (só veto na 7.5)
        # 7.5 — dimensões separadas
        Cobertura = $(if ($a.PSObject.Properties['Cobertura']) { $a.Cobertura } else { $null })
        DadosValidos = $(if ($a.PSObject.Properties['DadosValidos']) { $a.DadosValidos } else { $null })
        Atividade = $(if ($a.PSObject.Properties['Atividade']) { $a.Atividade } else { $null })
    }
}

function Get-StatusConsultaAD {
    <#
      PURA (rc6): situação agregada das consultas de uma rodada, para o painel e o relatório.
        NaoConsultada | Completa | Parcial | Indisponivel | Falha
      Nunca inferida por WTS, logon em cache ou ingresso da máquina.
    #>
    param([object[]]$Avaliacoes = @())
    $av = @(@($Avaliacoes) | Where-Object { $_ })
    if ($av.Count -eq 0) { return 'NaoConsultada' }
    $indisp = @($av | Where-Object { $_.Codigo -in @('AD_ADAPTADOR', 'AD_DOMINIO_NAO_RESOLVIDO', 'AD_DESCOBERTA') }).Count
    $falha = @($av | Where-Object { $_.Estado -eq 'Falha' }).Count
    $ok = @($av | Where-Object { $_.Completo -eq $true }).Count
    if ($ok -eq $av.Count) { return 'Completa' }
    if ($indisp -eq $av.Count) { return 'Indisponivel' }
    if ($falha -gt 0 -and $ok -eq 0 -and ($falha -eq $av.Count)) { return 'Falha' }
    return 'Parcial'
}

function Get-PosCondicaoPerfil {
    <#
      EFEITO (leitura; rc6): pós-condição LOCAL por SID e caminho — nunca declara
      sucesso com remoção parcial. 7.5 — -VerificarConta (identidade LOCAL):
      a conta também precisa estar ausente (confirmação positiva por SID).
      Resíduo (conta, Win32_UserProfile, pasta ou ProfileList) => Completa=$false.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [Parameter(Mandatory = $true)][string]$Caminho, [switch]$VerificarConta)
    $perfilAusente = $null
    try { $perfilAusente = -not (Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$Sid'" -ErrorAction Stop) } catch { $perfilAusente = $null }
    $pastaAusente = -not (Test-Path -LiteralPath $Caminho)
    $chaveAusente = -not (Test-Path -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$Sid")
    $contaAusente = if ($VerificarConta) { Test-ContaLocalAusentePorSid -Sid $Sid } else { $true }
    return [pscustomobject]@{ PerfilAusente = $perfilAusente; PastaAusente = $pastaAusente; ChaveAusente = $chaveAusente; ContaAusente = $contaAusente
                              Completa = (($perfilAusente -eq $true) -and $pastaAusente -and $chaveAusente -and ($contaAusente -eq $true)) }
}

function Confirm-PoliticaInativosAD {
    <# 7.5 — compatibilidade: confirmação única do plano ("EXCLUIR <n>"), a mesma de todas as regras. #>
    param([object[]]$Alvos = @())
    return (Confirm-UserDeletion -Selecionados @($Alvos))
}

function Invoke-PoliticaInativos9MesesAD {
    <#
      7.5 — atalho LEGADO (opção 13; tarefas AvaliarInativosAD e
      RemoverPerfisInativosAD) da regra AD >9 meses pelo FLUXO ÚNICO.
      Mudança de contrato da 7.5: a regra é INDEPENDENTE do uso local (o logon
      no AD há mais de 9 meses de calendário basta); sessão, perfil carregado,
      processos, privilégio e demais proteções continuam bloqueando. SEM backup.
      Autorização: PermitirPoliticaAD9Meses (PermitirRemoverPerfisInativosAD é
      legada) + trava global + PermitirRemoverPerfilDominio. Remove só o perfil
      LOCAL; a conta no AD é preservada. Menu sem autorização => só avalia;
      automação sem autorização => BLOQUEADO. O relatório por alvo continua em
      $Script:Estado.PoliticaInativosAD.
    #>
    param([string]$Origem = 'Menu', [switch]$SomenteLevantamento)
    Invoke-PoliticasPerfis -Escopo 'AD9Meses' -Acao $(if ($SomenteLevantamento) { 'Avaliar' } else { 'Remover' }) -Origem $Origem -ConsultarAD -NomeModulo $Script:NomeModuloInativosAD
}

# =============================================================================
#  SEÇÃO 10c — 7.5: POLÍTICAS DE PERFIS — DECISÃO ÚNICA
#  Uma só função decide regra, motivos, datas, backup e ações permitidas
#  (Get-DecisaoPoliticaPerfil, PURA). Menu, seleção, auditoria, simulação,
#  CLI/Corporativo, confirmação, execução e revalidação usam essa decisão:
#  nenhum deles compara idade, escolhe regra ou decide backup sozinho.
#    Local365  uso local há mais de 365 dias             SEM backup (precede)
#    AD9Meses  logon no AD há mais de 9 meses (calendário), independente do
#              uso local; remove só o perfil local; conta AD preservada  SEM backup
#    Local180  uso local há mais de 180 dias             backup VERIFICADO
#  Precedência Local365 > AD9Meses > Local180 > preservar. Proteções (sessão,
#  perfil carregado, processos, administradores...) bloqueiam em qualquer regra.
#  AD indisponível NÃO é AD inativo; ausência de histórico local não comprova
#  180/365 dias; nada é gravado no AD.
# =============================================================================

function Get-AvaliacaoUsoLocal {
    <#
      PURA (7.5): evidência de USO LOCAL (Get-UltimoUsoPerfil) -> prova.
      Fontes e confiabilidade:
        CONFIÁVEIS  Win32_UserProfile.LastUseTime — gravado pelo serviço de
                    perfis ao carregar/descarregar o perfil. Serviços e agentes
                    que carregam o hive também o atualizam, e há builds que o
                    renovam para vários perfis: o erro é sempre para MAIS
                    RECENTE (seguro — preserva). Conta local: LastLogon do SAM.
        AUXILIARES  NTUSER.DAT e carimbo da pasta — antivírus, backup e
                    indexação os tocam: só deixam a data MAIS recente; nunca
                    provam inatividade sozinhos.
        NÃO USADAS  log de Segurança (4624/4634): é rotacionado e pode ser
                    limpo — ausência de evento não prova ausência de logon.
      Estado: Valido | SemFonte | Futuro (além de agora + 5 min).
    #>
    param($Uso, $AgoraUtc = $null)
    $mk = { param($E, $U, $F, $C, $M, [bool]$Aux = $false) [pscustomobject]@{ Estado = $E; UltimoUsoUtc = $U; Fonte = $F; Confiabilidade = $C; AuxiliarMaisRecente = $Aux; Motivo = $M } }
    if (-not $Uso -or -not $Uso.TemFonteConfiavel -or -not $Uso.DataConservadora) {
        return (& $mk 'SemFonte' $null 'nenhuma' 'Nenhuma' 'sem fonte confiável de último uso local (LastUseTime do perfil ou LastLogon da conta local) — ausência de histórico não comprova inatividade')
    }
    $u = ([datetime]$Uso.DataConservadora).ToUniversalTime()
    $aux = $false
    if ($Uso.PSObject.Properties['UltimoUsoAuxiliar'] -and $Uso.UltimoUsoAuxiliar -and $Uso.PSObject.Properties['UltimoUsoConfiavel'] -and $Uso.UltimoUsoConfiavel) {
        $aux = ([datetime]$Uso.UltimoUsoAuxiliar) -gt ([datetime]$Uso.UltimoUsoConfiavel)
    }
    $fonte = if ($aux) { '{0} (auxiliar mais recente que {1})' -f $Uso.FonteAuxiliar, $Uso.FonteConfiavel } else { "$($Uso.FonteConfiavel)" }
    if ($null -ne $AgoraUtc -and $u -gt ([datetime]$AgoraUtc).AddMinutes(5)) {
        return (& $mk 'Futuro' $u $fonte 'Confiavel' ('último uso local no futuro ({0:u}) — relógio ou dado inconsistente' -f $u) $aux)
    }
    return (& $mk 'Valido' $u $fonte 'Confiavel' ('último uso local em {0:u} ({1})' -f $u, $fonte) $aux)
}

function Get-DecisaoPoliticaPerfil {
    <#
      PURA (7.5) — DECISÃO ÚNICA da política efetiva de um perfil ou de uma
      conta local sem perfil.
        -Evidencia  Tipo, SemPerfil, Local (Get-AvaliacaoUsoLocal), AD
                    (Get-AvaliacaoAtividadeAD; $null = NÃO consultado) e
                    Protecoes (motivos não temporais: administrador, sessão...);
        -Referencia Vigente, AgoraUtc, Motivo (referência temporal VALIDADA);
        -Permissoes Local180/AD9Meses/Local365 (Get-AutorizacaoRegra) e
                    ExigirContaADDesabilitada;
        -Escopo     Todas | Local180 | AD9Meses | Local365 — FILTRA o que a opção
                    executa; nunca muda a regra efetiva nem o backup do alvo.
      Comparação ESTRITA "<" (exatamente no limite não excede); 9 meses são de
      CALENDÁRIO (nunca 270 dias); tudo em UTC.
      Estado: Autorizado | NaoAutorizado (regra satisfeita sem permissão:
      bloqueio EXPLÍCITO, sem cair em outra regra) | Bloqueado (proteção) |
      Indeterminado (prova ausente, ilegível, futura ou incompleta) |
      Preservado (atividade recente) | ForaDoEscopo (regra efetiva ≠ opção).
      Backup: Local180 Obrigatorio; AD9Meses e Local365 Nenhum.
    #>
    param($Evidencia, $Referencia, $Permissoes = $null,
          [ValidateSet('Todas', 'Local180', 'AD9Meses', 'Local365')][string]$Escopo = 'Todas')
    $rot = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias'; Nenhuma = 'nenhuma' }
    $ordem = @('Local365', 'AD9Meses', 'Local180')
    $agU = $null
    if ($Referencia -and $null -ne $Referencia.AgoraUtc) {
        $ag = [datetime]$Referencia.AgoraUtc
        $agU = if ($ag.Kind -eq [DateTimeKind]::Local) { $ag.ToUniversalTime() } else { [datetime]::SpecifyKind($ag, [DateTimeKind]::Utc) }
    }
    $vig = [bool]($Referencia -and $Referencia.Vigente -eq $true -and $null -ne $agU)
    $lim180 = $null; $lim365 = $null; $lim9 = $null
    if ($null -ne $agU) { $lim180 = $agU.AddDays(-180); $lim365 = $agU.AddDays(-365); $lim9 = Get-LimiteInatividadeMesesUtc -AgoraUtc $agU }
    $tipo = "$($Evidencia.Tipo)"; $semPerfil = [bool]$Evidencia.SemPerfil
    $loc = $Evidencia.Local; $ad = $Evidencia.AD
    $estLoc = if ($loc) { "$($loc.Estado)" } else { 'SemFonte' }
    $r = { param($S, $C, $M, $I = $false, $A = $true) [pscustomobject]@{ Satisfeita = [bool]$S; Codigo = $C; Motivo = "$M"; Indeterminada = [bool]$I; Aplicavel = [bool]$A } }
    $regras = [ordered]@{}
    if (-not $vig) {
        $mot = 'idade não comprovada — referência temporal não vigente{0}' -f $(if ($Referencia -and $Referencia.Motivo) { ': ' + $Referencia.Motivo } else { '' })
        foreach ($k in $ordem) { $regras[$k] = & $r $false 'SEM_REFERENCIA' $mot $true }
        if ($semPerfil) { $regras['Local180'] = & $r $false 'SEM_PERFIL' 'conta sem perfil: a Local >180 dias só se aplica a perfis' $false $false }
        if ($tipo -ne 'Domínio') { $regras['AD9Meses'] = & $r $false 'AD_NAO_APLICAVEL' ('identidade {0}: a AD >9 meses só se aplica a contas de domínio' -f $tipo) $false $false }
    } else {
        # ---- uso local ----
        if ($estLoc -eq 'Valido') {
            $u = [datetime]$loc.UltimoUsoUtc
            $dias = ($agU - $u).TotalDays
            $regras['Local365'] = if ($u -lt $lim365) { & $r $true 'EXCEDIDA' ('uso local em {0:u} ({1}), há {2} dias — mais de 365' -f $u, $loc.Fonte, [Math]::Floor($dias)) }
                                  else { & $r $false 'ABAIXO_LIMITE' ('uso local há {0:N2} dia(s) — não ultrapassa 365' -f $dias) }
            $regras['Local180'] = if ($u -lt $lim180) { & $r $true 'EXCEDIDA' ('uso local em {0:u} ({1}), há {2} dias — mais de 180' -f $u, $loc.Fonte, [Math]::Floor($dias)) }
                                  else { & $r $false 'ABAIXO_LIMITE' ('uso local há {0:N2} dia(s) — não ultrapassa 180' -f $dias) }
        } elseif ($estLoc -eq 'Futuro') {
            foreach ($k in 'Local365', 'Local180') { $regras[$k] = & $r $false 'DATA_FUTURA' $loc.Motivo $true }
        } else {
            foreach ($k in 'Local365', 'Local180') { $regras[$k] = & $r $false 'SEM_FONTE' 'sem fonte confiável de último uso local — ausência de histórico não comprova 180/365 dias' $true }
        }
        if ($semPerfil) { $regras['Local180'] = & $r $false 'SEM_PERFIL' 'conta sem perfil: a Local >180 dias só se aplica a perfis (backup)' $false $false }
        # ---- AD (independente do uso local) ----
        if ($tipo -ne 'Domínio') { $regras['AD9Meses'] = & $r $false 'AD_NAO_APLICAVEL' ('identidade {0}: a AD >9 meses só se aplica a contas de domínio' -f $tipo) $false $false }
        elseif ($estLoc -eq 'Futuro') { $regras['AD9Meses'] = & $r $false 'LOCAL_DATA_FUTURA' 'uso local no futuro: dados inconsistentes — nenhuma regra por idade é aplicada' $true }
        elseif (-not $ad) { $regras['AD9Meses'] = & $r $false 'AD_NAO_CONSULTADO' 'atividade no AD não consultada nesta avaliação — "não consultado" não é "inativo"' $true }
        else {
            switch ("$($ad.Estado)") {
                'InativoConfirmado' {
                    if ($null -eq $ad.LimiteUtc -or ([datetime]$ad.LimiteUtc) -ne $lim9) { $regras['AD9Meses'] = & $r $false 'AD_LIMITE_DIVERGENTE' 'evidência AD avaliada com outro limite de data — reavaliar' $true }
                    elseif ($Permissoes -and $Permissoes.ExigirContaADDesabilitada -and $ad.Habilitada -ne $false) {
                        $regras['AD9Meses'] = & $r $false 'AD_HABILITADA' ('ExigirContaADDesabilitada=true e a conta no AD {0}' -f $(if ($ad.Habilitada -eq $true) { 'está HABILITADA' } else { 'tem estado Enabled desconhecido' }))
                    } else { $regras['AD9Meses'] = & $r $true 'AD_INATIVO' $ad.Motivo }
                }
                'AtivoRecente' { $regras['AD9Meses'] = & $r $false 'AD_RECENTE' $ad.Motivo }
                default { $regras['AD9Meses'] = & $r $false $(if ("$($ad.Codigo)") { "$($ad.Codigo)" } else { 'AD_INDET' }) $ad.Motivo $true }
            }
        }
    }
    # ---- regra efetiva (precedência) ----
    $efetiva = 'Nenhuma'
    foreach ($k in $ordem) { if ($regras[$k].Satisfeita) { $efetiva = $k; break } }

    # ---- estado ----
    $prot = @(@($Evidencia.Protecoes) | Where-Object { "$_" })
    $codProt = @($prot | ForEach-Object { if ("$_" -match '^\[([A-Z0-9_]+)\]') { $Matches[1] } })
    $protDef = @($codProt | Where-Object { $_ -notmatch '_INDET$' -and $_ -ne 'TIPO' })
    $aplic = @($ordem | Where-Object { $regras[$_].Aplicavel })
    $motRegras = @($aplic | ForEach-Object { '[{0}] {1}: {2}' -f $regras[$_].Codigo, $rot[$_], $regras[$_].Motivo })
    if (-not $vig) {
        $motRegras = @(('[RELOGIO] {0}' -f $regras['Local365'].Motivo))
    }
    $estado = $null; $motivos = @()
    if ($Escopo -eq 'AD9Meses' -and $tipo -ne 'Domínio') {
        $estado = 'ForaDoEscopo'; $motivos = @(('[ESCOPO] identidade {0}: a AD >9 meses só avalia perfis de conta de domínio' -f $tipo)) + $prot
    } elseif ($Escopo -eq 'Local180' -and $semPerfil) {
        $estado = 'ForaDoEscopo'; $motivos = @('[ESCOPO] conta sem perfil: a Local >180 dias só remove perfis (com backup)') + $prot
    } elseif ($efetiva -eq 'Nenhuma') {
        # proteção COMPROVADA (carregado, sessão, administrador...) => Bloqueado, sem
        # depender de prova de idade; senão prova ausente => Indeterminado; atividade => Preservado
        $indet = (@($aplic | Where-Object { $regras[$_].Indeterminada }).Count -gt 0) -or (-not $vig)
        $estado = if ($protDef.Count) { 'Bloqueado' } elseif ($indet) { 'Indeterminado' } else { 'Preservado' }
        $motivos = @($prot) + @($motRegras)
    } elseif ($prot.Count) {
        $estado = if ($protDef.Count) { 'Bloqueado' } else { 'Indeterminado' }
        $motivos = @($prot)
    } elseif ($Escopo -ne 'Todas' -and $efetiva -ne $Escopo) {
        $estado = 'ForaDoEscopo'
        $motivos = @(('[REGRA_EFETIVA] a regra efetiva é {0} (precedência) — fora do escopo {1}; o backup segue a regra efetiva' -f $rot[$efetiva], $rot[$Escopo]))
    } else {
        $pr = if ($Permissoes -and $Permissoes.PSObject.Properties[$efetiva]) { $Permissoes.$efetiva } else { $null }
        if (-not $pr -or $pr.Autorizado -ne $true) {
            $estado = 'NaoAutorizado'
            $motivos = if ($pr) { @($pr.Motivos) } else { @('[TRAVA] permissões da regra não informadas') }
        } else { $estado = 'Autorizado' }
    }

    # ---- backup e ações: SEMPRE da regra efetiva ----
    $backup = switch ($efetiva) { 'Local180' { 'Obrigatorio' } 'AD9Meses' { 'Nenhum' } 'Local365' { 'Nenhum' } default { 'NaoSeAplica' } }
    $acoes = @()
    switch ($efetiva) {
        'Local180' { $acoes += 'BackupVerificado'; if ($tipo -eq 'Local') { $acoes += 'RemoverContaLocal' }; $acoes += 'RemoverPerfil' }
        'AD9Meses' { $acoes += 'RemoverPerfil' }
        'Local365' { if ($tipo -eq 'Local') { $acoes += 'RemoverContaLocal' }; if (-not $semPerfil) { $acoes += 'RemoverPerfil' } }
    }
    $txtLocal = if ($estLoc -eq 'Valido' -or $estLoc -eq 'Futuro') { 'em {0:u} ({1})' -f ([datetime]$loc.UltimoUsoUtc), $loc.Fonte } else { 'sem prova' }
    $expl = switch ($efetiva) {
        'Local365' { 'Local >365 dias: {0}. Precede AD >9 meses e Local >180 dias. SEM backup.' -f $regras['Local365'].Motivo }
        'AD9Meses' { 'AD >9 meses (classificação pelo AD, independente do uso local): {0}. Uso local {1} — não exigido pela regra. Remove só o perfil local; a conta no AD é preservada. SEM backup.' -f $regras['AD9Meses'].Motivo, $txtLocal }
        'Local180' { 'Local >180 dias: {0}. Backup verificado obrigatório antes de remover.' -f $regras['Local180'].Motivo }
        default    { 'nenhuma regra satisfeita — preservado' }
    }
    $datas = [pscustomobject]@{
        AgoraUtc = $agU; Limite180Utc = $lim180; Limite365Utc = $lim365; Limite9MesesUtc = $lim9
        LocalUtc = $(if ($estLoc -eq 'Valido' -or $estLoc -eq 'Futuro') { [datetime]$loc.UltimoUsoUtc } else { $null })
        LocalFonte = $(if ($loc) { $loc.Fonte } else { 'nenhuma' }); LocalEstado = $estLoc
        ADUtc = $(if ($ad -and $ad.MaiorLogonUtc) { [datetime]$ad.MaiorLogonUtc } else { $null }); ADFonte = $(if ($ad) { $ad.FonteMaiorLogon } else { $null })
        ADEstado = $(if ($tipo -ne 'Domínio') { 'NaoAplicavel' } elseif ($ad) { "$($ad.Estado)" } else { 'NaoConsultado' })
        ADCobertura = $(if ($ad -and $ad.PSObject.Properties['Cobertura']) { $ad.Cobertura } else { $null })
    }
    return [pscustomobject]@{
        Regra = $efetiva; Rotulo = $rot[$efetiva]; Estado = $estado; Escopo = $Escopo
        Candidato = (($efetiva -ne 'Nenhuma') -and ($prot.Count -eq 0)); Autorizado = ($estado -eq 'Autorizado')
        Backup = $backup; Acoes = @($acoes); AcoesPermitidas = @(if ($estado -eq 'Autorizado') { $acoes })
        Origem = $(switch ($efetiva) { 'AD9Meses' { 'AD' } 'Nenhuma' { '' } default { 'Local' } }); Explicacao = $expl
        Motivos = @($motivos | Select-Object -Unique); Protecoes = @($prot); Regras = [pscustomobject]$regras; Datas = $datas
        Tipo = $tipo; SemPerfil = $semPerfil; ReferenciaVigente = $vig
    }
}

function Get-MotivosTemporaisRegra {
    <#
      PURA (7.5): motivos TEMPORAIS de uma decisão vistos por UMA regra (escopo
      de Test-ProtectedUser e das revalidações): vazio quando a regra efetiva é
      a pedida; [REGRA_EFETIVA] quando outra regra tem precedência; senão o
      código da própria regra ([ABAIXO_LIMITE], [SEM_FONTE], [AD_RECENTE]...).
    #>
    param($Decisao, [ValidateSet('Local180', 'AD9Meses', 'Local365')][string]$Regra)
    $rot = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias' }
    if (-not $Decisao.ReferenciaVigente) {
        return @(('[RELOGIO] {0}' -f $Decisao.Regras.$Regra.Motivo), ('[SEM_REFERENCIA] {0}' -f $Decisao.Regras.$Regra.Motivo))
    }
    if ($Decisao.Regra -eq $Regra) { return @() }
    $x = $Decisao.Regras.$Regra
    if ($x.Satisfeita) { return @(('[REGRA_EFETIVA] a regra efetiva é {0} (precedência) — fora do escopo {1}; o backup segue a regra efetiva' -f $Decisao.Rotulo, $rot[$Regra])) }
    return @(('[{0}] {1}' -f $x.Codigo, $x.Motivo))
}

function Get-ReferenciaTemporalDecisao {
    <# 7.5 — referência para a decisão única: vigente (evidência validada, âncora coerente) e o "agora" validado. Lê só o estado. #>
    $vig = [bool](Test-ReferenciaTemporalVigente)
    $ag = if ($vig) { Get-AgoraUtc } else { Get-RelogioParedeUtc }
    return [pscustomobject]@{ Vigente = $vig; AgoraUtc = $ag; Motivo = $Script:Estado.MotivoReferenciaTemporal }
}

function Get-MotivosProtecaoPerfil {
    <#
      7.5 — proteções NÃO temporais de um perfil, iguais em TODAS as regras:
      SID, dependências (serviços/tarefas), privilégio LOCAL (Administradores e
      demais grupos privilegiados, inclusive aninhados, e grupos configurados),
      privilégio no AD (tokenGroups transitivo + grupo primário; adminCount é
      só VETO), SIDs protegidos adicionais, Entra ID (papéis não verificáveis),
      contas internas, perfil especial, perfil carregado, usuário atual,
      sessões e caminho. Não decide idade nem permissão.
    #>
    param($Perfil, $Admins, $ContasLocais, [string]$MachineSid, $Dependencias = $null, [string]$Tipo = '', $PrivilegioAD = $null)
    $m = @()
    $sid = "$($Perfil.SID)"
    $nome = Split-Path $Perfil.LocalPath -Leaf
    if (-not $Tipo) { $Tipo = Get-TipoIdentidade -Sid $sid -ContasLocais $ContasLocais -MachineSid $MachineSid }
    if (-not $sid -or $sid -notmatch '^S-1-') { $m += '[SID] SID inválido ou não validável' }
    $m += @(Get-BloqueioDependencia -Dependencias $Dependencias -Sid $sid -Tipo $Tipo)
    if (-not $Admins.Confiavel)          { $m += '[ADMIN_INDET] não foi possível confirmar privilégios administrativos' }
    if (-not $Admins.AninhadosCompletos) { $m += '[ADMIN_INDET] administrador INDETERMINADO (grupo aninhado não expandido)' }
    if ($Admins.Sids -contains $sid)     { $m += '[ADMIN] membro do grupo Administradores, de outro grupo local privilegiado ou de grupo protegido configurado (direto ou aninhado)' }
    if ($sid -and (@($Script:Config.SidsProtegidosAdicionais) -contains $sid.ToUpperInvariant())) { $m += '[PROTEGIDO_CONFIG] SID listado em SidsProtegidosAdicionais' }
    if ($Tipo -eq 'Domínio') {
        if ($PrivilegioAD -and $PrivilegioAD.PSObject.Properties['Privilegiada'] -and $PrivilegioAD.Privilegiada -eq $true) {
            $m += ('[AD_PRIVILEGIADA] conta administrativa/protegida no AD{0} — nunca removida' -f $(if ($PrivilegioAD.PSObject.Properties['Motivo'] -and $PrivilegioAD.Motivo) { ': ' + $PrivilegioAD.Motivo } else { '' }))
        } elseif (-not ($PrivilegioAD -and $PrivilegioAD.PSObject.Properties['Privilegiada'] -and $PrivilegioAD.Privilegiada -eq $false)) {
            $m += ('[AD_PRIVILEGIO_INDET] privilégio da conta no AD não verificado{0} — perfil preservado' -f $(if ($PrivilegioAD -and $PrivilegioAD.PSObject.Properties['Motivo'] -and $PrivilegioAD.Motivo) { ': ' + $PrivilegioAD.Motivo } else { '' }))
        }
    }
    if ($Tipo -eq 'EntraID') { $m += '[ENTRA_PRIVILEGIO_INDET] papéis do Microsoft Entra ID (ex.: administrador de dispositivo) não são verificáveis localmente — perfil preservado' }
    if ($sid -match '^S-1-5-(18|19|20)$')      { $m += '[INTERNA] conta interna do Windows (SYSTEM/LOCAL SERVICE/NETWORK SERVICE)' }
    if ($sid -match '^S-1-5-80')               { $m += '[SERVICO] conta de serviço (NT SERVICE)' }
    if ($sid -match '^S-1-5-82')               { $m += '[SERVICO] conta de pool de aplicativos (IIS)' }
    if ($sid -match '-(500|501|502|503|504)$') { $m += '[RID] RID reservado do Windows' }
    if ($Script:ContasProtegidasNome -icontains $nome) { $m += '[NOME] nome de conta protegida' }
    if ($Perfil.Special)                       { $m += '[ESPECIAL] perfil especial do Windows' }
    if ($Perfil.Loaded)                        { $m += '[CARREGADO] perfil carregado (em uso)' }
    if ($sid -eq $Script:Ambiente.UsuarioSID)  { $m += '[ATUAL] contexto de execução atual' }
    if ($Script:Ambiente.SessoesCompleto -ne $true) { $m += '[SESSAO_INDET] inventário de sessões incompleto — não é possível afirmar que não há sessão' }
    foreach ($s in @($Script:Ambiente.Sessoes)) {
        if (Test-SessaoCorresponde -Sessao $s -Sid $sid -Nome $nome) { $m += "[SESSAO] sessão ativa/desconectada ($($s.Estado))"; break }
    }
    $pai = Get-CaminhoNormalizado (Split-Path (Get-CaminhoNormalizado $Perfil.LocalPath) -Parent)
    if ($pai -ine (Get-CaminhoNormalizado $Script:RaizPerfis)) { $m += '[CAMINHO] perfil não é filho direto de C:\Users' }
    return @($m | Select-Object -Unique)
}

function Get-MotivosProtecaoContaSemPerfil {
    <# 7.5 — proteções NÃO temporais de uma conta local COMUM sem perfil (mesmas fontes de sessão, dependência e privilégio dos perfis). #>
    param([string]$Sid, $Conta, $Admins, $Dependencias)
    $m = @()
    if (-not $Admins.Confiavel -or -not $Admins.AninhadosCompletos) { $m += '[ADMIN_INDET] associação administrativa indeterminada' }
    if ($Admins.Sids -contains $Sid) { $m += '[ADMIN] membro do grupo Administradores ou de outro grupo privilegiado' }
    if (@($Script:Config.SidsProtegidosAdicionais) -contains "$Sid".ToUpperInvariant()) { $m += '[PROTEGIDO_CONFIG] SID listado em SidsProtegidosAdicionais' }
    if ($Sid -match '-(500|501|502|503|504)$') { $m += '[RID] RID reservado do Windows' }
    if ($Sid -eq $Script:Ambiente.UsuarioSID) { $m += '[ATUAL] contexto de execução atual' }
    if ($Script:ContasProtegidasNome -icontains $Conta.Nome) { $m += '[NOME] nome de conta protegida' }
    if ($Script:ContasLocaisCompleto -ne $true) { $m += '[CONTAS_INDET] inventário de contas locais incompleto' }
    if ($Script:Ambiente.SessoesCompleto -ne $true) { $m += '[SESSAO_INDET] inventário de sessões incompleto' }
    if (@($Script:Ambiente.Sessoes | Where-Object { Test-SessaoCorresponde -Sessao $_ -Sid $Sid -Nome $Conta.Nome }).Count -gt 0) { $m += '[SESSAO] conta com sessão' }
    $m += @(Get-BloqueioDependencia -Dependencias $Dependencias -Sid $Sid -Tipo 'Local')
    return @($m | Select-Object -Unique)
}

function Get-EvidenciaPerfil {
    <#
      7.5 — EFEITO (leitura): evidências de UM perfil para a decisão única.
        1. identidade, uso local e proteções locais (sem rede);
        2. conta de DOMÍNIO que nada mais bloqueia, com -ConsultarAD:
           privilégio no AD (tokenGroups + grupo primário; adminCount = veto) e,
           se não for privilegiada e a Local365 não estiver comprovada (ela
           precede), a atividade no AD em TODOS os DCs do domínio do SID;
        3. sem -ConsultarAD: AD "não consultado" (nunca "inativo") e privilégio
           de domínio indeterminado.
      -CacheAD reaproveita só a TOPOLOGIA dentro de uma rodada de avaliação; a
      revalidação antes de cada mutação chama SEM cache.
    #>
    param($Perfil, $Admins, $ContasLocais, [string]$MachineSid, $Dependencias, $Referencia, [switch]$ConsultarAD, [hashtable]$CacheAD = $null, [string]$Rotulo = '')
    $tipo = Get-TipoIdentidade -Sid $Perfil.SID -ContasLocais $ContasLocais -MachineSid $MachineSid
    $uso = Get-UltimoUsoPerfil -Perfil $Perfil -ContasLocais $ContasLocais
    $loc = Get-AvaliacaoUsoLocal -Uso $uso -AgoraUtc $Referencia.AgoraUtc
    $prot = @(Get-MotivosProtecaoPerfil -Perfil $Perfil -Admins $Admins -ContasLocais $ContasLocais -MachineSid $MachineSid -Dependencias $Dependencias -Tipo $tipo)
    $evAD = $null; $priv = $null; $consultou = $false
    if ($tipo -eq 'Domínio' -and $ConsultarAD -and $Referencia.Vigente -and (Test-PrecisaPrivilegioAD -Tipo $tipo -Motivos $prot)) {
        $consultou = $true
        $priv = Get-PrivilegioContaAD -Sid $Perfil.SID -CacheTopologia $CacheAD
        $prot = @(Get-MotivosProtecaoPerfil -Perfil $Perfil -Admins $Admins -ContasLocais $ContasLocais -MachineSid $MachineSid -Dependencias $Dependencias -Tipo $tipo -PrivilegioAD $priv)
        $l365 = ($loc.Estado -eq 'Valido') -and (([datetime]$loc.UltimoUsoUtc) -lt ([datetime]$Referencia.AgoraUtc).AddDays(-365))
        if ($prot.Count -eq 0 -and -not $l365) {
            $lim9 = Get-LimiteInatividadeMesesUtc -AgoraUtc ([datetime]$Referencia.AgoraUtc)
            $evAD = Get-EvidenciaAtividadeAD -Sid $Perfil.SID -LimiteUtc $lim9 -AgoraUtc ([datetime]$Referencia.AgoraUtc) -CacheTopologia $CacheAD -Rotulo $Rotulo
        }
    }
    return [pscustomobject]@{
        Sid = "$($Perfil.SID)"; Nome = (Split-Path $Perfil.LocalPath -Leaf); Caminho = $Perfil.LocalPath; Tipo = $tipo; SemPerfil = $false
        Uso = $uso; Local = $loc; AD = $(if ($evAD) { $evAD.Avaliacao } else { $null }); EvidenciaAD = $evAD; ADConsultado = $consultou
        PrivilegioAD = $priv; Protecoes = $prot
    }
}

function Get-EvidenciaContaSemPerfil {
    <# 7.5 — EFEITO leve: evidências de uma conta local COMUM sem perfil. Único dado de idade aceito: LastLogon do SAM (sem ele, nada é provado). #>
    param([string]$Sid, $Conta, $Admins, $Dependencias, $Referencia)
    $uso = [pscustomobject]@{ TemFonteConfiavel = [bool]$Conta.LastLogon; DataConservadora = $Conta.LastLogon; FonteConfiavel = 'Conta local (LastLogon do SAM)'
                              UltimoUsoConfiavel = $Conta.LastLogon; UltimoUsoAuxiliar = $null; FonteAuxiliar = 'nenhuma' }
    return [pscustomobject]@{
        Sid = $Sid; Nome = "$($Conta.Nome)"; Caminho = $null; Tipo = 'Local'; SemPerfil = $true; Uso = $uso
        Local = (Get-AvaliacaoUsoLocal -Uso $uso -AgoraUtc $Referencia.AgoraUtc); AD = $null; EvidenciaAD = $null; ADConsultado = $false; PrivilegioAD = $null
        Protecoes = @(Get-MotivosProtecaoContaSemPerfil -Sid $Sid -Conta $Conta -Admins $Admins -Dependencias $Dependencias)
    }
}

function ConvertTo-ItemPlano {
    <# PURA (7.5): evidência + decisão -> linha do plano/relatório (sem objetos .NET/CIM). #>
    param($Evidencia, $Decisao, [double]$AgoraSeg = 0)
    $iso = { param($d) if ($d) { ([datetime]$d).ToString('o') } else { $null } }
    return [pscustomobject]@{
        Nome = $Evidencia.Nome; SID = $Evidencia.Sid; Caminho = $Evidencia.Caminho; Tipo = $Evidencia.Tipo; SemPerfil = [bool]$Evidencia.SemPerfil
        Regra = $Decisao.Regra; RegraRotulo = $Decisao.Rotulo; Estado = $Decisao.Estado; Backup = $Decisao.Backup; Acoes = @($Decisao.Acoes)
        Motivos = @($Decisao.Motivos); Explicacao = $Decisao.Explicacao; Origem = $Decisao.Origem
        LimiteUtc = (& $iso $Decisao.Datas.Limite9MesesUtc); UltimoUsoLocalUtc = (& $iso $Decisao.Datas.LocalUtc); FonteLocal = $Decisao.Datas.LocalFonte
        UltimoLogonADUtc = (& $iso $Decisao.Datas.ADUtc); EstadoAD = $Decisao.Datas.ADEstado; ADConsultado = [bool]$Evidencia.ADConsultado
        AD = $(if ($Evidencia.EvidenciaAD) { ConvertTo-ResumoEvidenciaAD -Evidencia $Evidencia.EvidenciaAD -AgoraSeg $AgoraSeg } else { $null })
        Privilegio = $(if ($Evidencia.PrivilegioAD) { [pscustomobject]@{ Privilegiada = $Evidencia.PrivilegioAD.Privilegiada; Codigo = $Evidencia.PrivilegioAD.Codigo; Motivo = $Evidencia.PrivilegioAD.Motivo } } else { $null })
        Decisao = $Decisao; Acao = 'nenhuma'; BackupResultado = $null; PosCondicao = $null; Selecionado = $false
    }
}

function Get-ContadoresPlano {
    <# PURA (7.5): contadores do plano por estado, regra, backup e ação. "Candidatos" = regra satisfeita sem proteção (autorizados + não autorizados). #>
    param([object[]]$Itens = @())
    $it = @(@($Itens) | Where-Object { $_ })
    $n = { param($f) @($it | Where-Object $f).Count }
    return [pscustomobject][ordered]@{
        Perfis = (& $n { -not $_.SemPerfil }); ContasSemPerfil = (& $n { $_.SemPerfil })
        Autorizados = (& $n { $_.Estado -eq 'Autorizado' }); NaoAutorizados = (& $n { $_.Estado -eq 'NaoAutorizado' })
        Candidatos = (& $n { $_.Estado -in @('Autorizado', 'NaoAutorizado') })
        Bloqueados = (& $n { $_.Estado -eq 'Bloqueado' }); Indeterminados = (& $n { $_.Estado -eq 'Indeterminado' }); Desconhecidos = (& $n { $_.Estado -eq 'Indeterminado' })
        Preservados = (& $n { $_.Estado -eq 'Preservado' }); ForaDoEscopo = (& $n { $_.Estado -eq 'ForaDoEscopo' })
        Local180 = (& $n { $_.Regra -eq 'Local180' }); AD9Meses = (& $n { $_.Regra -eq 'AD9Meses' }); Local365 = (& $n { $_.Regra -eq 'Local365' })
        ConsultadosAD = (& $n { $_.ADConsultado }); AtivosAD = (& $n { $_.EstadoAD -eq 'AtivoRecente' }); FalhasAD = (& $n { $_.EstadoAD -eq 'Falha' })
        Simulados = (& $n { $_.Acao -eq 'Simulado' }); Removidos = (& $n { $_.Acao -eq 'Removido' })
        Abortados = (& $n { "$($_.Acao)" -like 'Abortado*' }); Falhas = (& $n { "$($_.Acao)" -like 'Falha*' })
    }
}

function Get-TextoTotaisSelecao {
    <# PURA (7.5): totais de uma seleção mista — com e sem backup, por regra (a política SEM BACKUP nunca some do texto). #>
    param([object[]]$Itens = @())
    $it = @(@($Itens) | Where-Object { $_ })
    $c = @{}; foreach ($k in 'Local180', 'AD9Meses', 'Local365') { $c[$k] = @($it | Where-Object { $_.Regra -eq $k }).Count }
    $com = $c.Local180; $sem = $c.AD9Meses + $c.Local365
    $partesSem = @(); if ($c.AD9Meses) { $partesSem += ('AD >9 meses: {0}' -f $c.AD9Meses) }; if ($c.Local365) { $partesSem += ('Local >365 dias: {0}' -f $c.Local365) }
    return ('{0} alvo(s) — {1} com backup verificado (Local >180 dias) · {2} SEM BACKUP{3}' -f $it.Count, $com, $sem, $(if ($partesSem.Count) { ' ({0})' -f ($partesSem -join ' · ') } else { '' }))
}

$Script:NomesModuloRegra = @{ Todas = 'Perfis inativos (políticas)'; Local180 = 'Perfis inativos 180 dias (local)'; AD9Meses = 'Perfis AD inativos 9 meses'; Local365 = 'Perfis inativos 365' }

function Get-AvaliacaoPerfis {
    <#
      7.5 — AVALIAÇÃO (somente leitura) de TODOS os perfis e das contas locais
      comuns sem perfil, pela decisão única. Devolve e publica o PLANO
      ($Script:Estado.PoliticasPerfis; com consulta AD também em
      $Script:Estado.PoliticaInativosAD para o cabeçalho). Nada é removido,
      copiado ou gravado no AD aqui.
    #>
    param([ValidateSet('Todas', 'Local180', 'AD9Meses', 'Local365')][string]$Escopo = 'Todas', [switch]$ConsultarAD, [string]$Origem = 'Menu', [string]$Modo = 'Avaliacao',
          # remoção/simulação: o AD só é consultado para identidades que ALGUMA regra do escopo pode autorizar
          [switch]$SoAutorizaveis)
    $plano = [ordered]@{
        Versao = $Script:Versao; Politica = $(if ($Escopo -eq 'AD9Meses') { 'Inativos9MesesAD' } else { $Escopo }); Escopo = $Escopo; Origem = $Origem; Modo = $Modo
        RunId = $Script:Estado.RunId; InicioParedeUtc = (Get-RelogioParedeUtc).ToString('o'); ColetadaEmSeg = (Get-SegundosMonotonicos)
        Meses = $Script:MesesPoliticaInativosAD; LimiteUtc = $null; Limites = $null; ReferenciaTemporal = $null; ReferenciaVigente = $false
        ADConsultado = [bool]$ConsultarAD; StatusConsultaAD = 'NaoConsultada'
        Autorizada = $false; MotivosAutorizacao = @(); Permissoes = $null
        Backup = $(switch ($Escopo) { 'Local180' { 'obrigatório (backup verificado)' } 'Todas' { 'pela regra: Local >180 dias com backup; AD >9 meses e Local >365 dias SEM BACKUP' } default { 'SEM BACKUP (regra {0})' -f $Script:RotulosRegra[$Escopo] } })
        Janela = $Script:JanelaResidualAD; Falha = $null
        Itens = New-Object System.Collections.ArrayList; Contadores = $null
    }
    $plano.Alvos = $plano.Itens   # compatibilidade (rc6): mesma lista
    $perm0 = [ordered]@{}; foreach ($k in $Script:RegrasPerfil) { $perm0[$k] = Get-DecisaoAutorizacaoExclusao -Politica $k }
    $plano.Permissoes = [pscustomobject]$perm0
    if ($Escopo -eq 'Todas') { $plano.Autorizada = (@($Script:RegrasPerfil | Where-Object { $perm0[$_].Autorizado }).Count -gt 0); $plano.MotivosAutorizacao = @($Script:RegrasPerfil | ForEach-Object { $perm0[$_].Motivos } | Select-Object -Unique) }
    else { $plano.Autorizada = [bool]$perm0[$Escopo].Autorizado; $plano.MotivosAutorizacao = @($perm0[$Escopo].Motivos) }

    $perfis = @()
    try { $perfis = @(Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop) }
    catch {
        $plano.Falha = ('Win32_UserProfile falhou: {0}' -f (Get-ErroDescricao $_))
        Write-Log ('{0}. Nenhuma avaliação.' -f $plano.Falha) 'ERRO'
        $plano.Contadores = Get-ContadoresPlano @()
        $Script:Estado.PoliticasPerfis = [pscustomobject]$plano
        return $Script:Estado.PoliticasPerfis
    }
    $admins = Get-SidsAdministradores
    $contas = Get-ContasLocaisMap
    $machineSid = Get-MachineSid
    $deps = Get-DependenciasDeContas
    $null = Test-ReferenciaTemporal -Perfis $perfis
    $null = Update-SessoesAmbiente
    $ref = Get-ReferenciaTemporalDecisao
    $plano.ReferenciaVigente = [bool]$ref.Vigente; $plano.ReferenciaTemporal = $Script:Estado.MotivoReferenciaTemporal
    if ($ref.Vigente) {
        $ag = [datetime]$ref.AgoraUtc
        $l9 = Get-LimiteInatividadeMesesUtc -AgoraUtc $ag
        $plano.LimiteUtc = $l9.ToString('o')
        $plano.Limites = [pscustomobject]@{ AgoraUtc = $ag.ToString('o'); Local180Utc = $ag.AddDays(-180).ToString('o'); Local365Utc = $ag.AddDays(-365).ToString('o'); AD9MesesUtc = $l9.ToString('o') }
    }
    Write-Log ('Políticas de perfis — escopo {0}; referência {1}; limites: Local >180 dias {2} | AD >9 meses {3} | Local >365 dias {4} (comparação estrita, UTC); consulta AD: {5}.' -f `
        $Escopo, $(if ($ref.Vigente) { 'validada' } else { 'NÃO vigente — nenhuma idade é comprovada' }),
        $(if ($plano.Limites) { $plano.Limites.Local180Utc } else { 'n/d' }), $(if ($plano.Limites) { $plano.Limites.AD9MesesUtc } else { 'n/d' }), $(if ($plano.Limites) { $plano.Limites.Local365Utc } else { 'n/d' }),
        $(if ($ConsultarAD) { 'sim (somente leitura)' } else { 'NÃO — perfis de domínio ficam indeterminados' })) 'INFO'
    $cache = @{}
    if ($ConsultarAD) { $Script:PrazoAvaliacaoADSeg = (Get-SegundosMonotonicos) + 60 * [Math]::Max(1, [int]$Script:Config.TempoMaximoAvaliacaoADMinutos) }
    $permTipo = @{}
    $avaliacoesAD = @()
    try {
        foreach ($p in $perfis) {
            if (-not $p.LocalPath) { continue }
            $tipoP = Get-TipoIdentidade -Sid $p.SID -ContasLocais $contas -MachineSid $machineSid
            if (-not $permTipo.ContainsKey($tipoP)) { $permTipo[$tipoP] = Get-PermissoesPoliticas -Tipo $tipoP }
            $consulta = [bool]$ConsultarAD
            if ($consulta -and $SoAutorizaveis) {
                $regrasEsc = if ($Escopo -eq 'Todas') { $Script:RegrasPerfil } else { @($Escopo) }
                $consulta = (@($regrasEsc | Where-Object { $permTipo[$tipoP].$_.Autorizado }).Count -gt 0)
            }
            $ev = Get-EvidenciaPerfil -Perfil $p -Admins $admins -ContasLocais $contas -MachineSid $machineSid -Dependencias $deps -Referencia $ref -ConsultarAD:$consulta -CacheAD $cache -Rotulo (Split-Path $p.LocalPath -Leaf)
            $d = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes $permTipo[$ev.Tipo] -Escopo $Escopo
            if ($ev.EvidenciaAD) { $avaliacoesAD += $ev.EvidenciaAD.Avaliacao }
            [void]$plano.Itens.Add((ConvertTo-ItemPlano -Evidencia $ev -Decisao $d -AgoraSeg (Get-SegundosMonotonicos)))
        }
        # contas locais COMUNS sem perfil: só a Local365 (LastLogon confiável), nunca backup fictício
        $sidsComPerfil = @($perfis | ForEach-Object { "$($_.SID)" })
        $permSem = Get-PermissoesPoliticas -Tipo 'Local' -SemPerfil $true
        foreach ($sid in @($contas.Keys)) {
            if ($sidsComPerfil -contains $sid) { continue }
            $ev = Get-EvidenciaContaSemPerfil -Sid $sid -Conta $contas[$sid] -Admins $admins -Dependencias $deps -Referencia $ref
            $d = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes $permSem -Escopo $Escopo
            [void]$plano.Itens.Add((ConvertTo-ItemPlano -Evidencia $ev -Decisao $d))
        }
    } finally { $Script:PrazoAvaliacaoADSeg = $null }
    if ($ConsultarAD) { $plano.StatusConsultaAD = Get-StatusConsultaAD -Avaliacoes $avaliacoesAD }
    $plano.Contadores = Get-ContadoresPlano @($plano.Itens)
    foreach ($i in $plano.Itens) {
        Write-Log ('PLANO | {0} | {1} | {2} | {3} | regra {4} | backup {5} | local {6} | AD {7} {8} | {9}' -f $i.Estado, $i.Nome, $i.SID, $i.Tipo, $i.Regra, $i.Backup,
            $(if ($i.UltimoUsoLocalUtc) { $i.UltimoUsoLocalUtc } else { 'sem prova' }), $i.EstadoAD, $(if ($i.UltimoLogonADUtc) { $i.UltimoLogonADUtc } else { '' }),
            $(if ($i.Estado -eq 'Autorizado') { $i.Explicacao } else { @($i.Motivos) -join ' / ' })) $(if ($i.Estado -in @('Autorizado', 'NaoAutorizado')) { 'INFO' } else { 'DETAL' }) -SemConsole:($i.Estado -notin @('Autorizado', 'NaoAutorizado'))
    }
    $c = $plano.Contadores
    Write-Log ('Avaliação: {0} perfil(is) + {1} conta(s) sem perfil | autorizados {2} | não autorizados {3} | bloqueados {4} | indeterminados {5} | preservados {6} | fora do escopo {7} | por regra: Local >180 dias {8}, AD >9 meses {9}, Local >365 dias {10} | consulta AD: {11}' -f `
        $c.Perfis, $c.ContasSemPerfil, $c.Autorizados, $c.NaoAutorizados, $c.Bloqueados, $c.Indeterminados, $c.Preservados, $c.ForaDoEscopo, $c.Local180, $c.AD9Meses, $c.Local365, $plano.StatusConsultaAD) 'INFO'
    $obj = [pscustomobject]$plano
    $Script:Estado.PoliticasPerfis = $obj
    if ($ConsultarAD) { $Script:Estado.PoliticaInativosAD = $obj }
    $Script:Stats.UsuariosAnalisados = $c.Perfis + $c.ContasSemPerfil
    $Script:Stats.UsuariosElegiveis = $c.Autorizados
    return $obj
}

# ---- 7.5: tabela de candidatos e plano (renderização PURA) ------------------

$Script:OrdemEstadosPlano = @('Autorizado', 'NaoAutorizado', 'Bloqueado', 'Indeterminado', 'ForaDoEscopo', 'Preservado')

function Get-ItensOrdenadosPlano {
    <# PURA (7.5): itens na ORDEM da tabela (grupo de estado, depois nome) — a numeração da seleção é esta. #>
    param([object[]]$Itens = @())
    $pos = @{ Autorizado = 0; NaoAutorizado = 1; Bloqueado = 2; Indeterminado = 3; ForaDoEscopo = 4; Preservado = 5 }
    return @(@($Itens) | Where-Object { $_ } | Sort-Object -Property @{ Expression = { $k = $pos["$($_.Estado)"]; if ($null -eq $k) { 99 } else { $k } } }, @{ Expression = { "$($_.Nome)" } })
}

function ConvertTo-TextoDataTabela {
    <# PURA (7.5): data ISO/UTC -> "dd/MM/yyyy" local; ausente -> texto informado. #>
    param($Valor, [string]$Ausente = '—')
    if (-not $Valor) { return $Ausente }
    try { return ([datetime]::Parse("$Valor", [Globalization.CultureInfo]::InvariantCulture)).ToLocalTime().ToString('dd/MM/yyyy') } catch { return "$Valor" }
}

function Get-TextoEstadoItem {
    <# PURA (7.5): estado (ou ação executada) -> rótulo e nível de cor. O texto carrega o estado; a cor só reforça. #>
    param($Item)
    $acao = "$($Item.Acao)"
    if ($acao -eq 'Removido') { return [pscustomobject]@{ Texto = 'REMOVIDO'; Nivel = 'Conforme' } }
    if ($acao -eq 'Simulado') { return [pscustomobject]@{ Texto = 'SIMULADO'; Nivel = 'Info' } }
    if ($acao -like 'Abortado*') { return [pscustomobject]@{ Texto = 'ABORTADO'; Nivel = 'Atencao' } }
    if ($acao -like 'Falha*') { return [pscustomobject]@{ Texto = 'FALHA'; Nivel = 'Falha' } }
    switch ("$($Item.Estado)") {
        'Autorizado'    { return [pscustomobject]@{ Texto = 'AUTORIZADO'; Nivel = 'Atencao' } }
        'NaoAutorizado' { return [pscustomobject]@{ Texto = 'NÃO AUTORIZADO'; Nivel = 'Info' } }
        'Bloqueado'     { return [pscustomobject]@{ Texto = 'BLOQUEADO'; Nivel = 'Info' } }
        'Indeterminado' { return [pscustomobject]@{ Texto = 'INDETERMINADO'; Nivel = 'SemDado' } }
        'ForaDoEscopo'  { return [pscustomobject]@{ Texto = 'FORA DO ESCOPO'; Nivel = 'Info' } }
        default         { return [pscustomobject]@{ Texto = 'PRESERVADO'; Nivel = 'Info' } }
    }
}

function Add-LinhasTabelaPerfis {
    <#
      PURA (7.5): tabela da avaliação, agrupada por estado (autorizados, não
      autorizados, bloqueados, indeterminados, fora do escopo, preservados),
      UMA entrada por SID, motivo COMPLETO (quebrado, nunca "(+N)").
        >= 100 colunas: #, Conta, Último local, Último AD, Política, Backup, Estado
                        e uma linha "SID · motivo";
        <  100 colunas: #, Conta, Política, Backup, Estado e as linhas
                        "local · AD · SID" e "motivo".
      -ComSelecao mostra [X]/[ ]/[-]. "AD não consultado" nunca vira "0 inativos".
    #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Itens = @(), [int]$Largura = 80, [switch]$ComSelecao, $Resumo = $null)
    $larga = ($Largura -ge 100)
    $titulos = @{ Autorizado = 'Autorizados — a opção escolhida pode removê-los'; NaoAutorizado = 'Não autorizados — regra satisfeita, permissão ausente (bloqueio explícito)'
                  Bloqueado = 'Bloqueados — proteção ativa'; Indeterminado = 'Indeterminados — prova ausente, ilegível ou incompleta (preservados)'
                  ForaDoEscopo = 'Fora do escopo desta opção — a regra efetiva é outra'; Preservado = 'Preservados — atividade recente' }
    $rotBackup = @{ Obrigatorio = 'Obrigatório'; Nenhum = 'SEM BACKUP'; NaoSeAplica = '—' }
    $rotRegra = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias'; Nenhuma = '—' }
    $sp = New-SegmentoTela ' ' 'Padrao'
    if ($Resumo) { foreach ($t in @($Resumo)) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto "$t" -Cor 'Padrao' -Largura $Largura -Recuo 3 } }
    $lista = @(Get-ItensOrdenadosPlano -Itens $Itens)
    if ($lista.Count -eq 0) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Nenhum perfil ou conta avaliado.' -Cor 'Padrao' -Largura $Largura -Recuo 3; return }
    $sel = if ($ComSelecao) { 4 } else { 0 }
    $cab = if ($larga) { '{0}{1,3} {2,-20} {3,-12} {4,-12} {5,-16} {6,-12} {7}' -f $(if ($ComSelecao) { 'SEL ' } else { '' }), '#', 'Conta', 'Último local', 'Último AD', 'Política', 'Backup', 'Estado' }
           else { '{0}{1,3} {2,-20} {3,-16} {4,-12} {5}' -f $(if ($ComSelecao) { 'SEL ' } else { '' }), '#', 'Conta', 'Política', 'Backup', 'Estado' }
    $grupo = $null; $n = 0
    foreach ($i in $lista) {
        $n++
        if ("$($i.Estado)" -ne $grupo) {
            $grupo = "$($i.Estado)"
            $qtd = @($lista | Where-Object { "$($_.Estado)" -eq $grupo }).Count
            Add-LinhaTela -Destino $Destino -Segmentos @()
            Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('{0} ({1})' -f $titulos[$grupo], $qtd) -Cor 'Cyan' -Largura $Largura -Recuo 3
            Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $cab 'Padrao'))
        }
        $nome = "$($i.Nome)"; $cortado = ($nome.Length -gt 20)
        $nomeCel = if ($cortado) { $nome.Substring(0, 19) + '…' } else { $nome }
        $st = Get-TextoEstadoItem -Item $i
        $mark = if (-not $ComSelecao) { '' } elseif ($i.Estado -ne 'Autorizado') { '[-] ' } elseif ($i.Selecionado) { '[X] ' } else { '[ ] ' }
        $bk = $rotBackup["$($i.Backup)"]; if (-not $bk) { $bk = '—' }
        $pol = $rotRegra["$($i.Regra)"]; if (-not $pol) { $pol = '—' }
        $adTxt = switch ("$($i.EstadoAD)") { 'NaoAplicavel' { 'n/a' } 'NaoConsultado' { 'não consult.' } default { ConvertTo-TextoDataTabela $i.UltimoLogonADUtc 'sem prova' } }
        $locTxt = ConvertTo-TextoDataTabela $i.UltimoUsoLocalUtc 'sem prova'
        $esq = if ($larga) { '{0}{1,3} {2,-20} {3,-12} {4,-12} {5,-16} ' -f $mark, $n, $nomeCel, $locTxt, $adTxt, $pol } else { '{0}{1,3} {2,-20} {3,-16} ' -f $mark, $n, $nomeCel, $pol }
        Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $esq 'Padrao'), (New-SegmentoTela ('{0,-12} ' -f $bk) $(if ($bk -eq 'SEM BACKUP') { 'Yellow' } else { 'Padrao' })), (New-SegmentoTela $st.Texto (Get-CorNivel $st.Nivel)))
        $recuo = 5 + $sel
        $pref = @(New-SegmentoTela (' ' * $recuo) 'Padrao')
        $ident = '{0}{1}' -f $(if ($cortado) { $nome + ' · ' } else { '' }), $(if ($i.SID) { "SID $($i.SID)" } else { 'SID ?' })
        if (-not $larga) {
            $adLinha = switch ("$($i.EstadoAD)") { 'NaoAplicavel' { 'AD n/a' } 'NaoConsultado' { 'AD não consultado' } default { 'AD {0} ({1})' -f (ConvertTo-TextoDataTabela $i.UltimoLogonADUtc 'sem prova'), $i.EstadoAD } }
            $ident = 'Local {0} · {1} · {2}' -f $locTxt, $adLinha, $ident
        }
        Add-LinhasQuebradas -Destino $Destino -Prefixo $pref -Texto $ident -Cor 'Padrao' -Largura $Largura -Recuo $recuo
        $mot = if ($i.Estado -eq 'Autorizado') { "$($i.Explicacao)" } else { (@($i.Motivos) -join ' · ') }
        if ($i.Acao -and "$($i.Acao)" -ne 'nenhuma') { $mot = 'Ação: {0}{1} · {2}' -f $i.Acao, $(if ($i.BackupResultado) { " (backup: $($i.BackupResultado))" } else { '' }), $mot }
        if ($mot) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(@($pref) + @(New-SegmentoTela 'Motivo: ' 'Padrao')) -Texto $mot -Cor 'Padrao' -Largura $Largura -Recuo ($recuo + 8) }
    }
}

function Add-LinhasPlanoExclusao {
    <#
      PURA (7.5): o PLANO concreto antes da confirmação — um bloco por SID com a
      regra efetiva e sua explicação (inclusive quando veio do AD), as AÇÕES
      (conta local + perfil aparecem as duas), o backup da regra e os totais
      com/sem backup. Nada é omitido por falta de espaço: o texto quebra.
    #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Itens = @(), [int]$Largura = 80, [string]$DestinoBackup = '', [bool]$Simulacao = $false)
    $sp = New-SegmentoTela ' ' 'Padrao'
    $rotRegra = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias' }
    $k = 0
    foreach ($i in @($Itens)) {
        $k++
        Add-LinhaTela -Destino $Destino -Segmentos @()
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ('{0,2}. ' -f $k) 'Padrao')) -Texto ('{0} ({1}) — SID {2}' -f $i.Nome, $i.Tipo, $i.SID) -Cor 'Yellow' -Largura $Largura -Recuo 5
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     Regra: ' 'Padrao') -Texto ('{0} — {1}' -f $rotRegra["$($i.Regra)"], $i.Explicacao) -Cor 'Padrao' -Largura $Largura -Recuo 12
        $acoes = @()
        if (@($i.Acoes) -contains 'RemoverContaLocal') { $acoes += '[X] CONTA LOCAL do Windows (removida primeiro; confirmada ausente antes de tocar no perfil)' }
        elseif ("$($i.Tipo)" -eq 'Domínio') { $acoes += '[ ] conta no Active Directory — PRESERVADA (nada é gravado no AD)' }
        if (@($i.Acoes) -contains 'RemoverPerfil') { $acoes += ('[X] perfil local: pasta {0} e associação ProfileList' -f $i.Caminho) }
        foreach ($a in $acoes) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     ' 'Padrao') -Texto $a -Cor $(if ($a.StartsWith('[X]')) { 'Red' } else { 'Padrao' }) -Largura $Largura -Recuo 9 }
        $bk = if ("$($i.Backup)" -eq 'Obrigatorio') { 'Backup VERIFICADO antes de remover, em {0} (falha no backup = nenhuma remoção)' -f $(if ($DestinoBackup) { $DestinoBackup } else { '(destino não configurado)' }) } else { 'SEM BACKUP (regra {0})' -f $rotRegra["$($i.Regra)"] }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     Backup: ' 'Padrao') -Texto $bk -Cor $(if ("$($i.Backup)" -eq 'Obrigatorio') { 'Padrao' } else { 'Yellow' }) -Largura $Largura -Recuo 13
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('Total: {0}' -f (Get-TextoTotaisSelecao -Itens $Itens)) -Cor 'Yellow' -Largura $Largura -Recuo 3
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Cada alvo é revalidado (sessão, processos, privilégios, idade local e AD) antes da primeira alteração e depois do backup; se a regra efetiva mudar, o alvo é CANCELADO para nova avaliação.' -Cor 'Padrao' -Largura $Largura -Recuo 3
    if ($Simulacao) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto '[SIMULAÇÃO] Nada será copiado, removido ou alterado (WhatIf).' -Cor 'Cyan' -Largura $Largura -Recuo 3 }
}

function Split-LinhasEmPaginas {
    <#
      PURA (7.5): divide linhas em PÁGINAS de até Altura-1 linhas (a última é do
      prompt), com título fixo e rodapé "[Página x/y]" que diz como navegar e
      como SAIR. Nada é omitido: as páginas somam todas as linhas.
    #>
    param([object[]]$Linhas = @(), [int]$Altura = 25, [int]$Largura = 80, [string]$Titulo = '', [string]$Navegacao = 'P próxima · A anterior · ENTER continua · 0 sai')
    $todas = @($Linhas)
    $fix = New-Object System.Collections.ArrayList
    if ($Titulo) { Add-LinhasQuebradas -Destino $fix -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Titulo -Cor 'Cyan' -Largura $Largura -Recuo 1 }
    $rod = New-Object System.Collections.ArrayList
    Add-LinhasQuebradas -Destino $rod -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página 9/9] {0}' -f $Navegacao) -Cor 'Yellow' -Largura $Largura -Recuo 3
    $porPag = [Math]::Max(1, ($Altura - 1) - $fix.Count - $rod.Count)
    $n = [int][Math]::Max(1, [Math]::Ceiling($todas.Count / [double]$porPag))
    $paginas = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $n; $i++) {
        $p = New-Object System.Collections.ArrayList
        foreach ($x in $fix) { [void]$p.Add($x) }
        foreach ($x in @($todas | Select-Object -Skip ($i * $porPag) -First $porPag)) { [void]$p.Add($x) }
        if ($n -gt 1) { Add-LinhasQuebradas -Destino $p -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página {0}/{1}] {2}' -f ($i + 1), $n, $Navegacao) -Cor 'Yellow' -Largura $Largura -Recuo 3 }
        [void]$paginas.Add($p)
    }
    return ,$paginas
}

function Get-ResumoPlanoTexto {
    <# PURA (7.5): linhas de resumo da avaliação (contadores, consulta AD, referência). "Não consultado" nunca é "nenhum inativo". #>
    param($Plano)
    if (-not $Plano) { return @('Nenhuma avaliação de perfis nesta execução.') }
    $c = $Plano.Contadores
    $l = @()
    $l += ('Avaliação ({0}): {1} perfil(is) + {2} conta(s) sem perfil · autorizados {3} · não autorizados {4} · bloqueados {5} · indeterminados {6} · preservados {7}{8}' -f `
        $(switch ("$($Plano.Escopo)") { 'Local180' { 'Local >180 dias' } 'AD9Meses' { 'AD >9 meses' } 'Local365' { 'Local >365 dias' } default { 'todas as regras' } }),
        $c.Perfis, $c.ContasSemPerfil, $c.Autorizados, $c.NaoAutorizados, $c.Bloqueados, $c.Indeterminados, $c.Preservados, $(if ($c.ForaDoEscopo) { ' · fora do escopo {0}' -f $c.ForaDoEscopo } else { '' }))
    $l += $(if (-not $Plano.ADConsultado) { 'AD: NÃO consultado nesta avaliação — perfis de domínio ficam indeterminados ("não consultado" não é "nenhum inativo").' }
            else { 'AD: consulta {0} (somente leitura; {1} conta(s) consultada(s)).' -f $(switch ("$($Plano.StatusConsultaAD)") { 'Completa' { 'completa' } 'Parcial' { 'PARCIAL' } 'Indisponivel' { 'INDISPONÍVEL' } 'Falha' { 'com FALHA' } default { 'não realizada' } }), $c.ConsultadosAD })
    if (-not $Plano.ReferenciaVigente) { $l += ('[AVISO] Referência temporal não vigente: nenhuma idade foi comprovada ({0}).' -f $Plano.ReferenciaTemporal) }
    return @($l)
}

# ---- 7.5: interação (efeito: console) ---------------------------------------

function Show-LinhasPaginadas {
    <# 7.5 — mostra linhas renderizadas com paginação "[Página x/y]" (P próxima, A anterior, ENTER continua, 0 sai). Sem operador: tudo de uma vez. #>
    param([object[]]$Linhas = @(), [string]$Titulo = '')
    if ($Silencioso) { return }
    $dim = Get-DimensoesConsole
    # a função devolve a lista com ",": atribuir e SÓ ENTÃO enumerar (senão vira uma página só)
    $lista = Split-LinhasEmPaginas -Linhas $Linhas -Altura $dim.Altura -Largura $dim.Largura -Titulo $Titulo
    $pags = @($lista)
    if ($pags.Count -le 1 -or $NaoPausar) {
        # título INTEIRO (quebrado como no cabeçalho das páginas), não só a 1ª linha dele
        if ($Titulo) { $tit = New-Object System.Collections.ArrayList; Add-LinhasQuebradas -Destino $tit -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Titulo -Cor 'Cyan' -Largura $dim.Largura -Recuo 1; Write-LinhasTela -Linhas $tit }
        Write-LinhasTela -Linhas $Linhas; return
    }
    $i = 0
    while ($true) {
        try { Clear-Host } catch { }
        Write-LinhasTela -Linhas $pags[$i]
        $r = "$(Read-Host ' Página')".Trim()
        if ($r -match '^[Aa]$') { if ($i -gt 0) { $i-- }; continue }
        if ($r -match '^[Pp]$') { if ($i -lt $pags.Count - 1) { $i++ }; continue }
        if ($r -eq '0' -or $r -match '^[Xx]$') { return }
        if ($r -eq '') { if ($i -lt $pags.Count - 1) { $i++; continue }; return }
    }
}

function Invoke-PoliticasPerfis {
    <#
      7.5 — FLUXO ÚNICO das políticas de perfis: menu (5 e o atalho legado 13),
      tarefas (CLI/Corporativo), auditoria, simulação e manutenção completa.
      AVALIAR e EXCLUIR são ações distintas:
        -Acao Avaliar : só lê; nunca remove, nunca copia;
        -Acao Remover : avaliação -> tabela -> seleção -> PLANO concreto ->
                        "EXCLUIR <n>" (Interativo) ou tarefa + permissões
                        (Corporativo) -> execução por alvo com revalidação.
      Simulação (WhatIf): o mesmo fluxo, sem cópia, remoção, AD ou Registro.
      -Escopo só FILTRA o que a opção executa: regra e backup de cada alvo vêm
      da decisão única. Regra sem autorização no Menu => só avaliação; na
      automação => BLOQUEADO. Nunca roda ao abrir a ferramenta.
    #>
    param([ValidateSet('Todas', 'Local180', 'AD9Meses', 'Local365')][string]$Escopo = 'Todas',
          [ValidateSet('Avaliar', 'Remover')][string]$Acao = 'Avaliar',
          [string]$Origem = 'Menu', [switch]$ConsultarAD, [string]$NomeModulo = '')
    $nome = if ($NomeModulo) { $NomeModulo } else { $Script:NomesModuloRegra[$Escopo] }
    Register-Solicitacao -Modulos @($nome) -Origem $Origem
    $modo = if ($Acao -eq 'Avaliar' -or $Script:Estado.ModoEfetivo -eq 'Auditoria') { 'Avaliacao' } elseif ($Script:Estado.Simulacao) { 'Simulacao' } else { 'Remocao' }
    $regrasEscopo = if ($Escopo -eq 'Todas') { @($Script:RegrasPerfil) } else { @($Escopo) }
    $auts = @($regrasEscopo | ForEach-Object { Get-DecisaoAutorizacaoExclusao -Politica $_ })
    if ($modo -eq 'Remocao' -and @($auts | Where-Object { $_.Autorizado }).Count -eq 0) {
        $mot = @($auts | ForEach-Object { $_.Motivos } | Select-Object -Unique)
        if ($Origem -eq 'Menu') {
            $modo = 'Avaliacao'
            Write-Log ('Remoção BLOQUEADA ({0}) — executando SOMENTE a avaliação.' -f ((Get-CodigosMotivo $mot) -join ',')) 'AVISO'
        } else {
            Write-Log ('Política(s) {0} BLOQUEADA(S): {1}' -f (($regrasEscopo | ForEach-Object { $Script:RotulosRegra[$_] }) -join ', '), ($mot -join ' / ')) 'SKIP'
            $Script:Estado.PoliticasPerfis = [pscustomobject]@{ Versao = $Script:Versao; Escopo = $Escopo; Origem = $Origem; Modo = 'Bloqueada'; RunId = $Script:Estado.RunId; MotivosAutorizacao = $mot
                                                                ColetadaEmSeg = (Get-SegundosMonotonicos); Itens = @(); Alvos = @(); Contadores = (Get-ContadoresPlano @()); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false }
            if ($Escopo -eq 'AD9Meses') { $Script:Estado.PoliticaInativosAD = $Script:Estado.PoliticasPerfis }
            Set-StatusModulo $nome 'BLOQUEADO' -Motivo ((Get-CodigosMotivo $mot) -join ',') -Realizado $false; return
        }
    }
    if ($modo -eq 'Remocao') {
        if (-not $Script:Ambiente.Administrador) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'privilégios insuficientes' -Realizado $false; return }
        if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'outra instância em execução' -Realizado $false; return }
    }
    $rotEsc = if ($Escopo -eq 'Todas') { 'TODAS AS REGRAS' } else { $Script:RotulosRegra[$Escopo].ToUpperInvariant() }
    Write-Titulo ('POLÍTICAS DE PERFIS — {0} — {1}' -f $rotEsc, $(switch ($modo) { 'Avaliacao' { 'AVALIAÇÃO (não remove)' } 'Simulacao' { 'SIMULAÇÃO (WhatIf)' } default { 'EXCLUSÃO' } }))
    $anterior = $Script:Estado.PoliticaAtiva
    $inicio = Get-Date; $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $plano = Get-AvaliacaoPerfis -Escopo $Escopo -ConsultarAD:$ConsultarAD -Origem $Origem -Modo $modo -SoAutorizaveis:($modo -ne 'Avaliacao')
        if ($plano.Falha) { Set-StatusModulo $nome 'FALHOU' -Motivo 'inventário de perfis indisponível' -Realizado $false; return }
        $itens = @(Get-ItensOrdenadosPlano -Itens @($plano.Itens))
        $interativo = ($Script:Estado.ModoEfetivo -in @('Interativo', 'Simulacao')) -and -not $Silencioso
        if ($interativo -and $modo -eq 'Avaliacao') { Show-UserTable -Usuarios $itens -Plano $plano }
        $c = $plano.Contadores
        if ($modo -eq 'Avaliacao') {
            Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Resultado 'Levantamento' `
                -Motivo ('{0} autorizado(s); {1} candidato(s) pelos critérios; consulta AD {2}; avaliação não remove' -f $c.Autorizados, $c.Candidatos, $plano.StatusConsultaAD); return
        }
        $alvos = @($itens | Where-Object { $_.Estado -eq 'Autorizado' })
        if ($alvos.Count -eq 0) {
            if ($interativo) { Show-UserTable -Usuarios $itens -Plano $plano }
            Set-StatusModulo $nome $(if ($Script:Estado.Simulacao) { 'SIMULADO' } else { 'CONCLUÍDO' }) -Realizado (-not $Script:Estado.Simulacao) -Resultado 'NenhumAlvo' `
                -Motivo ('nenhum alvo autorizado ({0} candidato(s) pelos critérios; consulta AD {1})' -f $c.Candidatos, $plano.StatusConsultaAD); return
        }
        if ($Script:Estado.ModoEfetivo -ne 'Corporativo') {
            if ($Silencioso -or $NaoPausar) {
                if (-not $Script:Estado.Simulacao) {
                    Write-Log 'Exclusão no modo Interativo sem operador presente — recusada (use -Modo Corporativo com a tarefa explícita).' 'SKIP'
                    Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'sem operador para confirmar' -Realizado $false; return
                }
            } else {
                $sel = @(Show-UserSelection -Usuarios $itens -Plano $plano)
                if ($sel.Count -eq 0) { Set-StatusModulo $nome $(if ($Script:Estado.Cancelado) { 'IGNORADO' } else { 'CONCLUÍDO' }) -Realizado $false -Motivo 'nenhum alvo selecionado'; return }
                if (-not (Confirm-UserDeletion -Selecionados $sel)) { Set-StatusModulo $nome $(if ($Script:Estado.Cancelado) { 'IGNORADO' } else { 'BLOQUEADO' }) -Realizado $false -Motivo 'confirmação "EXCLUIR <n>" não concedida'; return }
                $alvos = $sel
            }
        }
        $Script:Stats.UsuariosSelecionados = $alvos.Count
        # alvos vindos de outra origem (linhas antigas) recebem os campos de resultado do relatório
        foreach ($a in $alvos) { foreach ($pn in 'Acao', 'BackupResultado', 'PosCondicao') { if (-not $a.PSObject.Properties[$pn]) { $a | Add-Member -NotePropertyName $pn -NotePropertyValue $null } } }
        Write-Log ('Plano confirmado: {0}' -f (Get-TextoTotaisSelecao -Itens $alvos)) 'INFO'
        foreach ($a in $alvos) {
            $f0 = $Script:Stats.UsuariosComFalha; $a0 = $Script:Stats.UsuariosAbortados; $b0 = $Script:Stats.BackupsCriados
            $ok = $false
            try {
                if ($a.SemPerfil) {
                    $ok = [bool](Remove-ContaLocalSemPerfil -Conta ([pscustomobject]@{ Nome = $a.Nome; SID = $a.SID; LastLogon = $a.UltimoUsoLocalUtc }) -Decisao $a.Decisao)
                } else {
                    $u = [pscustomobject]@{ Nome = $a.Nome; SID = $a.SID; Perfil = $a.Caminho; Tipo = $a.Tipo; ContaLocal = ($a.Tipo -eq 'Local') }
                    $ok = [bool](Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica $a.Regra -Decisao $a.Decisao)
                }
            } catch { Write-Log ('Erro inesperado em {0}: {1}. Seguindo com os demais.' -f $a.Nome, (Get-ErroDescricao $_)) 'ERRO'; $Script:Stats.UsuariosComFalha++ }
            $a.BackupResultado = if ($Script:Stats.BackupsCriados -gt $b0) { 'criado e verificado' }
                                 elseif ("$($a.Backup)" -eq 'Obrigatorio') { $(if ($Script:Estado.Simulacao) { 'seria criado (simulação)' } else { 'não criado' }) }
                                 else { $(if ($Script:Estado.Simulacao) { 'SEM BACKUP (simulação)' } else { 'SEM BACKUP' }) }
            if ($Script:Estado.Simulacao) { $a.Acao = $(if ($ok) { 'Simulado' } else { 'Abortado (simulação)' }); continue }
            # pós-condição INDEPENDENTE do executor (relatório por alvo); leitura que falha => não confirmada
            try {
                $a.PosCondicao = if ($a.SemPerfil) { $aus = Test-ContaLocalAusentePorSid -Sid $a.SID; [pscustomobject]@{ ContaAusente = $aus; Completa = ($aus -eq $true) } }
                                 else { Get-PosCondicaoPerfil -Sid $a.SID -Caminho $a.Caminho -VerificarConta:($a.Tipo -eq 'Local') }
            } catch { $a.PosCondicao = [pscustomobject]@{ Completa = $false; Erro = (Get-ErroDescricao $_) } }
            if ($ok -and $a.PosCondicao.Completa) { $a.Acao = 'Removido' }
            elseif ($Script:Stats.UsuariosComFalha -gt $f0) { $a.Acao = 'Falha (remoção parcial ou não realizada)' }
            elseif ($Script:Stats.UsuariosAbortados -gt $a0) { $a.Acao = 'Abortado na revalidação' }
            else { $a.Acao = 'Falha (pós-condição não confirmada)' }
        }
        $plano.Contadores = Get-ContadoresPlano @($plano.Itens)
        $c = $plano.Contadores
        if ($interativo) { Show-UserTable -Usuarios @($alvos) -Plano $plano -Resultado }
        $st = if ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($c.Falhas -gt 0 -and $c.Removidos -eq 0) { 'FALHOU' } elseif ($c.Falhas -gt 0 -or $c.Abortados -gt 0) { 'PARCIAL' } else { 'CONCLUÍDO' }
        Set-StatusModulo $nome $st -Realizado ($st -eq 'CONCLUÍDO') -Resultado ('removidos={0}; abortados={1}; falhas={2}; simulados={3}' -f $c.Removidos, $c.Abortados, $c.Falhas, $c.Simulados) `
            -Motivo ('regras {0}; backup pela regra; conta AD preservada' -f (($regrasEscopo | ForEach-Object { $Script:RotulosRegra[$_] }) -join ', ')) `
            -ItensProcessados $c.Removidos -ItensIgnorados ($c.Abortados + $c.Falhas) -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds
    } finally {
        $Script:Estado.PoliticaAtiva = $anterior
    }
}

# =============================================================================
#  SEÇÃO 11 — DIAGNÓSTICO (somente leitura)
# =============================================================================

function Get-EspacoLivre {
    param([string]$Unidade = $env:SystemDrive.TrimEnd(':'))
    try { return [double](Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='${Unidade}:'" -ErrorAction Stop).FreeSpace }
    catch { return 0.0 }
}

# Constantes documentadas pela Microsoft (consultadas em 25/09/2026):
#  - "Registry key updates for Secure Boot: Windows devices with IT-managed
#    updates" (support.microsoft.com/.../2025/09/registry-key-updates-for-secure-boot-
#    windows-devices-with-it-managed-updates; alteração mais recente informada
#    na página: 20/03/2026): AvailableUpdates=0x5944, tarefa
#    \Microsoft\Windows\PI\Secure-Boot-Update (a cada 12 h), 0x4100 após a
#    primeira execução, acompanhamento por UEFICA2023Status/UEFICA2023Error,
#    AvailableUpdatesPolicy "somente referência" (escrito por GPO/Intune).
#  - KB5016061 "Secure Boot DB and DBX variable update events" (página
#    atualizada em 02/06/2026): classificação dos eventos TPM-WMI abaixo.
$Script:SecureBootChave           = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot'
$Script:SecureBootChaveServicing  = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\Servicing'
$Script:SecureBootAtualizarTodos  = 0x5944   # certificados 2023 + KEK + boot manager assinado PCA2023
$Script:SecureBootAguardaReinicio = 0x4100   # após a 1ª execução da tarefa
$Script:SecureBootTarefaCaminho   = '\Microsoft\Windows\PI\'
$Script:SecureBootTarefaNome      = 'Secure-Boot-Update'
$Script:SecureBootStatusValidos   = @('', 'NotStarted', 'InProgress', 'Updated')
# Classe de cada evento (KB5016061). A ordem cronológica decide: vale o
# evento classificado MAIS RECENTE desde o último boot.
$Script:SecureBootEventosClasse = @{
    1808 = 'Sucesso'; 1799 = 'Sucesso'; 1036 = 'Sucesso'; 1043 = 'Sucesso'; 1044 = 'Sucesso'; 1045 = 'Sucesso'
    1800 = 'Reinicio'; 1801 = 'Incompleto'
    1032 = 'BitLocker'; 1795 = 'Firmware'; 1796 = 'Firmware'; 1802 = 'Firmware'; 1803 = 'KEK'
    1797 = 'PreRequisito'; 1798 = 'PreRequisito'
}
$Script:SecureBootEventos = @(1032, 1036, 1043, 1044, 1045, 1795, 1796, 1797, 1798, 1799, 1800, 1801, 1802, 1803, 1808)

function Get-ResultadoSecureBoot {
    <# Função PURA: valor de Confirm-SecureBootUEFI ou o TIPO da exceção. #>
    param([object]$Valor, [string]$TipoErro)
    if ($TipoErro) {
        switch -Regex ($TipoErro) {
            'PlatformNotSupported' { return [pscustomobject]@{ ConsultaRealizada = $true;  Suportado = $false; Ativo = $false; Resultado = 'NaoSuportado' } }
            'UnauthorizedAccess'   { return [pscustomobject]@{ ConsultaRealizada = $false; Suportado = $null;  Ativo = $null;  Resultado = 'SemPrivilegio' } }
            default                { return [pscustomobject]@{ ConsultaRealizada = $false; Suportado = $null;  Ativo = $null;  Resultado = 'ConsultaFalhou' } }
        }
    }
    if ($Valor -eq $true)  { return [pscustomobject]@{ ConsultaRealizada = $true; Suportado = $true; Ativo = $true;  Resultado = 'Ativo' } }
    if ($Valor -eq $false) { return [pscustomobject]@{ ConsultaRealizada = $true; Suportado = $true; Ativo = $false; Resultado = 'Desativado' } }
    return [pscustomobject]@{ ConsultaRealizada = $false; Suportado = $null; Ativo = $null; Resultado = 'ConsultaFalhou' }
}

function Get-ResultadoTPM {
    <#
      Função PURA: consolida CIM (Win32_Tpm) e Get-Tpm. Falha de consulta NÃO é
      ausência; 2.0 sozinho NÃO é conformidade (precisa habilitado/ativo/pronto).
    #>
    param($Cim, $GetTpm, [bool]$CimFalhou, [bool]$GetTpmFalhou)
    $consulta = (-not $CimFalhou) -or (-not $GetTpmFalhou -and $null -ne $GetTpm)
    $presente = $null
    if (-not $GetTpmFalhou -and $null -ne $GetTpm) { $presente = [bool]$GetTpm.TpmPresent }
    elseif (-not $CimFalhou) { $presente = ($null -ne $Cim) }
    $versao = if ($Cim) { [string]$Cim.SpecVersion } else { $null }
    $habil  = if ($GetTpm -and $null -ne $GetTpm.TpmEnabled)   { [bool]$GetTpm.TpmEnabled }   elseif ($Cim) { $Cim.IsEnabled_InitialValue } else { $null }
    $ativo  = if ($GetTpm -and $null -ne $GetTpm.TpmActivated) { [bool]$GetTpm.TpmActivated } elseif ($Cim) { $Cim.IsActivated_InitialValue } else { $null }
    $pronto = if ($GetTpm -and $null -ne $GetTpm.TpmReady)     { [bool]$GetTpm.TpmReady }     else { $null }

    $res = if (-not $consulta) { 'ConsultaFalhou' }
           elseif ($presente -eq $false) { 'Ausente' }
           elseif ($versao -and $versao -notmatch '(^|[^\d])2\.0') { 'VersaoNaoConforme' }
           elseif (($habil -eq $false) -or ($ativo -eq $false) -or ($pronto -eq $false)) { 'NaoPronto' }
           elseif ($presente -eq $true -and -not $versao) { 'PresenteVersaoDesconhecida' }
           elseif ($presente -eq $true) { 'Conforme' }
           else { 'Indeterminado' }
    $legado = switch ($res) { 'Conforme' { 'OK' } 'Ausente' { 'FALHA' } 'NaoPronto' { 'ATENÇÃO' } 'VersaoNaoConforme' { 'ATENÇÃO' } default { 'INDETERMINADO' } }
    return [pscustomobject]@{ ConsultaRealizada = $consulta; Presente = $presente; Versao = $versao; Habilitado = $habil
                              Ativado = $ativo; Pronto = $pronto; Resultado = $res; Conforme = ($res -eq 'Conforme'); Status = $legado }
}

function Get-EstadoCertificadosUEFI {
    <#
      Função PURA: estado da migração para os certificados 2023 a partir do
      Registro (Servicing) e dos eventos TPM-WMI desde o último boot.
      7.4.0:
        - -Eventos é a sequência CRONOLÓGICA (mais antigo primeiro, sem
          deduplicar): vale o evento classificado mais recente. Na 7.3.0 um
          1032 antigo seguido de sucesso continuava "BloqueadoBitLocker";
        - UEFICA2023Status fora de NotStarted/InProgress/Updated => Indeterminado.
      Mantido: "Windows UEFI CA 2023" no db não comprova migração completa;
      0x4000 final é estado documentado; WindowsUEFICA2023Capable não é usado.
    #>
    param($Registro, [int[]]$Eventos = @(), $Marcadores = $null)
    $st  = "$($Registro.UEFICA2023Status)"
    $err = if ($null -ne $Registro.UEFICA2023Error) { [int64]$Registro.UEFICA2023Error } else { 0 }
    $au  = if ($null -ne $Registro.AvailableUpdates) { [int64]$Registro.AvailableUpdates } else { 0 }
    $pol = if ($null -ne $Registro.AvailableUpdatesPolicy) { [int64]$Registro.AvailableUpdatesPolicy } else { 0 }
    $ev  = @($Eventos)
    $ultimo = $null; $classe = $null
    for ($i = $ev.Count - 1; $i -ge 0; $i--) {
        if ($Script:SecureBootEventosClasse.ContainsKey([int]$ev[$i])) { $ultimo = [int]$ev[$i]; $classe = $Script:SecureBootEventosClasse[$ultimo]; break }
    }

    $res = if ($st -eq 'Updated' -and $err -eq 0) { 'Atualizado' }
           elseif ($Script:SecureBootStatusValidos -notcontains $st) { 'Indeterminado' }
           elseif ($classe -eq 'BitLocker') { 'BloqueadoBitLocker' }
           elseif ($classe -eq 'Firmware') { 'BloqueadoFirmware' }
           elseif ($classe -eq 'KEK') { 'KEKOEMAusente' }
           elseif ($classe -eq 'PreRequisito') { 'BloqueadoPreRequisito' }
           elseif ($err -ne 0) { 'Erro' }
           elseif (($classe -eq 'Reinicio') -or ($au -eq $Script:SecureBootAguardaReinicio)) { 'PendenteReinicio' }
           elseif ($st -eq 'InProgress' -or $au -ne 0) { 'EmAndamento' }
           elseif ($Marcadores -and $Marcadores.WindowsUEFICA2023NoDb) { 'MigracaoIncompleta' }
           elseif (-not $st -or $st -eq 'NotStarted') { 'NaoIniciado' }
           else { 'Indeterminado' }
    return [pscustomobject]@{
        Resultado = $res; Conforme = ($res -eq 'Atualizado'); GerenciadoPorPolitica = ($pol -ne 0)
        EmAndamento = ($res -in @('EmAndamento', 'PendenteReinicio')); Status = $st; Erro = $err
        AvailableUpdates = ('0x{0:X}' -f $au); UltimoEvento = $ultimo; ClasseUltimoEvento = $classe
        ConclusaoPorEvento = ($ultimo -eq 1808)
    }
}

function Get-InventarioCertificadosUEFI {
    <#
      Coleta (somente leitura) do estado dos certificados UEFI/Secure Boot.
      7.4.0 — distingue DADO AUSENTE ESPERADO de FALHA DE CONSULTA:
        ausente esperado : chave Servicing inexistente (nada processado ainda),
                           valor não definido, nenhum evento desde o boot
                           (NoMatchingEventsFound), tarefa inexistente;
        falha            : exceção ao ler Registro, eventos ou tarefa, cmdlet
                           indisponível, LastBootUpTime ilegível.
      ConsultaRealizada = nenhuma falha. Falhas ficam em .Falhas.
      Eventos preservam ordem cronológica e horário (UTC) em .EventosDetalhe;
      .Eventos é a lista de IDs na mesma ordem (sem deduplicar).
    #>
    $reg = [ordered]@{ AvailableUpdates = $null; AvailableUpdatesPolicy = $null; UEFICA2023Status = $null; UEFICA2023Error = $null; UEFICA2023ErrorEvent = $null }
    $falhas = @(); $ausentes = @()
    foreach ($par in @(@($Script:SecureBootChave, @('AvailableUpdates', 'AvailableUpdatesPolicy')),
                       @($Script:SecureBootChaveServicing, @('UEFICA2023Status', 'UEFICA2023Error', 'UEFICA2023ErrorEvent')))) {
        $existe = $null
        try { $existe = [bool](Test-Path -LiteralPath $par[0] -ErrorAction Stop) } catch { $falhas += ("Registro {0}: {1}" -f $par[0], (Get-ErroDescricao $_)); continue }
        if (-not $existe) { $ausentes += "chave ausente: $($par[0])"; continue }
        try {
            $p = Get-ItemProperty -LiteralPath $par[0] -ErrorAction Stop
            foreach ($n in $par[1]) { if ($p.PSObject.Properties.Name -contains $n) { $reg[$n] = $p.$n } }
        } catch { $falhas += ("Registro {0}: {1}" -f $par[0], (Get-ErroDescricao $_)) }
    }

    # Marcadores do db/KEK: AUXILIARES (informativos). Falha não bloqueia, mas é registrada.
    $marc = [ordered]@{ WindowsUEFICA2023NoDb = $null; MicrosoftUEFICA2023NoDb = $null; KEK2023 = $null; Falha = $null }
    if (Test-ComandoDisponivel -Nome 'Get-SecureBootUEFI') {
        try {
            $db = [Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name db -ErrorAction Stop).bytes)
            $marc.WindowsUEFICA2023NoDb = [bool]($db -match 'Windows UEFI CA 2023')
            $marc.MicrosoftUEFICA2023NoDb = [bool]($db -match 'Microsoft UEFI CA 2023')
        } catch { $marc.Falha = "db: $(Get-ErroDescricao $_)" }
        try {
            $kek = [Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name KEK -ErrorAction Stop).bytes)
            $marc.KEK2023 = [bool]($kek -match 'KEK 2K CA 2023')
        } catch { $marc.Falha = (@($marc.Falha, "KEK: $(Get-ErroDescricao $_)") | Where-Object { $_ }) -join '; ' }
    } else { $marc.Falha = 'Get-SecureBootUEFI indisponível' }

    $detalhe = @()
    $boot = $null
    try { $boot = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime } catch { $falhas += ('LastBootUpTime: {0}' -f (Get-ErroDescricao $_)) }
    if ($boot) {
        try {
            $brutos = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-TPM-WMI'; Id = $Script:SecureBootEventos; StartTime = $boot } -ErrorAction Stop)
            $detalhe = @($brutos | Sort-Object -Property @{ Expression = { [datetime]$_.TimeCreated } }, @{ Expression = { [int64]$_.RecordId } } | ForEach-Object {
                [pscustomobject]@{ Id = [int]$_.Id; TimeCreatedUtc = ([datetime]$_.TimeCreated).ToUniversalTime().ToString('o'); RecordId = $_.RecordId } })
        } catch {
            if ("$($_.FullyQualifiedErrorId)" -match '^NoMatchingEventsFound') { $ausentes += 'nenhum evento TPM-WMI desde o boot' }
            else { $falhas += ('eventos TPM-WMI: {0}' -f (Get-ErroDescricao $_)) }
        }
    }
    $ids = @($detalhe | ForEach-Object { $_.Id })

    $tarefa = $null
    if (-not (Test-ComandoDisponivel -Nome 'Get-ScheduledTask')) { $falhas += 'Get-ScheduledTask indisponível: existência da tarefa não verificável' }
    else {
        try { $tarefa = [bool](Get-ScheduledTask -TaskPath $Script:SecureBootTarefaCaminho -TaskName $Script:SecureBootTarefaNome -ErrorAction Stop) }
        catch {
            if ("$($_.FullyQualifiedErrorId)" -match '^CmdletizationQuery_NotFound') { $tarefa = $false }
            else { $falhas += ('tarefa {0}{1}: {2}' -f $Script:SecureBootTarefaCaminho, $Script:SecureBootTarefaNome, (Get-ErroDescricao $_)) }
        }
    }

    $estado = Get-EstadoCertificadosUEFI -Registro ([pscustomobject]$reg) -Eventos $ids -Marcadores ([pscustomobject]$marc)
    return [pscustomobject]@{ ConsultaRealizada = ($falhas.Count -eq 0); Falhas = @($falhas); Ausentes = @($ausentes)
                              Registro = [pscustomobject]$reg; Marcadores = [pscustomobject]$marc
                              Eventos = $ids; EventosDetalhe = $detalhe; TarefaExiste = $tarefa; Estado = $estado }
}

function Test-TPM {
    <# Coleta CIM + Get-Tpm e delega a decisão a Get-ResultadoTPM. #>
    $cim = $null; $cimFalhou = $false; $gt = $null; $gtFalhou = $true
    try { $cim = Get-CimInstance -Namespace 'Root\CIMv2\Security\MicrosoftTpm' -ClassName Win32_Tpm -ErrorAction Stop }
    catch { $cimFalhou = $true; Write-Log ('TPM via CIM: consulta falhou ({0}) — isso NÃO significa ausência.' -f (Get-ErroDescricao $_)) 'AVISO' }
    if (Get-Command -Name Get-Tpm -ErrorAction SilentlyContinue) {
        try { $gt = Get-Tpm -ErrorAction Stop; $gtFalhou = $false } catch { Write-Log ('Get-Tpm falhou ({0}).' -f (Get-ErroDescricao $_)) 'DETAL' -SemConsole }
    }
    $r = Get-ResultadoTPM -Cim $cim -GetTpm $gt -CimFalhou $cimFalhou -GetTpmFalhou $gtFalhou
    Write-Log ('TPM — consulta: {0} | resultado: {1} | presente: {2} | versão: {3} | habilitado: {4} | ativado: {5} | pronto: {6}' -f `
        $(if ($r.ConsultaRealizada) { 'realizada' } else { 'FALHOU' }), $r.Resultado, $r.Presente, $r.Versao, $r.Habilitado, $r.Ativado, $r.Pronto) $(if ($r.Conforme) { 'OK' } else { 'AVISO' })
    return $r
}

function Test-SecureBoot {
    <# Consulta Secure Boot e delega a decisão a Get-ResultadoSecureBoot. #>
    if (-not (Get-Command -Name Confirm-SecureBootUEFI -ErrorAction SilentlyContinue)) {
        Write-Log 'Cmdlets de Secure Boot indisponíveis nesta edição.' 'AVISO'
        return (Get-ResultadoSecureBoot -Valor $null -TipoErro 'CmdletAusente')
    }
    $valor = $null; $tipo = $null
    try { $valor = Confirm-SecureBootUEFI -ErrorAction Stop } catch { $tipo = $_.Exception.GetType().Name }
    $r = Get-ResultadoSecureBoot -Valor $valor -TipoErro $tipo
    Write-Log ('Secure Boot — consulta: {0} | resultado: {1}' -f $(if ($r.ConsultaRealizada) { 'realizada' } else { 'FALHOU' }), $r.Resultado) $(if ($r.Resultado -eq 'Ativo') { 'OK' } else { 'AVISO' })
    return $r
}

function Get-EstadoDisco {
    <#
      rc2 — coleta (somente leitura) do espaço livre do volume do sistema.
      COMPLEMENTAR ao diagnóstico de segurança: a falha fica registrada na
      fonte 'Disco' (antes era engolida em silêncio), mas não torna o
      diagnóstico de segurança incompleto nem altera o código de saída.
    #>
    $u = $env:SystemDrive
    try {
        $d = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$u'" -ErrorAction Stop
        if (-not $d -or -not ($d.Size -gt 0)) { return [pscustomobject]@{ Unidade = $u; Livre = $null; Total = $null; Percentual = $null; Erro = 'volume sem tamanho informado' } }
        return [pscustomobject]@{ Unidade = $u; Livre = [double]$d.FreeSpace; Total = [double]$d.Size; Percentual = [Math]::Round(($d.FreeSpace / $d.Size) * 100, 1); Erro = $null }
    } catch {
        return [pscustomobject]@{ Unidade = $u; Livre = $null; Total = $null; Percentual = $null; Erro = (Get-ErroDescricao $_) }
    }
}

function Get-FontesDiagnostico {
    <#
      Função PURA (rc2): estado da CONSULTA de cada fonte do diagnóstico,
      independente do achado (conformidade), que fica no objeto da fonte.
        Consultada    : a consulta terminou e o resultado é legível;
        SemPrivilegio : acesso negado à fonte;
        Falhou        : consulta com erro ou resultado não verificável;
        NaoConsultada : nenhuma coleta.
      TPM, Secure Boot e certificados UEFI são PRINCIPAIS; Disco é
      complementar (não entra no agregado).
    #>
    param($TPM, $SecureBoot, $Certificados, $Disco)
    $novo = { param($Nome, $Rotulo, [bool]$Principal, $Estado, $Detalhe)
        [pscustomobject]@{ Nome = $Nome; Rotulo = $Rotulo; Principal = $Principal; Estado = $Estado; Detalhe = "$Detalhe" } }
    $f = [ordered]@{}
    $f.TPM = if (-not $TPM) { & $novo 'TPM' 'TPM' $true 'NaoConsultada' 'sem coleta' }
             elseif ($TPM.ConsultaRealizada -eq $true) { & $novo 'TPM' 'TPM' $true 'Consultada' $TPM.Resultado }
             else { & $novo 'TPM' 'TPM' $true 'Falhou' $TPM.Resultado }
    $f.SecureBoot = if (-not $SecureBoot) { & $novo 'SecureBoot' 'Secure Boot' $true 'NaoConsultada' 'sem coleta' }
                    elseif ($SecureBoot.ConsultaRealizada -eq $true) { & $novo 'SecureBoot' 'Secure Boot' $true 'Consultada' $SecureBoot.Resultado }
                    elseif ("$($SecureBoot.Resultado)" -eq 'SemPrivilegio') { & $novo 'SecureBoot' 'Secure Boot' $true 'SemPrivilegio' 'acesso negado' }
                    else { & $novo 'SecureBoot' 'Secure Boot' $true 'Falhou' $SecureBoot.Resultado }
    $f.CertificadosUEFI = if (-not $Certificados) { & $novo 'CertificadosUEFI' 'Certificados UEFI' $true 'NaoConsultada' 'sem coleta' }
                          elseif ($Certificados.ConsultaRealizada -eq $true) { & $novo 'CertificadosUEFI' 'Certificados UEFI' $true 'Consultada' $Certificados.Estado.Resultado }
                          else { & $novo 'CertificadosUEFI' 'Certificados UEFI' $true 'Falhou' ((@($Certificados.Falhas) | Select-Object -First 2) -join '; ') }
    $f.Disco = if (-not $Disco) { & $novo 'Disco' 'Disco' $false 'NaoConsultada' 'sem coleta' }
               elseif ($Disco.Erro) { & $novo 'Disco' ("Disco {0}" -f $Disco.Unidade) $false 'Falhou' $Disco.Erro }
               else { & $novo 'Disco' ("Disco {0}" -f $Disco.Unidade) $false 'Consultada' ("{0}% livre" -f $Disco.Percentual) }
    return $f
}

function Get-StatusAgregadoDiagnostico {
    <#
      Função PURA (rc2): estado do módulo agregado 'Diagnóstico' = EXECUÇÃO
      da consulta, nunca conformidade do equipamento.
      rc3 (QA-02) — contrato EXPLÍCITO: as fontes obrigatórias TPM,
      SecureBoot e CertificadosUEFI precisam existir, não ser nulas, ter os
      campos Estado e Principal, Principal=[bool]$true e Estado exatamente
      'Consultada'. Qualquer desvio (chave ausente, valor nulo, campo ausente,
      erro, valor desconhecido ou dado contraditório) => PARCIAL com motivo
      específico. A rc2 aceitava só Fontes.TPM e dizia "TPM, Secure Boot e
      certificados UEFI consultados". Fontes extras (Disco) são
      complementares e não entram no agregado.
    #>
    param($Fontes)
    $obrigatorias = @('TPM', 'SecureBoot', 'CertificadosUEFI')
    $pend = @(); $ok = @()
    foreach ($n in $obrigatorias) {
        $e = Get-FonteDoInventario -Fontes $Fontes -Nome $n
        if (-not $e.Existe) { $pend += [pscustomobject]@{ Nome = $n; Motivo = "$n (ausente)" }; continue }
        $f = $e.Valor
        if ($null -eq $f) { $pend += [pscustomobject]@{ Nome = $n; Motivo = "$n (sem dados)" }; continue }
        $campos = @($f.PSObject.Properties.Name)
        if ($campos -notcontains 'Estado' -or $campos -notcontains 'Principal') { $pend += [pscustomobject]@{ Nome = $n; Motivo = "$n (campo Estado/Principal ausente)" }; continue }
        if (-not (($f.Principal -is [bool]) -and $f.Principal)) { $pend += [pscustomobject]@{ Nome = $n; Motivo = "$n (fonte obrigatória marcada como não principal — dado contraditório)" }; continue }
        if ("$($f.Estado)" -cne 'Consultada') { $pend += [pscustomobject]@{ Nome = $n; Motivo = ('{0} ({1})' -f $n, $(if ("$($f.Estado)") { $f.Estado } else { 'estado vazio' })) }; continue }
        $ok += $(if ($campos -contains 'Rotulo' -and $f.Rotulo) { "$($f.Rotulo)" } else { $n })
    }
    if ($pend.Count -eq 0) {
        return [pscustomobject]@{ Status = 'CONCLUÍDO'; Realizado = $true; Resultado = 'ConsultaCompleta'
                                  Motivo = ('fontes obrigatórias consultadas: {0} (conformidade: ver cada item)' -f ($ok -join ', ')); Pendentes = @() }
    }
    return [pscustomobject]@{ Status = 'PARCIAL'; Realizado = $false; Resultado = 'ConsultaIncompleta'
                              Motivo = ('fonte(s) obrigatória(s) não verificada(s): {0}' -f (($pend | ForEach-Object { $_.Motivo }) -join ', '))
                              Pendentes = @($pend | ForEach-Object { $_.Nome }) }
}

function Start-SystemDiagnostics {
    <#
      Verificação de segurança de plataforma (somente leitura), com flag por
      RunId: não repete no mesmo processo salvo -Forcar. Distingue CONSULTA
      realizada de CONFORMIDADE — uma máquina não conforme nunca é exibida
      como "tudo OK".
      rc2:
        - o agregado 'Diagnóstico' vem das fontes (Get-StatusAgregadoDiagnostico):
          CONCLUÍDO/Realizado só com TPM, Secure Boot e certificados UEFI
          consultados; senão PARCIAL com as fontes pendentes (na rc1 era
          CONCLUÍDO/Realizado=true incondicional);
        - metadados da coleta em $Script:Estado.Seguranca: ColetadoEmUtc,
          ColetadoEmSeg (relógio monotônico), Origem, Rodada, Fontes (estado
          por fonte), Completo, Status — base do painel da tela principal;
        - a TENTATIVA é registrada antes da coleta (DiagnosticoTentativa): se
          a coleta lançar exceção, o painel mostra que a atualização falhou e
          que os dados exibidos são da consulta anterior;
        - a apresentação usa o modelo do painel (Get-ModeloPainel): nada de
          "consulta realizada" para fonte que falhou.
      Nunca aciona atualização de certificados (isso é só a opção 12).
      -SemResumo: não imprime o resumo do painel (a opção 7 mostra logo em
      seguida a tela de detalhes, que já contém o painel).
    #>
    param([switch]$Forcar, [string]$Origem = 'Menu', [switch]$SemResumo)

    $sg = $Script:Estado.Seguranca
    if ($sg -and $sg.RunId -eq $Script:Estado.RunId -and -not $Forcar) {
        Write-Log ('Verificações de segurança já realizadas nesta execução (RunId {0}).' -f $sg.RunId) 'INFO'
        return $sg
    }

    $tentativa = [pscustomobject]@{ InicioUtc = [DateTime]::UtcNow; InicioSeg = (Get-SegundosMonotonicos); Origem = $Origem; Concluida = $false; Erro = $null }
    $Script:Estado.DiagnosticoTentativa = $tentativa
    try {
        Write-Titulo 'DIAGNÓSTICO DO SISTEMA'
        $a = $Script:Ambiente
        Write-Log ('Computador: {0} | Contexto: {1} | SID: {2}' -f $a.Computador, $(if ("$($a.ContaExecucao)") { $a.ContaExecucao } else { 'não identificado' }), $a.UsuarioSID) 'INFO'
        Write-Log ('Sistema: {0} | {1} (build {2}) | {3}' -f $a.SO, $a.Versao, $a.Build, $a.Arquitetura) 'INFO'
        Write-Log ('Geração: {0} | Ingresso: {1} | Papel: {2}' -f $a.Geracao, $a.TipoIngresso, $a.PapelMaquinaTexto) 'INFO'
        $disco = Get-EstadoDisco
        if ($disco.Erro) { Write-Log ('Disco {0} — espaço livre NÃO verificado ({1}).' -f $disco.Unidade, $disco.Erro) 'AVISO' }
        else { Write-Log ('Disco {0} — livre {1} de {2} ({3}%)' -f $disco.Unidade, (Format-Bytes $disco.Livre), (Format-Bytes $disco.Total), $disco.Percentual) $(if ($disco.Percentual -lt 10) { 'AVISO' } else { 'INFO' }) }

        Write-Titulo 'SEGURANÇA DE PLATAFORMA (TPM / SECURE BOOT / CERTIFICADOS UEFI)'
        $tpm = Test-TPM
        $sb  = Test-SecureBoot
        $inv = Get-InventarioCertificadosUEFI
        Write-Log ('Certificados UEFI — consulta: {0} | resultado: {1} | UEFICA2023Status: {2} | AvailableUpdates: {3} | gerenciado por política: {4}' -f `
            $(if ($inv.ConsultaRealizada) { 'realizada' } else { 'PARCIAL' }), $inv.Estado.Resultado, $(if ($inv.Estado.Status) { $inv.Estado.Status } else { 'n/d' }),
            $inv.Estado.AvailableUpdates, $inv.Estado.GerenciadoPorPolitica) $(if ($inv.Estado.Conforme) { 'OK' } else { 'AVISO' })
        if ($inv.Marcadores.WindowsUEFICA2023NoDb -and -not $inv.Estado.Conforme) {
            Write-Log 'Observação: "Windows UEFI CA 2023" já consta no db, mas isso sozinho não comprova migração completa (KEK e boot manager fazem parte).' 'INFO'
        }

        Set-StatusModulo 'TPM' $(if ($tpm.ConsultaRealizada) { 'CONCLUÍDO' } else { 'PARCIAL' }) -Realizado $tpm.ConsultaRealizada -Resultado $tpm.Resultado `
            -Motivo $(if ($tpm.Conforme) { 'conforme' } else { "não conforme: $($tpm.Resultado)" })
        Set-StatusModulo 'Secure Boot' $(if ($sb.ConsultaRealizada) { 'CONCLUÍDO' } else { 'PARCIAL' }) -Realizado $sb.ConsultaRealizada -Resultado $sb.Resultado `
            -Motivo $(if ($sb.Resultado -eq 'Ativo') { 'conforme' } else { "não conforme: $($sb.Resultado)" })
        Set-StatusModulo 'Certificados UEFI (inventário)' $(if ($inv.ConsultaRealizada) { 'CONCLUÍDO' } else { 'PARCIAL' }) -Realizado $inv.ConsultaRealizada `
            -Resultado $inv.Estado.Resultado -Evidencias @("UEFICA2023Status=$($inv.Estado.Status)", "AvailableUpdates=$($inv.Estado.AvailableUpdates)", ("eventos atuais: {0}" -f (@($inv.Eventos) -join ',')))

        $fontes = Get-FontesDiagnostico -TPM $tpm -SecureBoot $sb -Certificados $inv -Disco $disco
        $agr = Get-StatusAgregadoDiagnostico -Fontes $fontes
        Set-StatusModulo 'Diagnóstico' $agr.Status -Realizado $agr.Realizado -Resultado $agr.Resultado -Motivo $agr.Motivo `
            -Evidencias @($fontes.Values | ForEach-Object { '{0}: {1} ({2})' -f $_.Rotulo, $_.Estado, $_.Detalhe })
        if (-not $agr.Realizado) { Write-Log ('Diagnóstico INCOMPLETO — {0}.' -f $agr.Motivo) 'AVISO' }

        $Script:Estado.DiagnosticoRodadas = [int]$Script:Estado.DiagnosticoRodadas + 1
        $Script:Estado.Seguranca = [pscustomobject]@{
            RunId = $Script:Estado.RunId; TPM = $tpm; SecureBoot = $sb; CertificadosUEFI = $inv; Disco = $disco
            ColetadoEmUtc = [DateTime]::UtcNow; ColetadoEmSeg = (Get-SegundosMonotonicos); Origem = $Origem
            Rodada = $Script:Estado.DiagnosticoRodadas; Fontes = $fontes; Completo = [bool]$agr.Realizado; Status = $agr.Status
        }
        $tentativa.Concluida = $true
    } catch {
        $tentativa.Erro = Get-ErroDescricao $_
        Write-Log ('Coleta do diagnóstico interrompida: {0}. O painel continua mostrando a consulta anterior, identificada como tal.' -f $tentativa.Erro) 'AVISO'
        throw
    }
    if (-not $Silencioso -and -not $SemResumo) {
        $l = New-Object System.Collections.ArrayList
        [void]$l.Add(@())
        Add-LinhasPainel -Destino $l -Modelo (Get-ModeloPainelAtual) -Largura (Get-DimensoesConsole).Largura -SemDica
        Write-LinhasTela -Linhas $l
    }
    return $Script:Estado.Seguranca
}

function Get-ResultadoBitLocker {
    <#
      Função PURA (7.4.0) — interpreta o estado do BitLocker do volume do
      Windows segundo Win32_EncryptableVolume (Microsoft Learn):
        GetProtectionStatus: ReturnValue 0 = S_OK; ProtectionStatus 0 = OFF,
        1 = ON, 2 = UNKNOWN (ex.: volume bloqueado).
      Regras fail-closed (a 7.3.0 ignorava ReturnValue e tratava qualquer
      status diferente de 1 como "desligado"):
        - consulta/namespace/volume indisponível          => NÃO verificado;
        - ReturnValue ausente ou ≠ 0 em qualquer método    => NÃO verificado;
        - ProtectionStatus 2, ausente ou inesperado        => NÃO verificado;
        - ProtectionStatus 0                               => verificado, desligado;
        - ProtectionStatus 1 + IDs de protetor numérico válidos ({GUID})
                                                            => verificado, protegido,
                                                               com protetor de recuperação;
        - ID de protetor malformado                        => NÃO verificado.
      "Tem protetor" NÃO significa que a recuperação esteja disponível fora da
      máquina: isso só é afirmado por atestação (RecuperacaoExternaConfirmada).
      Nenhum segredo é lido: só o prefixo de 8 dígitos do ID (o mesmo exibido
      na tela de recuperação) é devolvido para conferência.
    #>
    param(
        [string]$ErroConsulta,
        [bool]$VolumeEncontrado = $true,
        [object]$RetornoStatus,
        [object]$ProtectionStatus,
        [object]$RetornoProtetores,
        [object[]]$IdsProtetores = @()
    )
    $r = [ordered]@{ Verificado = $false; Protegido = $null; TemRecuperacao = $null; IdsRecuperacao = @()
                     RecuperacaoExternaConfirmada = $null; Codigo = ''; Motivo = '' }
    $fim = { param($Cod, $Mot) $r.Codigo = $Cod; $r.Motivo = $Mot; return [pscustomobject]$r }
    if ($ErroConsulta) { return (& $fim 'ConsultaFalhou' "estado do BitLocker não verificável: $ErroConsulta") }
    if (-not $VolumeEncontrado) { return (& $fim 'VolumeNaoEncontrado' 'volume do Windows não listado por Win32_EncryptableVolume — criptografia não verificável') }
    if ($null -eq $RetornoStatus -or [int64]$RetornoStatus -ne 0) {
        $hex = if ($null -eq $RetornoStatus) { 'ausente' } else { '0x{0:X8}' -f ([int64]$RetornoStatus -band 0xFFFFFFFF) }
        return (& $fim 'StatusFalhou' "GetProtectionStatus falhou (ReturnValue $hex)")
    }
    if ($null -eq $ProtectionStatus) { return (& $fim 'StatusAusente' 'GetProtectionStatus sem ProtectionStatus') }
    switch ([int64]$ProtectionStatus) {
        0 { $r.Verificado = $true; $r.Protegido = $false; return (& $fim 'Desligado' 'proteção BitLocker desligada (ProtectionStatus=0)') }
        2 { return (& $fim 'Desconhecido' 'ProtectionStatus=2 (desconhecido; ex.: volume bloqueado)') }
        1 { }
        default { return (& $fim 'StatusInesperado' ("ProtectionStatus inesperado: {0}" -f $ProtectionStatus)) }
    }
    if ($null -eq $RetornoProtetores -or [int64]$RetornoProtetores -ne 0) {
        $hex = if ($null -eq $RetornoProtetores) { 'ausente' } else { '0x{0:X8}' -f ([int64]$RetornoProtetores -band 0xFFFFFFFF) }
        return (& $fim 'ProtetoresFalhou' "GetKeyProtectors falhou (ReturnValue $hex)")
    }
    $ids = @(@($IdsProtetores) | Where-Object { $null -ne $_ -and "$_" -ne '' })
    $invalidos = @($ids | Where-Object { "$_" -notmatch '^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$' })
    if ($invalidos.Count -gt 0) { return (& $fim 'IdInvalido' ("{0} ID(s) de protetor malformado(s)" -f $invalidos.Count)) }
    $r.Verificado = $true; $r.Protegido = $true
    $r.TemRecuperacao = ($ids.Count -gt 0)
    $r.IdsRecuperacao = @($ids | ForEach-Object { "$_".Substring(1, 8).ToUpperInvariant() })
    if ($ids.Count -eq 0) { return (& $fim 'SemRecuperacao' 'protegido, SEM protetor de senha numérica de recuperação') }
    return (& $fim 'ProtegidoComRecuperacao' ('protegido; protetor(es) de recuperação: {0} — custódia externa NÃO verificada' -f ($r.IdsRecuperacao -join ', ')))
}

function Test-BitLockerParaUEFI {
    <#
      Coleta (somente leitura) do BitLocker do volume do Windows e decisão por
      Get-ResultadoBitLocker. NUNCA lê a senha de recuperação, não suspende,
      não altera protetores.
    #>
    $v = $null
    try {
        $v = @(Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume `
                               -Filter "DriveLetter='$($env:SystemDrive)'" -ErrorAction Stop)
    } catch {
        return (Get-ResultadoBitLocker -ErroConsulta (Get-ErroDescricao $_))
    }
    if ($v.Count -ne 1) { return (Get-ResultadoBitLocker -VolumeEncontrado $false) }
    $st = $null
    try { $st = Invoke-CimMethod -InputObject $v[0] -MethodName GetProtectionStatus -ErrorAction Stop }
    catch { return (Get-ResultadoBitLocker -ErroConsulta ('GetProtectionStatus: {0}' -f (Get-ErroDescricao $_))) }
    $parcial = Get-ResultadoBitLocker -RetornoStatus $st.ReturnValue -ProtectionStatus $st.ProtectionStatus -RetornoProtetores 0
    if ($parcial.Codigo -ne 'SemRecuperacao') { return $parcial }   # não protegido ou não verificável: decide aqui
    $kp = $null
    try { $kp = Invoke-CimMethod -InputObject $v[0] -MethodName GetKeyProtectors -Arguments @{ KeyProtectorType = [uint32]3 } -ErrorAction Stop }
    catch { return (Get-ResultadoBitLocker -ErroConsulta ('GetKeyProtectors: {0}' -f (Get-ErroDescricao $_))) }
    return (Get-ResultadoBitLocker -RetornoStatus $st.ReturnValue -ProtectionStatus $st.ProtectionStatus `
                                   -RetornoProtetores $kp.ReturnValue -IdsProtetores @($kp.VolumeKeyProtectorID))
}

function Get-PreCondicoesUEFI {
    <# Coleta TODAS as pré-condições da atualização UEFI (somente leitura). #>
    return [pscustomobject]@{
        Permitido     = [bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI
        Administrador = [bool](Test-Administrator)
        SecureBoot    = Test-SecureBoot
        Inventario    = Get-InventarioCertificadosUEFI
        BitLocker     = Test-BitLockerParaUEFI
    }
}

function Get-DecisaoAtualizacaoUEFI {
    <#
      Função PURA (7.4.0): decide se a solicitação de atualização pode ser
      registrada. Acao = Solicitar | ConfirmarRecuperacao | Parar. Quando Parar,
      Status/Resultado/Motivo dizem o estado do módulo. Estado desconhecido
      (consulta com falha, UEFICA2023Status inesperado, BitLocker não
      verificável) NUNCA vira solicitação.
      -IdsConfirmados: IDs de protetor confirmados pelo operador/atestação; se
      mudarem até a revalidação dentro do mutex, a solicitação é recusada.
    #>
    param($Pre, [bool]$RecuperacaoConfirmada = $false, [string[]]$IdsConfirmados = @())
    $parar = { param($St, $Res, $Mot, [bool]$Real = $false) [pscustomobject]@{ Acao = 'Parar'; Status = $St; Resultado = $Res; Motivo = $Mot; Realizado = $Real } }
    if (-not $Pre.Permitido) { return (& $parar 'BLOQUEADO' 'Desabilitado' 'desabilitado na configuração (PermitirAtualizacaoCertificadosUEFI=false)') }
    if (-not $Pre.Administrador) { return (& $parar 'BLOQUEADO' 'SemPrivilegio' 'privilégios insuficientes') }
    $inv = $Pre.Inventario; $est = $inv.Estado
    if (-not $inv.ConsultaRealizada) { return (& $parar 'BLOQUEADO' 'EstadoDesconhecido' ('estado não verificável: {0}' -f (@($inv.Falhas) -join '; '))) }
    if ($est.Conforme) { return (& $parar 'CONCLUÍDO' 'JaAtualizado' 'idempotente: UEFICA2023Status=Updated, sem erro' $true) }
    if ($Pre.SecureBoot.Resultado -ne 'Ativo') { return (& $parar 'BLOQUEADO' 'SecureBootInativo' "pré-requisito: Secure Boot $($Pre.SecureBoot.Resultado)") }
    if ($inv.TarefaExiste -ne $true) { return (& $parar 'BLOQUEADO' 'SemMecanismo' 'tarefa \Microsoft\Windows\PI\Secure-Boot-Update inexistente (atualizações do Windows pendentes)') }
    if ($est.GerenciadoPorPolitica) { return (& $parar 'NÃO APLICÁVEL' $est.Resultado 'gerenciado por política corporativa (AvailableUpdatesPolicy)') }
    switch ($est.Resultado) {
        'BloqueadoFirmware'     { return (& $parar 'BLOQUEADO' $est.Resultado ("firmware bloqueou (evento {0})" -f $est.UltimoEvento)) }
        'KEKOEMAusente'         { return (& $parar 'BLOQUEADO' $est.Resultado 'KEK do fabricante ausente (1803) — requer firmware do OEM') }
        'BloqueadoBitLocker'    { return (& $parar 'BLOQUEADO' $est.Resultado 'BitLocker impediu a atualização (1032); a ferramenta não suspende a proteção') }
        'BloqueadoPreRequisito' { return (& $parar 'BLOQUEADO' $est.Resultado ("pré-requisito de certificado ausente (evento {0})" -f $est.UltimoEvento)) }
        'PendenteReinicio'      { return (& $parar 'PENDENTE REINICIALIZAÇÃO' $est.Resultado 'aguardando reinício (0x4100/1800); nada reativado') }
        'EmAndamento'           { return (& $parar 'PARCIAL' $est.Resultado 'em andamento; não reativado') }
        'Erro'                  { return (& $parar 'FALHOU' $est.Resultado ("UEFICA2023Error={0}" -f $est.Erro)) }
        'Indeterminado'         { return (& $parar 'BLOQUEADO' 'EstadoDesconhecido' ("UEFICA2023Status inesperado: '{0}'" -f $est.Status)) }
    }
    if ($est.Resultado -notin @('NaoIniciado', 'MigracaoIncompleta')) { return (& $parar 'BLOQUEADO' 'EstadoDesconhecido' ("estado não previsto: {0}" -f $est.Resultado)) }
    $bl = $Pre.BitLocker
    if (-not $bl.Verificado) { return (& $parar 'BLOQUEADO' 'BitLockerIndeterminado' $bl.Motivo) }
    if ($bl.Protegido -and -not $bl.TemRecuperacao) { return (& $parar 'BLOQUEADO' 'BitLockerSemRecuperacao' 'BitLocker ativo sem protetor de recuperação') }
    if ($bl.Protegido) {
        if (-not $RecuperacaoConfirmada) {
            return [pscustomobject]@{ Acao = 'ConfirmarRecuperacao'; Status = 'BLOQUEADO'; Resultado = 'RecuperacaoNaoConfirmada'
                                      Motivo = 'BitLocker ativo: custódia externa da senha de recuperação não confirmada'; Realizado = $false }
        }
        $atuais = @($bl.IdsRecuperacao | Sort-Object); $conf = @($IdsConfirmados | Sort-Object)
        if ($conf.Count -gt 0 -and (($atuais -join ',') -ne ($conf -join ','))) {
            return (& $parar 'BLOQUEADO' 'ProtetoresAlterados' 'protetores de recuperação mudaram desde a confirmação')
        }
    }
    return [pscustomobject]@{ Acao = 'Solicitar'; Status = $null; Resultado = $est.Resultado; Motivo = 'pré-condições atendidas'; Realizado = $false }
}

function Confirm-RecuperacaoBitLocker {
    <#
      7.4.0 — a ferramenta não consegue provar que a senha de recuperação está
      guardada FORA da máquina. Interativo: o operador confirma digitando
      RECUPERACAO após ver os prefixos dos IDs. Corporativo: só com
      AtestarRecuperacaoBitLockerExterna=true. Sem isso, nada é solicitado.
    #>
    param($BitLocker)
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        if ($Script:Config.AtestarRecuperacaoBitLockerExterna) { Write-Log 'Custódia externa da recuperação BitLocker ATESTADA pela configuração (AtestarRecuperacaoBitLockerExterna=true).' 'INFO'; return $true }
        Write-Log 'Corporativo sem atestação de custódia da recuperação BitLocker (AtestarRecuperacaoBitLockerExterna=false) — atualização não solicitada.' 'SKIP'
        return $false
    }
    if ($Silencioso -or $NaoPausar) { Write-Log 'Sem operador presente para confirmar a custódia da recuperação BitLocker — atualização não solicitada.' 'SKIP'; return $false }
    Write-Host ''
    Write-Host '  BitLocker ATIVO no volume do Windows. A atualização do boot manager pode exigir a' -ForegroundColor Yellow
    Write-Host '  senha de recuperação no próximo reinício. Confirme que ela está guardada FORA' -ForegroundColor Yellow
    Write-Host '  deste computador (AD, Entra ID, conta Microsoft ou cofre da organização).' -ForegroundColor Yellow
    Write-Host ('  ID(s) da chave de recuperação (8 primeiros dígitos): {0}' -f (@($BitLocker.IdsRecuperacao) -join ', ')) -ForegroundColor Yellow
    if ((Read-Host '  Digite RECUPERACAO para confirmar (ENTER cancela)') -cne 'RECUPERACAO') {
        Write-Log 'Operador não confirmou a custódia da recuperação BitLocker — atualização não solicitada.' 'OK'
        return $false
    }
    Write-Log ('Operador confirmou a custódia externa da recuperação BitLocker (IDs {0}).' -f (@($BitLocker.IdsRecuperacao) -join ', ')) 'INFO'
    return $true
}

function Invoke-AtualizacaoCertificadosUEFI {
    <#
      Módulo SEPARADO e OPT-IN de atualização dos certificados UEFI/Secure Boot
      pelo mecanismo oficial (support.microsoft.com, "Registry key updates for
      Secure Boot... IT-managed updates"): AvailableUpdates=0x5944 + tarefa
      \Microsoft\Windows\PI\Secure-Boot-Update.
      7.4.0:
        - padrão DESLIGADO (PermitirAtualizacaoCertificadosUEFI=false);
        - decisão pura (Get-DecisaoAtualizacaoUEFI) sobre TODAS as pré-condições;
          estado desconhecido é recusado;
        - BitLocker ativo exige confirmação/atestação de custódia da recuperação;
        - DENTRO do mutex, imediatamente antes da escrita, as pré-condições são
          recoletadas e decididas de novo (política, Secure Boot, tarefa,
          BitLocker, estado) e AvailableUpdates/AvailableUpdatesPolicy relidos.
      Mantido: idempotente, não reativa atualização em andamento, não toca
      AvailableUpdatesPolicy, nunca limpa TPM, desliga Secure Boot, suspende
      BitLocker, atualiza firmware nem reinicia. "Solicitação aceita" não é
      "atualizado": a confirmação vem de UEFICA2023Status/eventos.
    #>
    param([string]$Origem = 'Menu')

    Write-Titulo 'ATUALIZAÇÃO DOS CERTIFICADOS UEFI / SECURE BOOT'
    $nome = 'Certificados UEFI (atualização)'
    Write-Log 'Procedimento oficial: AvailableUpdates=0x5944 + tarefa Secure-Boot-Update (support.microsoft.com, IT-managed updates; consultado em 25/09/2026).' 'INFO'
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo 'auditoria' -Realizado $false; return }

    $evidDe = { param($P) $e = $P.Inventario.Estado; @("UEFICA2023Status=$($e.Status)", "AvailableUpdates=$($e.AvailableUpdates)",
                                                       ("eventos (cronológico): {0}" -f (@($P.Inventario.EventosDetalhe | ForEach-Object { "$($_.Id)@$($_.TimeCreatedUtc)" }) -join ',')),
                                                       ("BitLocker: {0}" -f $P.BitLocker.Codigo)) }
    $pre = Get-PreCondicoesUEFI
    $dec = Get-DecisaoAtualizacaoUEFI -Pre $pre
    $confirmada = $false; $ids = @()
    if ($dec.Acao -eq 'ConfirmarRecuperacao') {
        if ($Script:Estado.Simulacao) {
            Write-Log ('[SIMULAÇÃO] Exigiria confirmação/atestação da custódia da recuperação BitLocker (IDs {0}).' -f (@($pre.BitLocker.IdsRecuperacao) -join ', ')) 'SIM'
            $confirmada = $true
        } else { $confirmada = Confirm-RecuperacaoBitLocker -BitLocker $pre.BitLocker }
        $ids = @($pre.BitLocker.IdsRecuperacao)
        $dec = Get-DecisaoAtualizacaoUEFI -Pre $pre -RecuperacaoConfirmada $confirmada -IdsConfirmados $ids
    }
    if ($dec.Acao -ne 'Solicitar') {
        Write-Log ('Atualização UEFI não solicitada: {0}' -f $dec.Motivo) $(if ($dec.Status -eq 'CONCLUÍDO') { 'OK' } elseif ($dec.Status -eq 'FALHOU') { 'ERRO' } else { 'AVISO' })
        Set-StatusModulo $nome $dec.Status -Motivo $dec.Motivo -Resultado $dec.Resultado -Realizado $dec.Realizado -Evidencias (& $evidDe $pre); return
    }
    if ($pre.BitLocker.Protegido) { Write-Log 'BitLocker ativo com recuperação confirmada — mantenha a senha de recuperação acessível antes de reiniciar.' 'AVISO' }

    if ($Script:Estado.Simulacao) {
        Write-Log ('[SIMULAÇÃO] Seria definido AvailableUpdates=0x{0:X} e iniciada a tarefa {1}{2}.' -f $Script:SecureBootAtualizarTodos, $Script:SecureBootTarefaCaminho, $Script:SecureBootTarefaNome) 'SIM'
        Set-StatusModulo $nome 'SIMULADO' -Motivo 'simulação' -Realizado $false -Evidencias (& $evidDe $pre); return
    }
    if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'outra instância em execução' -Realizado $false; return }

    $inicio = Get-Date; $sw = [Diagnostics.Stopwatch]::StartNew()
    $registrouNestaExecucao = $false
    try {
        # ---- revalidação COMPLETA dentro do mutex, imediatamente antes da escrita ----
        $pre2 = Get-PreCondicoesUEFI
        $dec2 = Get-DecisaoAtualizacaoUEFI -Pre $pre2 -RecuperacaoConfirmada $confirmada -IdsConfirmados $ids
        if ($dec2.Acao -ne 'Solicitar') {
            Write-Log ('Revalidação dentro do mutex recusou a solicitação: {0}' -f $dec2.Motivo) 'AVISO'
            $st2 = if ($dec2.Acao -eq 'ConfirmarRecuperacao') { 'BLOQUEADO' } else { $dec2.Status }
            Set-StatusModulo $nome $st2 -Motivo ("revalidação: {0}" -f $dec2.Motivo) -Resultado $dec2.Resultado -Realizado $dec2.Realizado -Evidencias (& $evidDe $pre2); return
        }
        $atual = Get-ItemProperty -LiteralPath $Script:SecureBootChave -ErrorAction Stop
        $auAtual  = if ($atual.PSObject.Properties.Name -contains 'AvailableUpdates') { [int64]$atual.AvailableUpdates } else { 0 }
        $polAtual = if ($atual.PSObject.Properties.Name -contains 'AvailableUpdatesPolicy') { [int64]$atual.AvailableUpdatesPolicy } else { 0 }
        if ($polAtual -ne 0) {
            Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo 'política corporativa detectada na leitura final (AvailableUpdatesPolicy)' -Realizado $false -Evidencias (& $evidDe $pre2); return
        }
        if ($auAtual -ne 0) {
            Write-Log ('AvailableUpdates já é 0x{0:X} — atualização em andamento, não reativada.' -f $auAtual) 'INFO'
            Set-StatusModulo $nome 'PARCIAL' -Motivo 'em andamento (detectado na revalidação)' -Realizado $false -Evidencias (& $evidDe $pre2); return
        }
        # rc2 — a partir daqui o estado UEFI pode mudar: o painel deixa de
        # exibir a consulta anterior como atual e pede confirmação pela opção 7
        # (solicitação registrada NÃO é atualização concluída).
        $Script:Estado.SolicitacaoUEFI = [pscustomobject]@{ TentadaEmUtc = [DateTime]::UtcNow; TentadaEmSeg = (Get-SegundosMonotonicos); Registrada = $false; Resultado = $null }
        Set-ItemProperty -LiteralPath $Script:SecureBootChave -Name 'AvailableUpdates' -Value $Script:SecureBootAtualizarTodos -Type DWord -ErrorAction Stop
        $Script:Estado.SolicitacaoUEFI.Registrada = $true; $registrouNestaExecucao = $true
        Write-Log ('Solicitação registrada: AvailableUpdates=0x{0:X}.' -f $Script:SecureBootAtualizarTodos) 'OK'
        try { Start-ScheduledTask -TaskPath $Script:SecureBootTarefaCaminho -TaskName $Script:SecureBootTarefaNome -ErrorAction Stop; Write-Log 'Tarefa Secure-Boot-Update iniciada.' 'INFO' }
        catch { Write-Log ('Não foi possível iniciar a tarefa agora ({0}); ela roda a cada 12h.' -f (Get-ErroDescricao $_)) 'AVISO' }

        # Correlação persistida (NUNCA prova de atualização), em pasta controlada.
        try {
            $dir = Initialize-PastaProgramData -Subpasta 'Estado'
            if ($dir) {
                ([ordered]@{ RunId = $Script:Estado.RunId; SolicitadoEm = (Get-Date).ToString('o'); Valor = ('0x{0:X}' -f $Script:SecureBootAtualizarTodos) } |
                    ConvertTo-Json) | Set-Content -LiteralPath (Join-Path $dir 'certificados-uefi.json') -Encoding UTF8 -ErrorAction Stop
            }
        } catch { }

        # Acompanhamento curto: a confirmação real pode exigir reinício.
        $depois = $null
        for ($i = 0; $i -lt 12; $i++) {
            Start-Sleep -Seconds 5
            $depois = Get-InventarioCertificadosUEFI
            if ($depois.Estado.Resultado -ne 'NaoIniciado') { break }
        }
        $r = if ($depois -and $depois.ConsultaRealizada) { $depois.Estado.Resultado } else { 'Indeterminado' }
        $Script:Estado.SolicitacaoUEFI.Resultado = $r
        $ev2 = if ($depois) { & $evidDe ([pscustomobject]@{ Inventario = $depois; BitLocker = $pre2.BitLocker }) } else { @('acompanhamento sem dados') }
        switch ($r) {
            'Atualizado'       { Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Resultado $r -Motivo 'confirmado por UEFICA2023Status' -Evidencias $ev2 -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
            'PendenteReinicio' { Write-Log 'Solicitação aceita; REINICIALIZAÇÃO necessária para concluir. A máquina NÃO será reiniciada pela ferramenta.' 'AVISO'
                                 Set-StatusModulo $nome 'PENDENTE REINICIALIZAÇÃO' -Realizado $false -Resultado $r -Motivo 'solicitação aceita; aguardando reinício' -Evidencias $ev2 -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
            'Erro'             { Set-StatusModulo $nome 'FALHOU' -Realizado $false -Resultado $r -Motivo "erro $($depois.Estado.Erro)" -Evidencias $ev2 -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
            default            { Set-StatusModulo $nome 'PARCIAL' -Realizado $false -Resultado $r -Motivo 'solicitação registrada; processamento em andamento ou estado não confirmado' -Evidencias $ev2 -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
        }
    } catch {
        Write-Log ('Falha ao solicitar a atualização: {0}' -f (Get-ErroDescricao $_)) 'ERRO'
        # rc2 — se a escrita já tinha sido feita, o motivo diz isso (o status
        # FALHOU e o código de saída da rc1 foram mantidos).
        $motivoFalha = if ($registrouNestaExecucao) { 'solicitação REGISTRADA, mas o acompanhamento falhou — confirme o estado com uma nova consulta (opção 7)' } else { 'falha ao registrar a solicitação' }
        Set-StatusModulo $nome 'FALHOU' -Motivo $motivoFalha -Realizado $false -Tentado $true -Evidencias (& $evidDe $pre)
    }
}

# =============================================================================
#  SEÇÃO 12 — DATA E HORA
# =============================================================================

function Get-FonteHoraAtual {
    <# Fonte de tempo atual segundo o W32Time (w32tm /query /source). #>
    $r = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/query', '/source')
    if ($r.ErroInicializacao) { return $null }
    return "$($r.Saida)".Trim()
}

function Test-FonteHoraDeRede {
    <#
      A fonte indica sincronização externa? "Local CMOS Clock" e
      "Free-running System Clock" (e equivalentes localizados) significam que a
      máquina NÃO está sincronizando. O provedor de integração de VM (Hyper-V)
      conta como fonte válida (relógio do host).
    #>
    param([string]$Fonte)
    # 7.4.0 — identificação POSITIVA, independente de idioma: é externa quando
    # a fonte é um host/IP (com ou sem ",0xN") ou o provedor de integração de
    # VM. Antes, a lista negativa ("CMOS", "Free-running", "Execução Livre")
    # falhava com texto localizado corrompido ("Execu��o Livre") e aceitava
    # qualquer frase desconhecida como fonte de rede.
    if ([string]::IsNullOrWhiteSpace($Fonte)) { return $false }
    $f = $Fonte.Trim()
    if ($f -match '^VM IC Time Synchronization Provider$') { return $true }
    if ($f -match '\s') { return $false }                        # frases (CMOS, execução livre, erros)
    if ($f -match '0x8007[0-9A-Fa-f]{4}') { return $false }
    $h = ($f -replace ',0x[0-9A-Fa-f]{1,8}$', '')
    if ($h -match '^\d{1,3}(\.\d{1,3}){3}$') { return $true }    # IPv4
    if ($h -match '^\[?[0-9A-Fa-f:]+\]?$' -and $h -match ':') { return $true }   # IPv6
    return ($h -match '^[A-Za-z0-9]([A-Za-z0-9\-]{0,62})(\.[A-Za-z0-9]([A-Za-z0-9\-]{0,62}))*$')
}

function Get-DecisaoSincronizacaoHora {
    <#
      Função PURA de decisão (testável): Realizado só com resync bem-sucedido E
      fonte posterior de rede. Retorno 0 com fonte local => PARCIAL.
    #>
    param([object]$CodigoResync, [string]$FonteDepois, [string]$ErroInicializacao)
    if ($ErroInicializacao) { return [pscustomobject]@{ Realizado = $false; Status = 'FALHOU'; Motivo = "w32tm não pôde ser iniciado: $ErroInicializacao" } }
    # Contrato mantido desde a 7.2.2: resync com retorno não zero => PARCIAL
    # (a execução segue; o resultado global fica SUCESSO PARCIAL / código 4).
    if ($CodigoResync -ne 0) { return [pscustomobject]@{ Realizado = $false; Status = 'PARCIAL'; Motivo = "w32tm /resync retornou $CodigoResync" } }
    if (-not (Test-FonteHoraDeRede -Fonte $FonteDepois)) {
        return [pscustomobject]@{ Realizado = $false; Status = 'PARCIAL'; Motivo = ("resync retornou 0, mas a fonte posterior não é externa ('{0}')" -f $FonteDepois) }
    }
    return [pscustomobject]@{ Realizado = $true; Status = 'CONCLUÍDO'; Motivo = "sincronizado com '$FonteDepois'" }
}

function Test-HoraGerenciadaPorPolitica {
    <#
      W32Time configurado por GPO/MDM: peers nunca são sobrescritos pela ferramenta.
      7.4.0 — falha ao LER a política não é "sem política": é tratada como
      gerenciada (peers preservados). Antes o erro era engolido e virava $false.
    #>
    foreach ($k in @('HKLM:\SOFTWARE\Policies\Microsoft\W32Time\Parameters', 'HKLM:\SOFTWARE\Policies\Microsoft\W32Time\TimeProviders\NtpClient')) {
        try {
            if (Test-Path -LiteralPath $k -ErrorAction Stop) {
                $p = Get-ItemProperty -LiteralPath $k -ErrorAction Stop
                if ($p.PSObject.Properties.Name -contains 'NtpServer' -or $p.PSObject.Properties.Name -contains 'Type' -or $p.PSObject.Properties.Name -contains 'Enabled') { return $true }
            }
        } catch {
            Write-Log ("Política do W32Time não verificável ({0}: {1}) — tratada como gerenciada; peers preservados." -f $k, (Get-ErroDescricao $_)) 'AVISO'
            return $true
        }
    }
    return $false
}

function Sync-SystemTime {
    <#
      7.3.0 — SINCRONIZAR é separado de RECONFIGURAR:
        - por padrão apenas sincroniza, preservando peers, GPO e hierarquia de
          domínio; peers só mudam com ReconfigurarPeersNTP=true e sem GPO;
        - sintaxe documentada: w32tm /resync /rediscover (o /force usado antes
          não consta da documentação oficial consultada);
        - Realizado exige resync 0 E fonte posterior externa;
        - flag por RunId: não repete no mesmo processo, exceto -ForcarNovaTentativa;
        - duração por Stopwatch (o relógio pode mudar no meio da operação);
        - nunca altera fuso horário nem vira fonte confiável sem as regras.
    #>
    param([string]$Origem = 'Menu', [switch]$ForcarNovaTentativa)

    Write-Titulo 'SINCRONIZAÇÃO DE DATA E HORA'
    $h = $Script:Estado.Hora
    if ($h -and $h.RunId -eq $Script:Estado.RunId -and $h.Realizado -and -not $ForcarNovaTentativa) {
        Write-Log ('Hora já sincronizada nesta execução (RunId {0}) às {1} — etapa não repetida.' -f $h.RunId, $h.Fim) 'INFO'
        return
    }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $inicio = Get-Date
    $registro = [ordered]@{ RunId = $Script:Estado.RunId; Origem = $Origem; Tentado = $false; Realizado = $false; Simulado = $false; ValidadoUtc = $null
                            FonteAntes = $null; FonteDepois = $null; CodigoResync = $null; Alteracoes = @()
                            Inicio = $inicio.ToString('o'); Fim = $null; DuracaoSegundos = 0
                            Tentativas = $(if ($h -and $h.RunId -eq $Script:Estado.RunId) { [int]$h.Tentativas + 1 } else { 1 }) }

    $fonteAntes = Get-FonteHoraAtual
    $registro.FonteAntes = $fonteAntes
    Write-Log ('Fonte de tempo atual: {0}' -f $(if ($fonteAntes) { $fonteAntes } else { 'indisponível' })) 'INFO'

    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') {
        Write-Log 'Modo Auditoria: nenhuma alteração em serviços, peers ou relógio.' 'SKIP'
        Set-StatusModulo 'Data/hora' 'NÃO APLICÁVEL' -Motivo 'auditoria: somente leitura da fonte' -Realizado $false -Evidencias @("fonte: $fonteAntes")
        return
    }
    if (-not $Script:Ambiente.Administrador) {
        Write-Log 'Sincronização exige elevação — NÃO realizada.' 'SKIP'
        Set-StatusModulo 'Data/hora' 'BLOQUEADO' -Motivo 'privilégios insuficientes' -Realizado $false
        $registro.Fim = (Get-Date).ToString('o'); $Script:Estado.Hora = [pscustomobject]$registro
        return
    }

    $gerenciadoPolitica = Test-HoraGerenciadaPorPolitica
    $emDominio = [bool]$Script:Ambiente.PartOfDomain
    $reconfigurar = [bool]$Script:Config.ReconfigurarPeersNTP -and -not $gerenciadoPolitica -and ((-not $emDominio) -or [bool]$Script:Config.ConfigurarNTPEmDominio)
    $reliable = [bool]$Script:Config.MarcarComoFonteConfiavel -and ($Script:Ambiente.PapelMaquina -ge 4)

    if ($gerenciadoPolitica) { Write-Log 'W32Time configurado por política (GPO/MDM): peers preservados.' 'INFO' }
    elseif (-not $Script:Config.ReconfigurarPeersNTP) { Write-Log 'ReconfigurarPeersNTP=false: configuração efetiva de peers preservada; apenas sincronização.' 'INFO' }
    if ($Script:Config.MarcarComoFonteConfiavel -and -not $reliable) {
        Write-Log ("RECUSADO: /reliable:YES não faz sentido em '{0}'." -f $Script:Ambiente.PapelMaquinaTexto) 'AVISO'
    }

    if ($Script:Estado.Simulacao) {
        Write-Log '[SIMULAÇÃO] Seria verificado o serviço w32time (sem alterar tipo de inicialização salvo se desabilitado).' 'SIM'
        if ($reconfigurar) { Write-Log ("[SIMULAÇÃO] Peers seriam definidos: {0}" -f $Script:Config.ServidoresNTP) 'SIM' }
        if ($reliable) { Write-Log '[SIMULAÇÃO] /reliable:YES seria aplicado (controlador de domínio).' 'SIM' }
        Write-Log '[SIMULAÇÃO] Seria executado: w32tm /resync /rediscover' 'SIM'
        $registro.Simulado = $true; $registro.Fim = (Get-Date).ToString('o'); $registro.DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        $Script:Estado.Hora = [pscustomobject]$registro   # Simulado não impede execução real posterior
        Set-StatusModulo 'Data/hora' 'SIMULADO' -Motivo 'simulação' -Realizado $false
        return
    }

    $registro.Tentado = $true
    $alterouConfig = $false

    # Serviço: só muda o tipo de inicialização se estiver DESABILITADO.
    try {
        $svc = Get-Service -Name w32time -ErrorAction Stop
        $tipo = $null
        try { $tipo = (Get-CimInstance -ClassName Win32_Service -Filter "Name='w32time'" -ErrorAction Stop).StartMode } catch { }
        if ($tipo -eq 'Disabled') {
            $r = Invoke-NativeCommand -Arquivo 'sc.exe' -Argumentos @('config', 'w32time', 'start=', 'demand')
            if ($r.Sucesso) { $registro.Alteracoes += 'w32time: Disabled -> Manual'; Write-Log 'ALTERAÇÃO: w32time estava DESABILITADO; passou para inicialização manual.' 'AVISO' }
            else { Write-Log ('Falha ao habilitar o w32time (código {0}).' -f $r.Codigo) 'ERRO' }
        }
        if ($svc.Status -ne 'Running') {
            Start-Service -Name w32time -ErrorAction Stop
            $registro.Alteracoes += 'w32time iniciado'
            Write-Log 'Serviço w32time iniciado.' 'OK'
        }
    } catch {
        Write-Log ('Não foi possível preparar o w32time: {0}' -f (Get-ErroDescricao $_)) 'ERRO'
        $registro.Fim = (Get-Date).ToString('o'); $registro.DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        $Script:Estado.Hora = [pscustomobject]$registro
        Set-StatusModulo 'Data/hora' 'FALHOU' -Motivo 'serviço w32time indisponível' -Realizado $false -Tentado $true -DuracaoSegundos $sw.Elapsed.TotalSeconds
        return
    }

    if ($reconfigurar) {
        $r = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/config', "/manualpeerlist:$($Script:Config.ServidoresNTP)", '/syncfromflags:manual', '/update')
        if ($r.Sucesso) { $alterouConfig = $true; $registro.Alteracoes += "peers: $($Script:Config.ServidoresNTP)"; Write-Log ("ALTERAÇÃO: peers NTP definidos como '{0}'." -f $Script:Config.ServidoresNTP) 'OK' }
        else { Write-Log ('Falha ao configurar peers (código {0}): {1}' -f $r.Codigo, $r.Saida) 'ERRO' }
    }
    if ($reliable) {
        $r = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/config', '/reliable:YES', '/update')
        if ($r.Sucesso) { $alterouConfig = $true; $registro.Alteracoes += '/reliable:YES'; Write-Log 'ALTERAÇÃO: /reliable:YES aplicado.' 'OK' }
        else { Write-Log ('Falha ao aplicar /reliable:YES (código {0}).' -f $r.Codigo) 'ERRO' }
    }
    if ($alterouConfig) {
        try { Restart-Service -Name w32time -Force -ErrorAction Stop; Write-Log 'w32time reiniciado para aplicar a configuração.' 'INFO' }
        catch { Write-Log ('Falha ao reiniciar o w32time após alterar a configuração: {0}' -f (Get-ErroDescricao $_)) 'ERRO' }
    }

    $rs = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/resync', '/rediscover')
    $registro.CodigoResync = $rs.Codigo
    $fonteDepois = Get-FonteHoraAtual
    $registro.FonteDepois = $fonteDepois

    $dec = Get-DecisaoSincronizacaoHora -CodigoResync $rs.Codigo -FonteDepois $fonteDepois -ErroInicializacao $rs.ErroInicializacao
    $registro.Realizado = $dec.Realizado
    # 7.4.0 — momento MONOTÔNICO da sincronização: base da validade da evidência.
    $registro.ConcluidoEmSeg = Get-SegundosMonotonicos
    # rc3 — UTC VALIDADO pela sincronização, lido junto com o instante monotônico:
    # os dois formam a prova usada como âncora (Get-AvaliacaoAncoraTemporal).
    # Sem sincronização realizada, não há UTC validado.
    $registro.ValidadoUtc = $(if ($dec.Realizado) { Get-RelogioParedeUtc } else { $null })
    $sw.Stop()
    $registro.Fim = (Get-Date).ToString('o'); $registro.DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
    $Script:Estado.Hora = [pscustomobject]$registro

    Write-Log ('Resultado: {0} — {1}' -f $dec.Status, $dec.Motivo) $(if ($dec.Realizado) { 'OK' } else { 'AVISO' })
    Write-Log ('Fonte depois: {0}' -f $(if ($fonteDepois) { $fonteDepois } else { 'INDISPONÍVEL' })) $(if ($fonteDepois) { 'INFO' } else { 'AVISO' })
    Set-StatusModulo 'Data/hora' $dec.Status -Motivo $dec.Motivo -Realizado $dec.Realizado -Tentado $true -CodigoNativo $rs.Codigo `
        -Evidencias @("fonte antes: $fonteAntes", "fonte depois: $fonteDepois", ("alterações: {0}" -f (($registro.Alteracoes) -join '; '))) `
        -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $registro.DuracaoSegundos

    if (-not $Silencioso) {
        $agora = Get-Date
        Write-Host ''
        Write-Host ("   Data ..: {0}" -f $agora.ToString('dd/MM/yyyy')) -ForegroundColor $(if ($dec.Realizado) { 'Green' } else { 'Yellow' })
        Write-Host ("   Hora ..: {0}" -f $agora.ToString('HH:mm:ss')) -ForegroundColor $(if ($dec.Realizado) { 'Green' } else { 'Yellow' })
        Write-Host ("   Fonte .: {0}" -f $(if ($fonteDepois) { $fonteDepois } else { 'indisponível' })) -ForegroundColor $(if ($dec.Realizado) { 'Green' } else { 'Yellow' })
    }
}

function Get-DecisaoReferenciaTemporal {
    <#
      Função PURA (7.4.0): o relógio pode sustentar uma exclusão POR IDADE?
      Só há evidência válida quando, dentro da janela de validade (medida em
      tempo monotônico):
        (a) houve sincronização REALIZADA nesta execução (resync 0 e fonte
            posterior externa), ou
        (b) o desvio foi MEDIDO contra um servidor de tempo e |desvio| <= limite.
      "Fonte de rede configurada" NÃO é evidência (era aceita pela 7.3.0).
      Bloqueia sempre: ano anterior ao mínimo, perfil com uso no futuro,
      desvio medido acima do limite, evidência expirada.
      Limites padrão (configuráveis e documentados): desvio 300 s (tolerância
      padrão do Kerberos); validade 60 min.
    #>
    param(
        [datetime]$AgoraUtc,
        [int]$AnoMinimo = 2026,
        [int]$PerfisFuturos = 0,
        [bool]$SincRealizada = $false,
        [object]$SincIdadeSeg = $null,
        [object]$DesvioSeg = $null,
        [object]$DesvioIdadeSeg = $null,
        [string]$Servidor = '',
        [int]$LimiteDesvioSeg = 300,
        [int]$ValidadeSeg = 3600
    )
    $saida = { param($Ok, $Cod, $Mot, $Ev = $null, $Rest = 0) [pscustomobject]@{ Confiavel = [bool]$Ok; Codigo = $Cod; Motivo = $Mot; Evidencia = $Ev; RestanteSeg = [double]$Rest } }
    if ($AgoraUtc.Year -lt $AnoMinimo) { return (& $saida $false 'ATRASADO' ('ano {0} anterior a {1} — relógio atrasado' -f $AgoraUtc.Year, $AnoMinimo)) }
    if ($PerfisFuturos -gt 0) { return (& $saida $false 'ATRASADO' ('{0} perfil(is) com último uso no futuro — relógio possivelmente atrasado' -f $PerfisFuturos)) }
    if ($null -ne $DesvioSeg -and $null -ne $DesvioIdadeSeg -and [double]$DesvioIdadeSeg -le $ValidadeSeg) {
        $abs = [Math]::Abs([double]$DesvioSeg)
        if ($abs -gt $LimiteDesvioSeg) {
            return (& $saida $false 'DESVIO' ('desvio medido de {0:N1} s em relação a {1} excede o limite de {2} s' -f [double]$DesvioSeg, $Servidor, $LimiteDesvioSeg))
        }
        return (& $saida $true 'MEDIDO' ('desvio medido de {0:N3} s em relação a {1} (limite {2} s)' -f [double]$DesvioSeg, $Servidor, $LimiteDesvioSeg) 'Desvio' ($ValidadeSeg - [double]$DesvioIdadeSeg))
    }
    if ($SincRealizada -and $null -ne $SincIdadeSeg -and [double]$SincIdadeSeg -le $ValidadeSeg) {
        return (& $saida $true 'SINCRONIZADO' 'sincronização realizada nesta execução' 'Sincronizacao' ($ValidadeSeg - [double]$SincIdadeSeg))
    }
    if ($SincRealizada -or $null -ne $DesvioSeg) { return (& $saida $false 'EXPIRADA' ('evidência temporal mais antiga que {0} min' -f [int]($ValidadeSeg / 60))) }
    return (& $saida $false 'SEM_PROVA' 'sem sincronização realizada nem desvio medido — fonte configurada não comprova o horário')
}

function Measure-DesvioRelogio {
    <#
      Efeito de REDE, somente leitura (7.4.0): mede o desvio do relógio local
      com "w32tm /stripchart /dataonly" (não altera o relógio nem o W32Time).
      Servidores: a fonte atual, se for de rede, e depois os de ServidoresNTP.
      rc4 — cada amostra é uma chamada própria (/samples:1), VINCULADA ao
      relógio de parede e ao monotônico lidos imediatamente antes e depois
      dela (AmostrasDetalhe). A medição só descreve o relógio; quem decide se
      ela vale como evidência é Get-AvaliacaoMedicaoDesvio (continuidade,
      concordância das amostras, limite).
      Retorna Medido, DesvioSegundos (mediana), Servidor, Amostras (quantidade),
      AmostrasDetalhe, Erro.
    #>
    $servidores = @()
    $fonte = Get-FonteHoraAtual
    if (Test-FonteHoraDeRede -Fonte $fonte) { $servidores += ($fonte.Trim() -replace ',0x[0-9A-Fa-f]{1,8}$', '') }
    foreach ($p in (@("$($Script:Config.ServidoresNTP)" -split '\s+') | Where-Object { $_ })) { $servidores += ($p -replace ',0x[0-9A-Fa-f]{1,8}$', '') }
    $servidores = @($servidores | Where-Object { $_ -and $_ -notmatch 'VM IC' } | Select-Object -Unique)
    $minimo = [Math]::Max(1, [int]$Script:MinimoAmostrasDesvio)
    $erros = @()
    foreach ($s in $servidores) {
        $det = @()
        for ($k = 1; $k -le 3; $k++) {
            $pa = Get-RelogioParedeUtc; $ma = Get-SegundosMonotonicos
            $r = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/stripchart', "/computer:$s", '/dataonly', '/samples:1')
            $pd = Get-RelogioParedeUtc; $md = Get-SegundosMonotonicos
            if ($r.ErroInicializacao) { $erros += "$s`: $($r.ErroInicializacao)"; break }
            $v = $null
            foreach ($l in @($r.Linhas)) {
                if ("$l" -match '^\s*\d{1,2}:\d{2}:\d{2}\s*,\s*([+-]?\d+(?:[.,]\d+)?)s\s*$') {
                    $v = [double]::Parse(($Matches[1] -replace ',', '.'), [Globalization.CultureInfo]::InvariantCulture); break
                }
            }
            if ($null -eq $v) { $erros += "$s`: amostra $k sem valor válido (código $($r.Codigo))"; break }
            $det += [pscustomobject]@{ Indice = $k; DesvioSeg = $v; ParedeAntesUtc = $pa; MonoAntes = $ma; ParedeDepoisUtc = $pd; MonoDepois = $md }
        }
        if ($det.Count -ge $minimo) {
            $ord = @($det | ForEach-Object { $_.DesvioSeg } | Sort-Object)
            $mediana = $ord[[int][Math]::Floor(($ord.Count - 1) / 2)]
            return [pscustomobject]@{ Medido = $true; DesvioSegundos = $mediana; Servidor = $s; Amostras = $det.Count; AmostrasDetalhe = @($det)
                                      Erro = $(if ($erros) { $erros -join ' | ' } else { $null }) }
        }
        if ($det.Count) { $erros += "$s`: só $($det.Count) amostra(s)" }
    }
    return [pscustomobject]@{ Medido = $false; DesvioSegundos = $null; Servidor = $null; Amostras = 0; AmostrasDetalhe = @()
                              Erro = $(if ($erros) { $erros -join ' | ' } else { 'nenhum servidor de tempo disponível' }) }
}

function Get-AvaliacaoAncoraTemporal {
    <#
      Função PURA (rc3): a âncora armazenada ou a prova de sincronização desta
      execução ainda sustentam a referência temporal AGORA — sem medir nada?
      Candidatos, em ordem: (1) âncora armazenada; (2) prova de sincronização
      (Estado.Hora com RunId, Realizado, ConcluidoEmSeg e ValidadoUtc).
      Um candidato só é VIGENTE quando: é desta execução (RunId), o instante
      monotônico da prova não está no futuro, está dentro da validade e o
      relógio de parede está a no máximo LimiteDesvioSeg da referência
      validada (Utc + tempo monotônico decorrido desde a prova).
      Códigos: VIGENTE | SALTO | INCOERENTE | INCOMPLETA | EXPIRADA | RUNID | SEM_PROVA.
      Nunca cria referência a partir do relógio de parede.
    #>
    param($Ancora, $Hora, [string]$RunId, [datetime]$ParedeUtc, [double]$AgoraSeg, [int]$LimiteDesvioSeg = 300, [int]$ValidadeSeg = 3600)
    $avaliar = { param($C)
        if ("$($C.RunId)" -ne $RunId) { return [pscustomobject]@{ Codigo = 'RUNID'; Motivo = ('evidência de outra execução (RunId {0})' -f $C.RunId); ReferenciaUtc = $null; SaltoSeg = $null } }
        if ([double]$C.Seg -gt ($AgoraSeg + 1)) {
            return [pscustomobject]@{ Codigo = 'INCOERENTE'; Motivo = ('instante monotônico da evidência ({0:N1} s) posterior ao atual ({1:N1} s)' -f [double]$C.Seg, $AgoraSeg); ReferenciaUtc = $null; SaltoSeg = $null } }
        if ($null -eq $C.ValidoAteSeg -or $AgoraSeg -gt [double]$C.ValidoAteSeg) {
            return [pscustomobject]@{ Codigo = 'EXPIRADA'; Motivo = ('evidência ({0}) expirada' -f $C.Origem); ReferenciaUtc = $null; SaltoSeg = $null } }
        $ref = ([datetime]$C.Utc).AddSeconds($AgoraSeg - [double]$C.Seg)
        $salto = ($ParedeUtc - $ref).TotalSeconds
        if ([Math]::Abs($salto) -gt $LimiteDesvioSeg) {
            return [pscustomobject]@{ Codigo = 'SALTO'; ReferenciaUtc = $ref; SaltoSeg = $salto
                Motivo = ('relógio do sistema {0} {1:N0} s em relação à referência validada ({2:yyyy-MM-dd HH:mm:ss} UTC) — acima do limite de {3} s' -f $(if ($salto -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($salto), $ref, $LimiteDesvioSeg) } }
        return [pscustomobject]@{ Codigo = 'VIGENTE'; Motivo = ('referência validada ({0}) vigente; relógio do sistema a {1:N1} s' -f $C.Origem, $salto); ReferenciaUtc = $ref; SaltoSeg = $salto }
    }
    $campos = { param($O) if ($O -is [System.Collections.IDictionary]) { @($O.Keys) } else { @($O.PSObject.Properties.Name) } }
    $candidatos = @(); $problemas = @()
    if ($Ancora) {
        $cp = & $campos $Ancora
        if (@('Utc', 'Seg', 'RunId') | Where-Object { $cp -notcontains $_ -or $null -eq $Ancora.$_ }) {
            $problemas += [pscustomobject]@{ Codigo = 'INCOERENTE'; Motivo = 'âncora temporal incompleta (Utc, Seg e RunId são obrigatórios)'; ReferenciaUtc = $null; SaltoSeg = $null }
        } else {
            $candidatos += [pscustomobject]@{ Utc = [datetime]$Ancora.Utc; Seg = [double]$Ancora.Seg; Origem = "$($Ancora.Origem)"; RunId = "$($Ancora.RunId)"
                                              ValidoAteSeg = $(if ($cp -contains 'ValidoAteSeg') { $Ancora.ValidoAteSeg } else { $null })
                                              DesvioSeg = $(if ($cp -contains 'DesvioSeg') { $Ancora.DesvioSeg } else { $null }); Servidor = $(if ($cp -contains 'Servidor') { $Ancora.Servidor } else { $null }) }
        }
    }
    if ($Hora -and $Hora.Realizado -eq $true) {
        $ch = & $campos $Hora
        if (($ch -notcontains 'ValidadoUtc') -or ($null -eq $Hora.ValidadoUtc) -or ($ch -notcontains 'ConcluidoEmSeg') -or ($null -eq $Hora.ConcluidoEmSeg)) {
            $problemas += [pscustomobject]@{ Codigo = 'INCOMPLETA'; Motivo = 'prova de sincronização sem UTC validado ou sem instante monotônico'; ReferenciaUtc = $null; SaltoSeg = $null }
        } else {
            $candidatos += [pscustomobject]@{ Utc = [datetime]$Hora.ValidadoUtc; Seg = [double]$Hora.ConcluidoEmSeg; Origem = 'Sincronizacao'; RunId = "$($Hora.RunId)"
                                              ValidoAteSeg = [double]$Hora.ConcluidoEmSeg + $ValidadeSeg; DesvioSeg = $null; Servidor = "$($Hora.FonteDepois)" }
        }
    }
    foreach ($c in $candidatos) {
        $r = & $avaliar $c
        if ($r.Codigo -eq 'VIGENTE') {
            return [pscustomobject]@{ Utilizavel = $true; Codigo = 'VIGENTE'; Motivo = $r.Motivo; Ancora = $c; ReferenciaUtc = $r.ReferenciaUtc; SaltoSeg = $r.SaltoSeg }
        }
        $problemas += $r
    }
    if ($problemas.Count -eq 0) {
        return [pscustomobject]@{ Utilizavel = $false; Codigo = 'SEM_PROVA'; Motivo = 'nenhuma âncora nem prova de sincronização desta execução'; Ancora = $null; ReferenciaUtc = $null; SaltoSeg = $null }
    }
    foreach ($cod in 'SALTO', 'INCOERENTE', 'INCOMPLETA', 'EXPIRADA', 'RUNID') {
        $p = @($problemas | Where-Object { $_.Codigo -eq $cod })
        if ($p.Count) { return [pscustomobject]@{ Utilizavel = $false; Codigo = $cod; Motivo = $p[0].Motivo; Ancora = $null; ReferenciaUtc = $p[0].ReferenciaUtc; SaltoSeg = $p[0].SaltoSeg } }
    }
}

function Get-DescontinuidadeRelogio {
    <#
      PURA (rc4): entre duas leituras (relógio de PAREDE em UTC, relógio
      MONOTÔNICO em segundos), o relógio de parede avançou o mesmo que o
      monotônico, dentro de ToleranciaSeg? Devolve $null quando contínuo;
      senão Tipo 'SALTO' (SaltoSeg = avanço da parede - avanço do monotônico;
      positivo = adiantou) ou 'INCOERENTE' (o monotônico voltou).
    #>
    param([datetime]$ParedeA, [double]$MonoA, [datetime]$ParedeB, [double]$MonoB, [double]$ToleranciaSeg = 2.0)
    $dm = $MonoB - $MonoA
    if ($dm -lt -0.001) { return [pscustomobject]@{ Tipo = 'INCOERENTE'; SaltoSeg = $null; DeltaMonoSeg = $dm } }
    $salto = ($ParedeB - $ParedeA).TotalSeconds - $dm
    if ([Math]::Abs($salto) -gt $ToleranciaSeg) { return [pscustomobject]@{ Tipo = 'SALTO'; SaltoSeg = $salto; DeltaMonoSeg = $dm } }
    return $null
}

function Get-AvaliacaoMedicaoDesvio {
    <#
      PURA (rc4): a medição de desvio (Measure-DesvioRelogio) pode virar
      evidência temporal? Corrige a associação temporal da rc3, que ligava o
      desvio a uma leitura do relógio de parede feita DEPOIS da coleta, sem
      comprovar continuidade (um salto durante a coleta virava referência).
      Cadeia de leituras (parede UTC, monotônico): antes da coleta -> antes e
      depois de CADA amostra -> depois da coleta. Entre pontos consecutivos o
      relógio de parede precisa avançar o mesmo que o monotônico (tolerância
      ToleranciaSeg) e o monotônico nunca volta. Além disso: pelo menos
      MinAmostras amostras vinculadas, TODAS com |desvio| <= LimiteDesvioSeg e
      concordantes entre si (amplitude <= ToleranciaSeg) — amostras de antes de
      um salto não "salvam" a mediana. Só então a âncora é o ÚLTIMO ponto
      verificado (depois da coleta); quem cria a âncora ainda confere a
      continuidade até o instante da criação (Test-ReferenciaTemporal).
      O horário de retorno da medição nunca é usado como prova.
      Códigos: MEDIDO | SEM_MEDICAO | AMOSTRA_SEM_VINCULO | AMOSTRAS_INSUFICIENTES
               | SALTO_MEDICAO | INCOERENTE | DESVIO | AMOSTRAS_DIVERGENTES
    #>
    param($Medicao, [datetime]$ParedeAntesUtc, [double]$MonoAntes, [datetime]$ParedeDepoisUtc, [double]$MonoDepois,
          [int]$LimiteDesvioSeg = 300, [double]$ToleranciaSeg = 2.0, [int]$MinAmostras = 2)
    $servidor = if ($Medicao) { "$($Medicao.Servidor)" } else { '' }
    $saida = { param($Ok, $Cod, $Mot, $Desvio = $null, $N = 0)
        [pscustomobject]@{ Aceita = [bool]$Ok; Codigo = $Cod; Motivo = $Mot; DesvioSeg = $Desvio; Amostras = $N; Servidor = $servidor
                           AncoraUtc = $(if ($Ok) { $ParedeDepoisUtc } else { $null }); AncoraSeg = $(if ($Ok) { $MonoDepois } else { $null }) } }
    if (-not $Medicao -or $Medicao.Medido -ne $true) {
        return (& $saida $false 'SEM_MEDICAO' ('medição de desvio indisponível{0}' -f $(if ($Medicao -and $Medicao.Erro) { ': ' + $Medicao.Erro } else { '' })))
    }
    $ehNumero = { param($x) ($x -is [double]) -or ($x -is [int]) -or ($x -is [long]) -or ($x -is [decimal]) -or ($x -is [single]) }
    $temDetalhe = if ($Medicao -is [System.Collections.IDictionary]) { $Medicao.Contains('AmostrasDetalhe') } else { @($Medicao.PSObject.Properties.Name) -contains 'AmostrasDetalhe' }
    $det = @(); if ($temDetalhe) { $det = @($Medicao.AmostrasDetalhe | Where-Object { $null -ne $_ }) }
    foreach ($a in $det) {
        if (-not (& $ehNumero $a.DesvioSeg) -or -not ($a.ParedeAntesUtc -is [datetime]) -or -not ($a.ParedeDepoisUtc -is [datetime]) -or
            -not (& $ehNumero $a.MonoAntes) -or -not (& $ehNumero $a.MonoDepois)) {
            return (& $saida $false 'AMOSTRA_SEM_VINCULO' 'amostra de desvio sem o relógio de parede e o monotônico correspondentes — não comprova o horário')
        }
    }
    if ($det.Count -lt $MinAmostras) {
        return (& $saida $false 'AMOSTRAS_INSUFICIENTES' ('{0} amostra(s) de desvio vinculada(s) ao relógio; mínimo {1}' -f $det.Count, $MinAmostras) $null $det.Count)
    }
    $pontos = New-Object System.Collections.ArrayList
    [void]$pontos.Add([pscustomobject]@{ P = $ParedeAntesUtc; M = $MonoAntes; Rotulo = 'o início da coleta' })
    $i = 0
    foreach ($a in $det) {
        $i++
        [void]$pontos.Add([pscustomobject]@{ P = [datetime]$a.ParedeAntesUtc; M = [double]$a.MonoAntes; Rotulo = ('o início da amostra {0}' -f $i) })
        [void]$pontos.Add([pscustomobject]@{ P = [datetime]$a.ParedeDepoisUtc; M = [double]$a.MonoDepois; Rotulo = ('o fim da amostra {0}' -f $i) })
    }
    [void]$pontos.Add([pscustomobject]@{ P = $ParedeDepoisUtc; M = $MonoDepois; Rotulo = 'o fim da coleta' })
    for ($j = 1; $j -lt $pontos.Count; $j++) {
        $d = Get-DescontinuidadeRelogio -ParedeA $pontos[$j - 1].P -MonoA $pontos[$j - 1].M -ParedeB $pontos[$j].P -MonoB $pontos[$j].M -ToleranciaSeg $ToleranciaSeg
        if (-not $d) { continue }
        $trecho = 'entre {0} e {1}' -f $pontos[$j - 1].Rotulo, $pontos[$j].Rotulo
        if ($d.Tipo -eq 'INCOERENTE') {
            return (& $saida $false 'INCOERENTE' ('relógio monotônico voltou {0:N1} s {1} — leituras incoerentes' -f [Math]::Abs($d.DeltaMonoSeg), $trecho) $null $det.Count)
        }
        return (& $saida $false 'SALTO_MEDICAO' ('relógio do sistema {0} {1:N0} s {2} (tolerância {3} s) — a medição não descreve o relógio atual' -f $(if ($d.SaltoSeg -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($d.SaltoSeg), $trecho, $ToleranciaSeg) $null $det.Count)
    }
    # Acumulado: passos pequenos (cada um dentro da tolerância) não podem somar
    # um salto — cada ponto é comparado também com o início da coleta.
    for ($j = 2; $j -lt $pontos.Count; $j++) {
        $d = Get-DescontinuidadeRelogio -ParedeA $pontos[0].P -MonoA $pontos[0].M -ParedeB $pontos[$j].P -MonoB $pontos[$j].M -ToleranciaSeg $ToleranciaSeg
        if ($d -and $d.Tipo -eq 'SALTO') {
            return (& $saida $false 'SALTO_MEDICAO' ('relógio do sistema {0} {1:N1} s acumulados entre o início da coleta e {2} (tolerância {3} s)' -f $(if ($d.SaltoSeg -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($d.SaltoSeg), $pontos[$j].Rotulo, $ToleranciaSeg) $null $det.Count)
        }
    }
    $vals = @($det | ForEach-Object { [double]$_.DesvioSeg })
    $fora = @($vals | Where-Object { [Math]::Abs($_) -gt $LimiteDesvioSeg })
    if ($fora.Count) {
        return (& $saida $false 'DESVIO' ('amostra com desvio de {0:N1} s em relação a {1} excede o limite de {2} s' -f $fora[0], $servidor, $LimiteDesvioSeg) $null $det.Count)
    }
    $ord = @($vals | Sort-Object)
    $amplitude = $ord[$ord.Count - 1] - $ord[0]
    if ($amplitude -gt $ToleranciaSeg) {
        return (& $saida $false 'AMOSTRAS_DIVERGENTES' ('amostras de desvio divergem {0:N1} s entre si (tolerância {1} s) — possível mudança do relógio durante a coleta' -f $amplitude, $ToleranciaSeg) $null $det.Count)
    }
    $mediana = $ord[[int][Math]::Floor(($ord.Count - 1) / 2)]
    return (& $saida $true 'MEDIDO' ('desvio medido de {0:N3} s em relação a {1} ({2} amostras vinculadas ao relógio; limite {3} s)' -f $mediana, $servidor, $det.Count, $LimiteDesvioSeg) $mediana $det.Count)
}

function Test-ReferenciaTemporal {
    <#
      Coleta a evidência temporal e decide com Get-DecisaoReferenciaTemporal.
      rc3 — corrige o QA-01 (a rc2 reassociava a prova de sincronização ao
      relógio de parede do momento; um salto de +2 anos virava âncora
      "confiável" sem nenhuma medição):
        1. Get-AvaliacaoAncoraTemporal verifica se a âncora armazenada ou a
           prova de sincronização desta execução continuam vigentes AGORA
           (RunId, coerência monotônica, validade e relógio de parede dentro
           de LimiteDesvioRelogioSegundos da referência validada);
        2. vigente => a referência validada avança pelo tempo monotônico e a
           âncora é MANTIDA (nunca recriada com o relógio de parede);
        3. salto, incoerência, prova incompleta, expiração ou ausência =>
           NOVA evidência: desvio medido (Measure-DesvioRelogio, somente
           leitura). rc4: a medição só vale se Get-AvaliacaoMedicaoDesvio
           comprovar a continuidade do relógio antes, durante (cada amostra)
           e depois da coleta, com amostras concordantes dentro do limite; a
           âncora nova é o último ponto verificado, e a continuidade é conferida
           de novo até o instante da criação. Sem nova evidência, a exclusão por
           idade fica bloqueada. A hora do sistema nunca é alterada aqui.
      Resultado em $Script:Estado.ReferenciaTemporal* e EvidenciaTemporal.
    #>
    param($Perfis = $null)
    $validade = [int]$Script:Config.ValidadeEvidenciaTemporalMinutos * 60
    if ($validade -le 0) { $validade = 3600 }
    $limite = [int]$Script:Config.LimiteDesvioRelogioSegundos
    if ($limite -le 0) { $limite = 300 }
    $agoraSeg = Get-SegundosMonotonicos
    $parede = Get-RelogioParedeUtc

    $av = Get-AvaliacaoAncoraTemporal -Ancora $Script:ReferenciaTempo -Hora $Script:Estado.Hora -RunId $Script:Estado.RunId -ParedeUtc $parede `
                                      -AgoraSeg $agoraSeg -LimiteDesvioSeg $limite -ValidadeSeg $validade
    $ref = if ($av.Utilizavel) { [datetime]$av.ReferenciaUtc } else { $parede }
    $futuros = @(@($Perfis) | Where-Object { $_ -and $_.LastUseTime -and (([datetime]$_.LastUseTime).ToUniversalTime() -gt $ref.AddDays(1)) }).Count

    $med = $null; $nova = $null; $segRef = $agoraSeg; $desvio = $null; $avMed = $null
    if ($av.Utilizavel) {
        $anc = $av.Ancora
        $ehSinc = ("$($anc.Origem)" -eq 'Sincronizacao')
        $idade = $agoraSeg - [double]$anc.Seg
        $dec = Get-DecisaoReferenciaTemporal -AgoraUtc $ref -PerfisFuturos $futuros -SincRealizada $ehSinc -SincIdadeSeg $(if ($ehSinc) { $idade } else { $null }) `
                                             -DesvioSeg $(if (-not $ehSinc) { $anc.DesvioSeg } else { $null }) -DesvioIdadeSeg $(if (-not $ehSinc) { $idade } else { $null }) `
                                             -Servidor "$($anc.Servidor)" -LimiteDesvioSeg $limite -ValidadeSeg $validade
        if ($dec.Confiavel) { $nova = [pscustomobject]@{ Utc = [datetime]$anc.Utc; Seg = [double]$anc.Seg; Origem = $anc.Origem; RunId = $Script:Estado.RunId
                                                        ValidoAteSeg = [double]$anc.ValidoAteSeg; DesvioSeg = $anc.DesvioSeg; Servidor = $anc.Servidor } }
    } else {
        $paredeMed = $parede
        if ($parede.Year -ge 2026 -and $futuros -eq 0) {
            # rc4 — leituras (parede, monotônico) imediatamente antes e depois da
            # coleta; cada amostra traz as suas. A avaliação exige continuidade na
            # cadeia inteira: a leitura posterior sozinha não prova nada.
            $pAntes = Get-RelogioParedeUtc; $mAntes = Get-SegundosMonotonicos
            $med = Measure-DesvioRelogio
            $pDepois = Get-RelogioParedeUtc; $mDepois = Get-SegundosMonotonicos
            $avMed = Get-AvaliacaoMedicaoDesvio -Medicao $med -ParedeAntesUtc $pAntes -MonoAntes $mAntes -ParedeDepoisUtc $pDepois -MonoDepois $mDepois `
                                                -LimiteDesvioSeg $limite -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg -MinAmostras $Script:MinimoAmostrasDesvio
            $segRef = $mDepois; $paredeMed = $pDepois
        }
        if ($avMed -and $avMed.Aceita) { $desvio = [double]$avMed.DesvioSeg }
        $dec = Get-DecisaoReferenciaTemporal -AgoraUtc $paredeMed -PerfisFuturos $futuros -DesvioSeg $desvio -DesvioIdadeSeg $(if ($null -ne $desvio) { 0.0 } else { $null }) `
                                             -Servidor $(if ($med) { "$($med.Servidor)" } else { '' }) -LimiteDesvioSeg $limite -ValidadeSeg $validade
        if (-not $dec.Confiavel -and $avMed -and -not $avMed.Aceita -and $avMed.Codigo -ne 'SEM_MEDICAO' -and
            ($dec.Codigo -ne 'ATRASADO' -or $avMed.Codigo -in @('SALTO_MEDICAO', 'INCOERENTE', 'AMOSTRAS_DIVERGENTES'))) {
            # rc4 — medição recusada (salto, vínculo, amostras): o motivo é o da
            # avaliação; uma quebra de continuidade vem antes do "ano atrasado".
            $motMed = if ($dec.Codigo -eq 'ATRASADO') { '{0}; {1}' -f $avMed.Motivo, $dec.Motivo } else { $avMed.Motivo }
            $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $avMed.Codigo; Motivo = $motMed; Evidencia = $null; RestanteSeg = 0 }
        }
        if ($dec.Confiavel) {
            # rc4 — continuidade também entre a última leitura verificada e a criação da âncora
            $pAnc = Get-RelogioParedeUtc; $mAnc = Get-SegundosMonotonicos
            $desc = Get-DescontinuidadeRelogio -ParedeA $paredeMed -MonoA $segRef -ParedeB $pAnc -MonoB $mAnc -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg
            if (-not $desc) { $desc = Get-DescontinuidadeRelogio -ParedeA $pAntes -MonoA $mAntes -ParedeB $pAnc -MonoB $mAnc -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg }   # acumulado desde o início da coleta
            if ($desc) {
                $motDesc = if ($desc.Tipo -eq 'INCOERENTE') { 'relógio monotônico voltou entre a medição e a criação da âncora' }
                           else { 'relógio do sistema {0} {1:N0} s entre a medição e a criação da âncora (tolerância {2} s)' -f $(if ($desc.SaltoSeg -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($desc.SaltoSeg), $Script:ToleranciaContinuidadeRelogioSeg }
                $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $(if ($desc.Tipo -eq 'INCOERENTE') { 'INCOERENTE' } else { 'SALTO_MEDICAO' }); Motivo = $motDesc; Evidencia = $null; RestanteSeg = 0 }
            } else {
                $nova = [pscustomobject]@{ Utc = $paredeMed; Seg = $segRef; Origem = 'Desvio'; RunId = $Script:Estado.RunId; ValidoAteSeg = $segRef + $validade; DesvioSeg = $desvio; Servidor = $med.Servidor }
            }
        } elseif ($dec.Codigo -eq 'SEM_PROVA' -and $av.Codigo -ne 'SEM_PROVA') {
            # sem evidência nova: o motivo é o da avaliação (salto, incoerência, expiração...)
            $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $av.Codigo; Motivo = $av.Motivo; Evidencia = $null; RestanteSeg = 0 }
        }
    }
    $motivo = $dec.Motivo
    if (-not $av.Utilizavel -and $av.Codigo -in @('SALTO', 'INCOERENTE', 'INCOMPLETA') -and $dec.Codigo -ne $av.Codigo) { $motivo = '{0}; {1}' -f $av.Motivo, $motivo }
    if ($med -and -not $med.Medido) { $motivo = '{0}; medição de desvio falhou: {1}' -f $motivo, $med.Erro }

    if ($dec.Confiavel) { $Script:ReferenciaTempo = $nova }
    elseif ($av.Codigo -in @('INCOERENTE', 'RUNID')) { $Script:ReferenciaTempo = $null }   # conjunto inválido: descartado
    # SALTO/EXPIRADA: a âncora anterior (coerente) é mantida como melhor
    # estimativa de "agora", mas NÃO sustenta decisão: a evidência não é vigente.

    $Script:Estado.ReferenciaTemporalConfiavel = [bool]$dec.Confiavel
    $Script:Estado.MotivoReferenciaTemporal = "[$($dec.Codigo)] $motivo"
    $Script:Estado.ReferenciaTemporalValidaAteSeg = $(if ($dec.Confiavel) { [double]$nova.ValidoAteSeg } else { $null })
    $Script:Estado.EvidenciaTemporal = [pscustomobject]@{
        Codigo = $dec.Codigo; Evidencia = $(if ($nova) { $nova.Origem } else { $null }); DesvioSegundos = $desvio
        Servidor = $(if ($med) { $med.Servidor } elseif ($nova) { $nova.Servidor } else { $null }); LimiteDesvioSegundos = $limite; ValidadeSegundos = $validade
        AvaliacaoAncora = $av.Codigo; SaltoSegundos = $av.SaltoSeg; ParedeUtc = $parede.ToString('o'); RunId = $Script:Estado.RunId
        AncoraUtc = $(if ($nova) { ([datetime]$nova.Utc).ToString('o') } else { $null }); AncoraSeg = $(if ($nova) { $nova.Seg } else { $null })
        AvaliacaoMedicao = $(if ($avMed) { $avMed.Codigo } else { $null }); AmostrasMedicao = $(if ($avMed) { $avMed.Amostras } else { 0 })
        ToleranciaContinuidadeSegundos = $Script:ToleranciaContinuidadeRelogioSeg
        ReferenciaUtc = $(if ($nova) { ([datetime]$nova.Utc).AddSeconds((Get-SegundosMonotonicos) - [double]$nova.Seg).ToString('o') } else { $null })
    }
    Write-Log ('Referência temporal {0}: {1}' -f $(if ($dec.Confiavel) { 'CONFIÁVEL' } else { 'NÃO confiável' }), $Script:Estado.MotivoReferenciaTemporal) $(if ($dec.Confiavel) { 'INFO' } else { 'AVISO' })
    return [bool]$dec.Confiavel
}

function Test-ReferenciaTemporalVigente {
    <#
      A evidência temporal aceita ainda sustenta decisão AGORA?
      rc3: além de aceita e dentro da validade (tempo monotônico), exige
      âncora coerente desta execução e relógio de parede a no máximo
      LimiteDesvioRelogioSegundos da referência validada. Salto detectado aqui
      INVALIDA a evidência (registrado em MotivoReferenciaTemporal): quem
      chama pede nova avaliação (Test-ReferenciaTemporal) ou bloqueia.
    #>
    if (-not $Script:Estado.ReferenciaTemporalConfiavel) { return $false }
    if ($null -eq $Script:Estado.ReferenciaTemporalValidaAteSeg) { return $false }
    $agoraSeg = Get-SegundosMonotonicos
    if ($agoraSeg -gt [double]$Script:Estado.ReferenciaTemporalValidaAteSeg) { return $false }
    $a = Get-AncoraTemporalCoerente -AgoraSeg $agoraSeg
    if (-not $a) {
        $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
        $Script:Estado.MotivoReferenciaTemporal = '[INCOERENTE] evidência aceita sem âncora validada coerente desta execução'
        return $false
    }
    $limite = [int]$Script:Config.LimiteDesvioRelogioSegundos
    if ($limite -le 0) { $limite = 300 }
    $ref = ([datetime]$a.Utc).AddSeconds($agoraSeg - [double]$a.Seg)
    $salto = ((Get-RelogioParedeUtc) - $ref).TotalSeconds
    if ([Math]::Abs($salto) -gt $limite) {
        $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
        $Script:Estado.MotivoReferenciaTemporal = ('[SALTO] relógio do sistema {0} {1:N0} s desde a validação (limite {2} s) — exclusão por idade bloqueada até nova evidência' -f $(if ($salto -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($salto), $limite)
        Write-Log $Script:Estado.MotivoReferenciaTemporal 'AVISO'
        return $false
    }
    return $true
}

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

function Get-InterpretacaoChkdsk {
    <#
      Função PURA — tabela própria documentada do CHKDSK (não "não zero = falha"):
        0 nenhum erro | 1 erros encontrados e corrigidos | 2 limpeza realizada
        ou não realizada por falta de /f | 3 não foi possível verificar, erros
        não corrigidos ou não corrigidos por falta de /f.
    #>
    param([object]$Codigo, [string[]]$Linhas = @(), [string]$ErroInicializacao)
    if ($ErroInicializacao) { return [pscustomobject]@{ Status = 'FALHOU'; Resultado = 'NaoIniciado'; Realizado = $false; ReparoOfflinePendente = $false; Motivo = $ErroInicializacao } }
    $txt = ($Linhas -join ' ')
    $offline = [bool]($txt -match 'spotfix|offline|/spotfix|desmonta|reinicializa')
    switch ([int]$Codigo) {
        0 { return [pscustomobject]@{ Status = 'CONCLUÍDO'; Resultado = 'SemErros';          Realizado = $true;  ReparoOfflinePendente = $false; Motivo = 'nenhum erro encontrado' } }
        1 { return [pscustomobject]@{ Status = 'CONCLUÍDO'; Resultado = 'ErrosCorrigidos';   Realizado = $true;  ReparoOfflinePendente = $false; Motivo = 'erros encontrados e corrigidos' } }
        2 { return [pscustomobject]@{ Status = 'CONCLUÍDO'; Resultado = 'LimpezaDoVolume';   Realizado = $true;  ReparoOfflinePendente = $false; Motivo = 'limpeza do volume realizada ou dispensada' } }
        3 { return [pscustomobject]@{ Status = 'PARCIAL';   Resultado = 'ErrosNaoCorrigidos'; Realizado = $false; ReparoOfflinePendente = $true; Motivo = $(if ($offline) { 'problemas exigem reparo offline' } else { 'verificação impossível ou erros não corrigidos' }) } }
        default { return [pscustomobject]@{ Status = 'FALHOU'; Resultado = 'CodigoDesconhecido'; Realizado = $false; ReparoOfflinePendente = $false; Motivo = "código não documentado $Codigo" } }
    }
}

function Get-InterpretacaoDism {
    <#
      Função PURA. 0 = sucesso; 3010 = sucesso com reinicialização pendente
      (não é falha); HRESULTs conhecidos recebem motivo específico; o código
      bruto é sempre preservado pelo chamador.
    #>
    param([object]$Codigo, [string[]]$Linhas = @(), [string]$ErroInicializacao, [string]$Operacao = '')
    if ($ErroInicializacao) { return [pscustomobject]@{ Status = 'FALHOU'; Realizado = $false; ReinicioPendente = $false; LimpezaRecomendada = $null; Motivo = $ErroInicializacao } }
    $recomendada = $null
    foreach ($l in $Linhas) { if ($l -match 'Component Store Cleanup Recommended\s*:\s*(Yes|No)') { $recomendada = ($Matches[1] -eq 'Yes') } }
    $c = [int64]$Codigo
    if ($c -eq 0)    { return [pscustomobject]@{ Status = 'CONCLUÍDO'; Realizado = $true;  ReinicioPendente = $false; LimpezaRecomendada = $recomendada; Motivo = "$Operacao concluído" } }
    if ($c -eq 3010) { return [pscustomobject]@{ Status = 'PENDENTE REINICIALIZAÇÃO'; Realizado = $false; ReinicioPendente = $true; LimpezaRecomendada = $recomendada; Motivo = "$Operacao concluído; reinicialização necessária" } }
    $motivo = switch ($c) {
        -2146498529 { 'arquivos de origem para reparo não encontrados (0x800F081F) — verifique a origem de reparo/GPO' }
        -2146498298 { 'não foi possível baixar os arquivos (0x800F0906) — Windows Update/origem indisponível' }
        -2146498297 { 'download bloqueado por política (0x800F0907) — verifique a GPO de reparo de componentes' }
        default     { ('código {0} (0x{1:X8})' -f $c, ([uint32]($c -band 0xFFFFFFFF))) }
    }
    return [pscustomobject]@{ Status = 'FALHOU'; Realizado = $false; ReinicioPendente = $false; LimpezaRecomendada = $recomendada; Motivo = $motivo }
}

function Get-ResultadoSfc {
    <#
      Função PURA. Não existe tabela oficial e universal de códigos do SFC (e
      esta função não inventa uma): o resultado vem das linhas [SR] do CBS.log
      CORRELACIONADAS a esta execução, mais indícios da própria saída.
      7.4.0 — evidência só vale se:
        - a linha tem carimbo de data/hora (sem carimbo => descartada);
        - o carimbo está na janela [início da execução, fim da execução];
        - a sessão está ÍNTEGRA: marcador de início ("Beginning Verify and
          Repair transaction" / "Verifying N components") seguido de
          "Verify complete".
      E ainda:
        - "Repairing 0 components" NÃO é reparo (a 7.3.0 contava como tal);
        - código de retorno diferente de 0 nunca resulta em CONCLUÍDO
          (evidência completa + código ≠ 0 = Contraditorio, PARCIAL);
        - falha de leitura ou rotação do CBS.log sem início da sessão na janela
          => Indeterminado.
      rc2 — ORDEM DAS TRANSAÇÕES. A rc1 guardava só o PRIMEIRO início e a
      ÚLTIMA conclusão: [início, "Verify complete", novo início sem conclusão]
      com código 0 resultava em CONCLUÍDO/SemViolacoes. Agora as linhas [SR]
      da janela são lidas em ordem como transações:
        - um marcador de início abre uma transação (vários marcadores seguidos,
          como "Verifying N components" + "Beginning Verify and Repair
          transaction", pertencem à MESMA transação aberta);
        - "Verify complete" ou "Repair complete" fecha a transação aberta;
          conclusão sem transação aberta é órfã e não conta como prova;
        - a evidência FINAL decide: se a última transação ficou aberta, a
          verificação não está comprovada (PARCIAL/VerificacaoIncompleta),
          mesmo com código 0 e conclusões anteriores.
      Marcadores observados no CBS.log (o arquivo não é localizado); não há
      lista oficial e universal deles. PENDENTE: confirmar em laboratório, com
      CBS.log real de cada versão suportada do Windows, a sequência de lotes
      ("Verifying N (0x...) components" / "Beginning..." / "Verify complete")
      e o encerramento ("Repair complete").
    #>
    param(
        [object]$Codigo, [string[]]$Linhas = @(), [string[]]$LinhasCbs = @(), [datetime]$Desde,
        [object]$Ate = $null, [string]$ErroInicializacao, [string]$FalhaLeituraCbs, [bool]$CbsRotacionado = $false
    )
    $obj = { param($St, $Res, [bool]$Real, $Mot, $Ev = @()) [pscustomobject]@{ Status = $St; Resultado = $Res; Realizado = $Real; Motivo = $Mot; Evidencias = @($Ev) } }
    if ($ErroInicializacao) { return (& $obj 'FALHOU' 'NaoIniciado' $false $ErroInicializacao) }
    $saida = ($Linhas -join ' ')
    if ($saida -match 'pending|pendente') { return (& $obj 'PENDENTE REINICIALIZAÇÃO' 'ReparoPendente' $false 'reparo do sistema pendente de reinicialização') }
    if ($FalhaLeituraCbs) { return (& $obj 'PARCIAL' 'Indeterminado' $false ("CBS.log ilegível: {0} — resultado não comprovado (código {1})" -f $FalhaLeituraCbs, $Codigo)) }

    $ini = $Desde.AddTicks( - ($Desde.Ticks % [TimeSpan]::TicksPerSecond))
    $fim = if ($null -ne $Ate) { ([datetime]$Ate).AddSeconds(2) } else { $null }
    $sr = @(); $semCarimbo = 0; $foraJanela = 0
    foreach ($l in @($LinhasCbs)) {
        if ("$l" -notmatch '\[SR\]') { continue }
        if ("$l" -notmatch '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})') { $semCarimbo++; continue }
        $t = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        if ($t -lt $ini -or ($null -ne $fim -and $t -gt $fim)) { $foraJanela++; continue }
        $sr += "$l"
    }
    $ev = @("linhas [SR] na janela: $($sr.Count)", "descartadas sem carimbo: $semCarimbo", "descartadas fora da janela: $foraJanela", "código: $Codigo")

    # Transações em ORDEM (ver cabeçalho). "Verifying N components" aceita o
    # formato com contador hexadecimal "Verifying N (0x...) components": um
    # marcador de início a mais só pode tornar o resultado MAIS conservador.
    $reInicio = 'Beginning Verify and Repair transaction|Verifying \d+ (\(0x[0-9A-Fa-f]+\) )?components'
    $aberta = $false; $transacoes = 0; $fechadasVerif = 0; $fechadasReparo = 0; $orfas = 0
    $reparos = 0; $naoCorrigido = 0
    foreach ($l in $sr) {
        if ($l -match $reInicio) {
            if (-not $aberta) { $aberta = $true; $transacoes++ }
            continue
        }
        if ($l -match 'Verify complete') { if ($aberta) { $aberta = $false; $fechadasVerif++ } else { $orfas++ }; continue }
        if ($l -match 'Repair complete') { if ($aberta) { $aberta = $false; $fechadasReparo++ } else { $orfas++ }; continue }
        if ($l -match 'Cannot repair') { $naoCorrigido++ }
        if ($l -match 'Repairing corrupted file|Repaired file') { $reparos++ }
        elseif ($l -match 'Repairing (\d+) components' -and $Matches[1] -notmatch '^0+$') { $reparos++ }   # rc5 — sem [int] (número enorme lançava)
    }
    $ev += "sessão iniciada na janela: $($transacoes -gt 0)", "transações [SR]: $transacoes", "concluídas (Verify complete): $fechadasVerif",
           "encerradas (Repair complete): $fechadasReparo", "conclusões órfãs (sem início): $orfas", "última transação sem encerramento: $aberta"

    if ($transacoes -eq 0) {
        $m = if ($CbsRotacionado) { 'CBS.log rotacionado durante a execução e início da sessão não encontrado' } else { 'nenhuma sessão [SR] correlacionada a esta execução' }
        if ($null -ne $Codigo -and [int64]$Codigo -eq 0) { return (& $obj 'PARCIAL' 'Indeterminado' $false "retorno 0, mas $m" $ev) }
        return (& $obj 'FALHOU' 'Indeterminado' $false "retorno $Codigo e $m" $ev)
    }
    if ($naoCorrigido -gt 0) { return (& $obj 'PARCIAL' 'CorrupcaoNaoCorrigida' $false "$naoCorrigido arquivo(s) não reparado(s) — ver CBS.log" $ev) }
    if ($aberta) {
        $m = if ($transacoes -gt 1) { "a última de $transacoes transações [SR] foi iniciada e não tem conclusão na janela — verificação não comprovada (conclusões anteriores não valem pela sessão inteira)" }
             else { 'sessão iniciada sem "Verify complete" na janela — verificação não comprovada' }
        return (& $obj 'PARCIAL' 'VerificacaoIncompleta' $false $m $ev)
    }
    if ($fechadasVerif -eq 0) { return (& $obj 'PARCIAL' 'VerificacaoIncompleta' $false 'nenhuma transação [SR] concluída com "Verify complete" na janela — verificação não comprovada' $ev) }
    if ($null -eq $Codigo -or [int64]$Codigo -ne 0) { return (& $obj 'PARCIAL' 'Contraditorio' $false ("evidência de verificação concluída, mas retorno {0} (código preservado; sem tabela oficial)" -f $Codigo) $ev) }
    if ($reparos -gt 0) { return (& $obj 'CONCLUÍDO' 'Corrigido' $true "$reparos reparo(s) registrado(s)" $ev) }
    return (& $obj 'CONCLUÍDO' 'SemViolacoes' $true 'verificação concluída sem violações' $ev)
}

function Read-CbsDesdeOffset {
    <#
      Efeito (leitura) 7.4.0: lê o CBS.log a partir do deslocamento anotado
      antes do SFC, com compartilhamento de leitura/escrita. Se o arquivo
      encolheu ou foi recriado (rotação), lê o arquivo atual inteiro e marca
      Rotacionado. Retorna Linhas, Rotacionado, Erro.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [long]$Offset = 0, [object]$CriadoAntes = $null)
    try {
        $info = Get-Item -LiteralPath $Caminho -Force -ErrorAction Stop
        $rot = ($info.Length -lt $Offset) -or ($null -ne $CriadoAntes -and $info.CreationTimeUtc -ne [datetime]$CriadoAntes)
        $pos = if ($rot) { 0 } else { $Offset }
        $fs = New-Object IO.FileStream($Caminho, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try {
            [void]$fs.Seek($pos, [IO.SeekOrigin]::Begin)
            $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)
            $texto = $sr.ReadToEnd()
        } finally { $fs.Dispose() }
        return [pscustomobject]@{ Linhas = @($texto -split "`r?`n"); Rotacionado = $rot; Erro = $null }
    } catch {
        return [pscustomobject]@{ Linhas = @(); Rotacionado = $false; Erro = (Get-ErroDescricao $_) }
    }
}

function Test-ReinicializacaoPendente {
    <# Indicadores de reinicialização pendente (CBS, Windows Update, renomeações). #>
    $cbs = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    $wu  = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    $ren = $false
    try { $ren = [bool]((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction Stop).PendingFileRenameOperations) } catch { }
    return [pscustomobject]@{ CBS = $cbs; WindowsUpdate = $wu; RenomeacoesPendentes = $ren; Servicing = $cbs }
}

function Get-VolumeDoWindows {
    <# Volume da instalação do Windows (nunca presume C: nem o diretório de trabalho). #>
    $letra = $null
    try { $letra = ([IO.Path]::GetPathRoot($env:SystemRoot)).TrimEnd('\') } catch { }
    if ($letra -notmatch '^[A-Za-z]:$') { return $null }
    $fs = $null
    try { $fs = (Get-CimInstance -ClassName Win32_Volume -Filter "DriveLetter='$letra'" -ErrorAction Stop).FileSystem } catch { }
    return [pscustomobject]@{ Letra = $letra; SistemaArquivos = $fs }
}

function Test-PodeExecutarServicing {
    <# Pré-condições comuns: modo, privilégio, instância única. #>
    param([string]$Nome)
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { Set-StatusModulo $Nome 'NÃO APLICÁVEL' -Motivo 'auditoria não executa servicing' -Realizado $false; return $false }
    if ($Script:Estado.Simulacao) { return $true }   # simulação segue até o ponto de ação
    if (-not $Script:Ambiente.Administrador) { Set-StatusModulo $Nome 'BLOQUEADO' -Motivo 'privilégios insuficientes' -Realizado $false; return $false }
    if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $Nome 'BLOQUEADO' -Motivo 'outra instância de manutenção em execução' -Realizado $false; return $false }
    return $true
}

function Invoke-DiagnosticoVolume {
    <#
      CHKDSK /scan no volume do Windows. /scan é online e específico de NTFS;
      em outro sistema de arquivos registra a limitação. Não usa /r, /f,
      desmontagem nem reparo offline. Simulação/Auditoria não executam
      (/scan pode escrever no volume).
    #>
    $nome = 'Volume (CHKDSK /scan)'
    Write-Titulo 'DIAGNÓSTICO DO VOLUME DO WINDOWS (CHKDSK /scan)'
    if (-not (Test-PodeExecutarServicing -Nome $nome)) { return $null }
    $vol = Get-VolumeDoWindows
    if (-not $vol) { Set-StatusModulo $nome 'FALHOU' -Motivo 'volume do Windows não identificado' -Realizado $false; return $null }
    if ($vol.SistemaArquivos -ne 'NTFS') {
        Write-Log ('Volume {0} é {1}: CHKDSK /scan é suportado apenas em NTFS — etapa não aplicável.' -f $vol.Letra, $vol.SistemaArquivos) 'AVISO'
        Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo "sistema de arquivos $($vol.SistemaArquivos)" -Realizado $false; return $null
    }
    if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Seria executado: chkdsk.exe {0} /scan" -f $vol.Letra) 'SIM'; Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return $null }

    $r = Invoke-OperacaoLonga -Arquivo 'chkdsk.exe' -Argumentos @($vol.Letra, '/scan') -Rotulo 'CHKDSK /scan'
    $i = Get-InterpretacaoChkdsk -Codigo $r.Codigo -Linhas $r.Linhas -ErroInicializacao $r.ErroInicializacao
    if ($i.ReparoOfflinePendente) { Write-Log 'Reparo OFFLINE pode ser necessário. Use a ação própria "Agendar reparo offline do volume" (menu Técnico); nada foi agendado automaticamente.' 'AVISO' }
    Set-StatusModulo $nome $i.Status -Resultado $i.Resultado -Motivo $i.Motivo -Realizado $i.Realizado -Tentado $true -CodigoNativo $r.Codigo `
        -Inicio $r.Inicio -Fim $r.Fim -DuracaoSegundos $r.DuracaoSegundos -Evidencias @("volume $($vol.Letra) NTFS")
    return $i
}

function Invoke-ReparoImagemDism {
    <# DISM /RestoreHealth — melhoria ADICIONAL ao pedido original, antes do SFC. #>
    $nome = 'Imagem (DISM RestoreHealth)'
    Write-Titulo 'REPARO DA IMAGEM (DISM /RestoreHealth)'
    if (-not (Test-PodeExecutarServicing -Nome $nome)) { return $null }
    $pend = Test-ReinicializacaoPendente
    if ($pend.CBS) { Write-Log 'Servicing com reinicialização pendente (CBS) — RestoreHealth adiado.' 'AVISO'; Set-StatusModulo $nome 'PENDENTE REINICIALIZAÇÃO' -Motivo 'CBS RebootPending' -Realizado $false; return $null }
    if ($Script:Estado.Simulacao) { Write-Log '[SIMULAÇÃO] Seria executado: DISM.exe /English /Online /Cleanup-Image /RestoreHealth' 'SIM'; Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return $null }
    Write-Log 'A origem de reparo segue a configuração do sistema (Windows Update ou origem definida por GPO); nenhuma origem é forçada.' 'INFO'
    $r = Invoke-OperacaoLonga -Arquivo 'DISM.exe' -Argumentos @('/English', '/Online', '/Cleanup-Image', '/RestoreHealth') -Rotulo 'DISM RestoreHealth'
    $i = Get-InterpretacaoDism -Codigo $r.Codigo -Linhas $r.Linhas -ErroInicializacao $r.ErroInicializacao -Operacao 'RestoreHealth'
    Set-StatusModulo $nome $i.Status -Motivo $i.Motivo -Realizado $i.Realizado -Tentado $true -CodigoNativo $r.Codigo -Inicio $r.Inicio -Fim $r.Fim -DuracaoSegundos $r.DuracaoSegundos
    return $i
}

function Invoke-VerificacaoSfc {
    <# sfc /scannow com correlação do CBS.log desta execução. #>
    $nome = 'Arquivos do sistema (SFC)'
    Write-Titulo 'VERIFICAÇÃO DE ARQUIVOS DO SISTEMA (SFC /scannow)'
    if (-not (Test-PodeExecutarServicing -Nome $nome)) { return $null }
    $pend = Test-ReinicializacaoPendente
    if ($pend.CBS) { Write-Log 'Reparo pendente de reinicialização (CBS) — SFC adiado.' 'AVISO'; Set-StatusModulo $nome 'PENDENTE REINICIALIZAÇÃO' -Motivo 'CBS RebootPending' -Realizado $false; return $null }
    if ($Script:Estado.Simulacao) { Write-Log '[SIMULAÇÃO] Seria executado: sfc.exe /scannow' 'SIM'; Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return $null }

    # 7.4.0 — delimitação por execução: deslocamento e criação do CBS.log
    # anotados ANTES do SFC; depois só o trecho novo é lido.
    $cbsArq = Join-Path $env:SystemRoot 'Logs\CBS\CBS.log'
    $offset = 0L; $criado = $null
    try { $fi = Get-Item -LiteralPath $cbsArq -Force -ErrorAction Stop; $offset = [long]$fi.Length; $criado = $fi.CreationTimeUtc } catch { }
    $desde = Get-Date
    $r = Invoke-OperacaoLonga -Arquivo 'sfc.exe' -Argumentos @('/scannow') -Rotulo 'SFC /scannow'
    $ate = if ($r.Fim) { [datetime]$r.Fim } else { Get-Date }
    $leit = Read-CbsDesdeOffset -Caminho $cbsArq -Offset $offset -CriadoAntes $criado
    if ($leit.Erro) { Write-Log ('CBS.log indisponível para correlação ({0}).' -f $leit.Erro) 'AVISO' }
    if ($leit.Rotacionado) { Write-Log 'CBS.log foi rotacionado durante o SFC: a correlação usa só o arquivo atual.' 'AVISO' }
    $i = Get-ResultadoSfc -Codigo $r.Codigo -Linhas $r.Linhas -LinhasCbs $leit.Linhas -Desde $desde -Ate $ate -ErroInicializacao $r.ErroInicializacao `
                          -FalhaLeituraCbs $leit.Erro -CbsRotacionado $leit.Rotacionado
    Set-StatusModulo $nome $i.Status -Resultado $i.Resultado -Motivo $i.Motivo -Realizado $i.Realizado -Tentado $true -CodigoNativo $r.Codigo -Inicio $r.Inicio -Fim $r.Fim -DuracaoSegundos $r.DuracaoSegundos -Evidencias $i.Evidencias
    return $i
}

function Invoke-ComponentesDism {
    <#
      /AnalyzeComponentStore SEMPRE antes de /StartComponentCleanup. A limpeza
      roda se recomendada, ou sempre quando LimparComponentesSomenteSeRecomendado
      =false (política explícita, registrada). Nunca /ResetBase, nunca apagar
      WinSxS manualmente. Análise/limpeza não reparam corrupção.
    #>
    $nome = 'Componentes (DISM)'
    Write-Titulo 'ARMAZENAMENTO DE COMPONENTES (DISM Analyze/StartComponentCleanup)'
    if (-not (Test-PodeExecutarServicing -Nome $nome)) { return $null }
    if ($Script:Estado.Simulacao) {
        Write-Log '[SIMULAÇÃO] Seria executado: DISM.exe /English /Online /Cleanup-Image /AnalyzeComponentStore' 'SIM'
        Write-Log '[SIMULAÇÃO] StartComponentCleanup dependeria da recomendação obtida (ou da política configurada).' 'SIM'
        Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return $null
    }
    $a = Invoke-OperacaoLonga -Arquivo 'DISM.exe' -Argumentos @('/English', '/Online', '/Cleanup-Image', '/AnalyzeComponentStore') -Rotulo 'DISM AnalyzeComponentStore'
    $ia = Get-InterpretacaoDism -Codigo $a.Codigo -Linhas $a.Linhas -ErroInicializacao $a.ErroInicializacao -Operacao 'AnalyzeComponentStore'
    $Script:Estado.Servicing = [pscustomobject]@{ AnaliseComponentes = ($a.Linhas | Select-Object -Last 15) -join "`n"; LimpezaRecomendada = $ia.LimpezaRecomendada }
    if ($ia.Status -eq 'FALHOU') { Set-StatusModulo $nome 'FALHOU' -Motivo ("análise: {0}" -f $ia.Motivo) -Realizado $false -Tentado $true -CodigoNativo $a.Codigo; return $ia }

    $executar = if ($Script:Config.LimparComponentesSomenteSeRecomendado) { $ia.LimpezaRecomendada -eq $true } else { $true }
    $just = if ($ia.LimpezaRecomendada -eq $true) { 'recomendada pela análise' } elseif (-not $Script:Config.LimparComponentesSomenteSeRecomendado) { 'política explícita: sempre limpar' } else { "não recomendada (resultado da análise: $($ia.LimpezaRecomendada))" }
    Write-Log ("StartComponentCleanup: {0} — {1}." -f $(if ($executar) { 'EXECUTAR' } else { 'NÃO executar' }), $just) 'INFO'
    if (-not $executar) { Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Resultado 'LimpezaNaoNecessaria' -Motivo $just -CodigoNativo $a.Codigo; return $ia }

    $c = Invoke-OperacaoLonga -Arquivo 'DISM.exe' -Argumentos @('/English', '/Online', '/Cleanup-Image', '/StartComponentCleanup') -Rotulo 'DISM StartComponentCleanup'
    $ic = Get-InterpretacaoDism -Codigo $c.Codigo -Linhas $c.Linhas -ErroInicializacao $c.ErroInicializacao -Operacao 'StartComponentCleanup'
    Set-StatusModulo $nome $ic.Status -Motivo ("{0} ({1})" -f $ic.Motivo, $just) -Realizado $ic.Realizado -Tentado $true -CodigoNativo $c.Codigo -Resultado 'LimpezaExecutada' -Inicio $c.Inicio -Fim $c.Fim -DuracaoSegundos $c.DuracaoSegundos
    return $ic
}

function Request-ReparoOfflineVolume {
    <#
      Ação PRÓPRIA (menu Técnico): marca o volume para verificação na próxima
      inicialização com 'fsutil dirty set' — sem resposta automática Y/S, sem
      desmontagem e SEM reiniciar. Exige confirmação digitada.
    #>
    $nome = 'Volume (reparo offline agendado)'
    # 7.4.0 — defesa em profundidade: Auditoria nunca agenda nada.
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo 'auditoria' -Realizado $false; return }
    $vol = Get-VolumeDoWindows
    if (-not $vol -or -not $Script:Ambiente.Administrador) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'volume não identificado ou sem elevação' -Realizado $false; return }
    if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Seria executado: fsutil dirty set {0}" -f $vol.Letra) 'SIM'; Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return }
    if ($Silencioso -or $NaoPausar) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'exige operador presente' -Realizado $false; return }
    Write-Host ("  O volume {0} será verificado OFFLINE na PRÓXIMA reinicialização (pode demorar). A máquina NÃO será reiniciada agora." -f $vol.Letra) -ForegroundColor Yellow
    if ((Read-Host '  Digite AGENDAR para confirmar') -cne 'AGENDAR') { Set-StatusModulo $nome 'IGNORADO' -Motivo 'cancelado pelo operador' -Realizado $false; return }
    $r = Invoke-NativeCommand -Arquivo 'fsutil.exe' -Argumentos @('dirty', 'set', $vol.Letra)
    if ($r.Sucesso) { Set-StatusModulo $nome 'PENDENTE REINICIALIZAÇÃO' -Motivo 'verificação offline agendada' -Realizado $false -Tentado $true -CodigoNativo $r.Codigo }
    else { Set-StatusModulo $nome 'FALHOU' -Motivo "fsutil retornou $($r.Codigo)" -Realizado $false -Tentado $true -CodigoNativo $r.Codigo }
}

function Start-ServicingSistema {
    <#
      Ordem (sequencial, nunca concorrente):
        1. CHKDSK /scan  — estado do volume primeiro: reparar imagem sobre um
                           sistema de arquivos com erros pendentes é inútil;
        2. DISM RestoreHealth → 3. SFC — ordem documentada pela Microsoft;
        4. DISM Analyze → StartComponentCleanup — depois do reparo, para não
                           reduzir um armazenamento ainda corrompido.
      Se o volume exigir reparo offline, as etapas mutantes seguintes são
      adiadas e registradas.
    #>
    param([string]$Origem = 'Menu')
    Register-Solicitacao -Tarefas @('Servicing') -Origem $Origem
    $vol = Invoke-DiagnosticoVolume
    if ($vol -and $vol.ReparoOfflinePendente) {
        foreach ($n in @('Imagem (DISM RestoreHealth)', 'Arquivos do sistema (SFC)', 'Componentes (DISM)')) {
            Set-StatusModulo $n 'IGNORADO' -Motivo 'adiado: volume com erros que exigem reparo offline' -Realizado $false
        }
        return
    }
    $null = Invoke-ReparoImagemDism
    $null = Invoke-VerificacaoSfc
    $null = Invoke-ComponentesDism
}

function Invoke-ComProtecao {
    param([scriptblock]$Acao, [string]$Nome)
    try { & $Acao }
    catch {
        Write-Log ("Falha no módulo '{0}': {1}" -f $Nome, (Get-ErroDescricao $_)) 'ERRO'
        Write-Log ("Detalhe: {0}" -f $_.ScriptStackTrace) 'DETAL' -SemConsole
        Set-StatusModulo $Nome 'FALHOU'
    }
}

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
# a semântica é a da 7.5 e a autorização exige VersaoConfig=2 e a chave própria
# da regra — configuração antiga nunca é consentimento.
$Script:TarefasLegadasMapeadas = @{
    'ExcluirInativos365'      = "Tarefa legada 'ExcluirInativos365' = RemoverPerfisLocal365 (regra Local >365 dias, SEM backup; contas locais sem perfil só com LastLogon confiável e PermitirRemoverContaLocal). Autorização: PermitirPoliticaLocal365 (ExcluirInativos365SemBackup não autoriza mais nada)."
    'RemoverPerfisInativosAD' = "Tarefa legada 'RemoverPerfisInativosAD' = RemoverPerfisAD9Meses (7.5: o logon no AD há mais de 9 meses basta, independente do uso local; SEM backup). Autorização: PermitirPoliticaAD9Meses (PermitirRemoverPerfisInativosAD não autoriza mais nada)."
}

# 7.4.0 — tarefas DESCONTINUADAS: recusadas com código 7 e orientação explícita,
# nunca convertidas em silêncio. 'ExclusaoUsuarios' significava AUDITORIA até a
# 7.2.x e EXCLUSÃO REAL na 7.3.0; qualquer mapeamento automático surpreenderia
# uma das duas bases de automações.
$Script:TarefasDescontinuadas = @{
    'ExclusaoUsuarios' = "'ExclusaoUsuarios' foi DESCONTINUADA na 7.4.0 (significava auditoria até a 7.2.x e exclusão real na 7.3.0). Use 'AuditoriaUsuarios' para listar ou 'ExcluirInativos365' para excluir (esta exige ExcluirContasLocais=true e ExcluirInativos365SemBackup=true)."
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
    $lista = @($norm.Lista)
    if ($lista.Count -eq 0) {
        $lista = @('Diagnostico', 'AuditoriaUsuarios')
        Write-Log 'Nenhuma -Tarefas informada: apenas Diagnóstico e Auditoria (padrão conservador).' 'INFO'
    } elseif ($lista -contains 'Tudo') {
        $lista = @('Diagnostico', 'Hora', 'WindowsTemp', 'Prefetch', 'UserTemp', 'Navegadores', 'AuditoriaUsuarios')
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
    $null = Write-FinalReport
    Exit-BloqueioManutencao
}

function Start-Audit {
    <# Somente leitura: só o log/relatório é criado. #>
    Write-Titulo 'AUDITORIA DO SISTEMA (SOMENTE LEITURA)'
    $anterior = $Script:Estado.Simulacao
    $Script:Estado.Simulacao = $true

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

    $Script:Estado.Simulacao = $anterior
    Set-StatusModulo 'Auditoria' 'CONCLUÍDO'
}

function Start-Simulation {
    $anterior = $Script:Estado.Simulacao
    $Script:Estado.Simulacao = $true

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
    Write-Log ('Arquivos que seriam removidos: {0}' -f $Script:Stats.ArquivosRemovidos) 'SIM'
    Write-Log ('Arquivos que seriam ignorados: {0}' -f $Script:Stats.ArquivosIgnorados) 'SIM'
    Write-Log ('Espaço que seria liberado: {0}' -f (Format-Bytes $Script:Stats.EspacoLiberado)) 'SIM'
    Write-Log ('Perfis candidatos: {0} | selecionados: {1}' -f $Script:Stats.UsuariosElegiveis, $Script:Stats.UsuariosSelecionados) 'SIM'
    Write-Log 'Nenhuma alteração foi realizada.' 'SIM'

    $Script:Estado.Simulacao = $anterior
}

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

function Get-ExitCodeFinal {
    param([string]$Status)
    if ($Script:Estado.TarefasInvalidas) { return $Script:ExitCode.ConfiguracaoInvalida }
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

function Write-JsonReport {
    <# Relatório estruturado para RMM/Intune/SCCM. Sem dados pessoais. #>
    if (-not ($Script:Config.GerarRelatorioJson -or $RelatorioJson -or $Script:Estado.ModoEfetivo -eq 'Corporativo')) { return }
    if (-not $Script:Estado.LogFile) { return }

    $pasta = Split-Path $Script:Estado.LogFile -Parent
    $arquivo = Join-Path $pasta ('Manutencao_Windows_{0}.json' -f $Script:Estado.RunId)

    $rel = [ordered]@{
        RunId          = $Script:Estado.RunId
        Versao         = $Script:Versao
        ScriptHash     = (Get-HashArquivo -Caminho $PSCommandPath)
        ConfigHash     = $(if ($Script:Estado.ConfigOrigem -and (Test-Path -LiteralPath $Script:Estado.ConfigOrigem)) { Get-HashArquivo -Caminho $Script:Estado.ConfigOrigem } else { $null })
        Computador     = $Script:Ambiente.Computador
        SistemaOperacional = ('{0} (build {1})' -f $Script:Ambiente.SO, $Script:Ambiente.Build)
        Geracao        = $Script:Ambiente.Geracao
        TipoIngresso   = $Script:Ambiente.TipoIngresso
        Modo           = $Script:Estado.ModoEfetivo
        Interface      = $Interface
        Simulacao      = $Script:Estado.Simulacao
        ContextoElevado= $Script:Ambiente.Administrador
        ConfigOrigem   = $Script:Estado.ConfigOrigem
        ConfigDegradada= $Script:Estado.ConfigDegradada
        Tarefas        = @($Script:Estado.TarefasExec)
        Inicio         = $Script:Estado.Inicio.ToString('o')
        Termino        = $(if ($Script:Estado.Termino) { $Script:Estado.Termino.ToString('o') } else { $null })
        StartTime      = $Script:Estado.Inicio.ToString('o')
        EndTime        = $(if ($Script:Estado.Termino) { $Script:Estado.Termino.ToString('o') } else { (Get-Date).ToString('o') })
        Duration       = ('{0:hh\:mm\:ss}' -f ((Get-Date) - $Script:Estado.Inicio))
        DuracaoSegundos= [int]((Get-Date) - $Script:Estado.Inicio).TotalSeconds
        Status         = $Script:Estado.StatusFinal
        ExitCode       = $Script:Estado.ExitCodeFinal
        Modulos        = $Script:Modulos
        ModulosDetalhe = @($Script:ModulosDetalhe.Values)
        Metricas       = [ordered]@{
            ArquivosAnalisados = $Script:Stats.ArquivosAnalisados
            ArquivosRemovidos  = $Script:Stats.ArquivosRemovidos
            ArquivosIgnorados  = $Script:Stats.ArquivosIgnorados
            PastasAnalisadas   = $Script:Stats.PastasAnalisadas
            BytesLiberados     = [long]$Script:Stats.EspacoLiberado
            UsuariosAnalisados = $Script:Stats.UsuariosAnalisados
            UsuariosCandidatos = $Script:Stats.UsuariosElegiveis
            UsuariosSelecionados = $Script:Stats.UsuariosSelecionados
            UsuariosExcluidos  = $Script:Stats.UsuariosExcluidos
            UsuariosAbortados  = $Script:Stats.UsuariosAbortados
            UsuariosComFalha   = $Script:Stats.UsuariosComFalha
            BackupsCriados     = $Script:Stats.BackupsCriados
            PermissoesNegadas  = $Script:Stats.PermissoesNegadas
            Erros              = $Script:Stats.Erros
            Avisos             = $Script:Stats.Avisos
        }
        Assinatura = [ordered]@{
            Exigida = [bool]$Script:Config.ExigirAssinaturaValida
            Valida  = $Script:Estado.AssinaturaOk
        }
        # 7.2.2 — o relatório é side-effect-free: usa o que já foi descoberto,
        # em vez de reexecutar Get-NavegadoresInstalados durante a serialização.
        Navegadores = @($Script:Estado.NavegadoresDetectados)
        # rc6 — política Inativos9MesesAD: relatório POR ALVO (SID, domínio, caminho,
        # limite, último uso local, maior logon AD, DCs, Enabled, decisão, backup,
        # ação e pós-condição) e contadores distintos. Sem dados de senha.
        PoliticaInativosAD = $Script:Estado.PoliticaInativosAD
        # 7.5 — último PLANO das políticas de perfis (decisão única por alvo: regra,
        # motivos, datas local/AD, backup, ações, resultado e pós-condição)
        PoliticasPerfis = $Script:Estado.PoliticasPerfis
        ConfigVersao = $(if ($Script:Config) { $Script:Config.VersaoConfig } else { $null })
        # 7.4.0 — evidências de decisão.
        ReferenciaTemporal = [ordered]@{
            Confiavel = [bool]$Script:Estado.ReferenciaTemporalConfiavel
            Motivo    = $Script:Estado.MotivoReferenciaTemporal
            Evidencia = $Script:Estado.EvidenciaTemporal
        }
        PastaLogControlada = $Script:Estado.PastaLogControlada
        Erros   = @($Script:Mensagens.Erros)
        Avisos  = @($Script:Mensagens.Avisos)
        Log     = $Script:Estado.LogFile
    }

    # 7.2.2 — publicação TRANSACIONAL: serializa -> grava .tmp -> revalida o JSON
    # lendo de volta -> move atomicamente. Antes eram duas gravações diretas no
    # arquivo final, e uma falha na segunda deixava um JSON truncado no lugar de
    # um relatório válido.
    $tmpArq = "$arquivo.tmp"
    $etapa = 'serialização'
    try {
        $texto = $rel | ConvertTo-Json -Depth 8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($texto)) { throw 'serialização vazia' }

        $etapa = 'gravação do arquivo temporário'
        Set-Content -LiteralPath $tmpArq -Value $texto -Encoding UTF8 -ErrorAction Stop

        $etapa = 'validação do JSON gravado'
        $conf = Get-Content -LiteralPath $tmpArq -Raw -Encoding UTF8 -ErrorAction Stop
        $obj = $conf | ConvertFrom-Json -ErrorAction Stop
        if (-not $obj.RunId -or $obj.RunId -ne $Script:Estado.RunId) { throw 'conteúdo relido não confere com a execução atual' }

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

        $Script:Estado.JsonFile = $arquivo
        Write-Log "Relatório JSON publicado: $arquivo" 'OK'
    } catch {
        $nivel = 'AVISO'
        if ($Script:Config.ExigirRelatorioJsonNoCorporativo -and $Script:Estado.ModoEfetivo -eq 'Corporativo') {
            $Script:Estado.JsonObrigatorioFalhou = $true
            $nivel = 'ERRO'
        }
        Write-Log ("Falha na etapa '{0}' do relatório JSON: {1}" -f $etapa, (Get-ErroDescricao $_)) $nivel
        try { if (Test-Path -LiteralPath $tmpArq) { Remove-Item -LiteralPath $tmpArq -Force -ErrorAction Stop } } catch { }
    }
}

function Write-FinalReport {
    $Script:Estado.Termino = Get-Date
    $dur = $Script:Estado.Termino - $Script:Estado.Inicio

    # 7.2.1 — ORDEM: artefatos obrigatórios primeiro, status depois, exit code
    # por último. Antes, o JSON era gerado no fim de Write-FinalReport, quando o
    # código de saída já estava calculado: uma falha de auditoria obrigatória
    # não conseguia mais influenciar o resultado.
    # 7.2.2 — uma ÚNICA publicação. O status preliminar entra no objeto, o
    # relatório é publicado atomicamente e SÓ ENTÃO status e código de saída são
    # fechados — assim uma falha do relatório obrigatório ainda os influencia.
    $Script:Estado.StatusFinal   = Get-StatusFinal
    $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal -Status $Script:Estado.StatusFinal
    Write-JsonReport
    $Script:Estado.StatusFinal   = Get-StatusFinal
    $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal -Status $Script:Estado.StatusFinal

    $l = @()
    $l += '=============================================================================='
    $l += ('                    OPERAÇÃO CONCLUÍDA — {0}' -f $Script:Estado.StatusFinal)
    $l += '=============================================================================='
    $l += ''
    $l += ('Modo ......................: {0}{1}' -f $Script:Estado.ModoEfetivo, $(if ($Script:Estado.Simulacao) { ' (SIMULAÇÃO)' } else { '' }))
    $l += ('Tarefas ...................: {0}' -f $(if ($Script:Estado.TarefasExec.Count) { ($Script:Estado.TarefasExec -join ', ') } else { 'interativo' }))
    $l += ('Duração ...................: {0:hh\:mm\:ss}' -f $dur)
    $l += ''
    $l += ('Arquivos analisados .......: {0,10:N0}' -f $Script:Stats.ArquivosAnalisados)
    $l += ('Arquivos removidos ........: {0,10:N0}' -f $Script:Stats.ArquivosRemovidos)
    $l += ('Arquivos ignorados ........: {0,10:N0}' -f $Script:Stats.ArquivosIgnorados)
    $l += ('Pastas analisadas .........: {0,10:N0}' -f $Script:Stats.PastasAnalisadas)
    $l += ('Espaço liberado ...........: {0,10}' -f (Format-Bytes $Script:Stats.EspacoLiberado))
    $l += ''
    $l += ('Perfis analisados .........: {0,10:N0}' -f $Script:Stats.UsuariosAnalisados)
    $l += ('Perfis candidatos .........: {0,10:N0}' -f $Script:Stats.UsuariosElegiveis)
    $l += ('Perfis selecionados .......: {0,10:N0}' -f $Script:Stats.UsuariosSelecionados)
    $l += ('Perfis excluídos ..........: {0,10:N0}' -f $Script:Stats.UsuariosExcluidos)
    $l += ('Perfis abortados (proteção): {0,10:N0}' -f $Script:Stats.UsuariosAbortados)
    $l += ('Perfis com falha ..........: {0,10:N0}' -f $Script:Stats.UsuariosComFalha)
    $l += ('Backups criados ...........: {0,10:N0}' -f $Script:Stats.BackupsCriados)
    $l += ''
    foreach ($k in $Script:Modulos.Keys) {
        $d = $Script:ModulosDetalhe[$k]
        $extra = ''
        if ($d) {
            if ($d.Resultado) { $extra += " | resultado: $($d.Resultado)" }
            if ($d.Simulado) { $extra += ' | simulado' } elseif ($d.Realizado) { $extra += ' | realizado' } elseif ($d.Tentado) { $extra += ' | NÃO realizado' }
        }
        $l += ('{0,-32}: {1}{2}' -f $k, $Script:Modulos[$k], $extra)
    }
    $l += ''
    $l += ('Erros .....................: {0,10:N0}' -f $Script:Stats.Erros)
    $l += ('Avisos ....................: {0,10:N0}' -f $Script:Stats.Avisos)
    $l += ('Permissões negadas ........: {0,10:N0}' -f $Script:Stats.PermissoesNegadas)
    $l += ('Operações ignoradas .......: {0,10:N0}' -f $Script:Stats.OperacoesIgnoradas)
    $l += ''
    $l += ('Início ....................: {0}' -f $Script:Estado.Inicio.ToString('dd/MM/yyyy HH:mm:ss'))
    $l += ('Término ...................: {0}' -f $Script:Estado.Termino.ToString('dd/MM/yyyy HH:mm:ss'))
    $l += ('RunId .....................: {0}' -f $Script:Estado.RunId)
    $l += ('Versão ....................: {0}' -f $Script:Versao)
    $l += ('Código de saída ...........: {0}' -f $Script:Estado.ExitCodeFinal)
    $l += ('Log .......................: {0}' -f $Script:Estado.LogFile)
    $l += '=============================================================================='

    # 7.3.0 — apresentação NUNCA vai para o success stream: antes o texto
    # silencioso se misturava ao inteiro de retorno e ambos chegavam a 'exit'.
    if ($Silencioso) { $l | ForEach-Object { Write-Host $_ } }
    else {
        Write-Host ''
        foreach ($linha in $l) {
            $cor = if ($linha -match 'FALHA') { 'Red' } elseif ($linha -match 'PARCIAL|CANCELADO') { 'Yellow' } elseif ($linha -match 'SUCESSO') { 'Green' } else { $null }
            if ($cor) { Write-Host "  $linha" -ForegroundColor $cor } else { Write-Host "  $linha" }   # rc3: texto comum na cor do tema
        }
    }
    if ($Script:Estado.LogFile) {
        try { Add-Content -LiteralPath $Script:Estado.LogFile -Value (($l | ForEach-Object { " $_" }) -join "`r`n") -Encoding UTF8 -ErrorAction Stop } catch { }
    }

    return $Script:Estado.ExitCodeFinal
}

# =============================================================================
#  SEÇÃO 14 — INTERFACES INTERATIVAS
# =============================================================================

# -----------------------------------------------------------------------------
# rc2 — TELA PRINCIPAL EM TRÊS CAMADAS
#   1. COLETA ........ Start-SystemDiagnostics (opção 7 / preparação inicial)
#                      grava $Script:Estado.Seguranca com metadados. Só a
#                      coleta consulta o Windows.
#   2. MODELO ........ Get-ModeloCabecalho, Get-ModeloPainel e
#                      Get-ModeloMenuTecnico: funções PURAS que transformam o
#                      estado em itens com nível (Conforme, Atencao, Pendente,
#                      Falha, NaoConsultado, Info, Neutro) e texto curto.
#                      Desconhecido NUNCA vira Conforme.
#   3. RENDERIZAÇÃO .. Add-Linhas* e Format-TelaPrincipal: funções PURAS que
#                      recebem modelos, largura e altura e devolvem linhas
#                      (segmentos texto + cor). Sem CIM, Registro, TPM,
#                      serviços, NTP, tarefas agendadas, $Host ou estado
#                      global — Tools\Test-Pacote.ps1 (grupo PUREZA) verifica
#                      pelo parser.
#   Só Get-DimensoesConsole, Write-LinhasTela e Show-* tocam o console.
#   Marcadores ASCII ([OK], [AVISO], ...) sempre acompanham a cor: nenhuma
#   informação depende só da cor e nenhum código ANSI é emitido.
# -----------------------------------------------------------------------------

$Script:PainelCacheAntigoSeg = 1800   # consulta com mais de 30 min aparece como ANTIGA
$Script:TelaLarguraMinima = 40     # rc3 — menor largura com layout normal; abaixo, layout 'Minima' na largura real
$Script:TelaLarguraAbsoluta = 20   # rc3 — abaixo disto não há desenho sem dobrar linhas
$Script:PainelMarcadores = @{ Conforme = '[OK]'; Anterior = '[ANTERIOR]'; Atencao = '[AVISO]'; Pendente = '[PENDENTE]'; Falha = '[FALHA]'; SemDado = '[SEM DADO]'; NaoConsultado = '[--]'; Info = '[INFO]'; Neutro = '' }
# rc3 — 'Padrao' = cor de primeiro plano do TEMA do console (Write-Host sem
# -ForegroundColor): texto de leitura continua legível em tema claro, onde
# White/Gray forçados somem no fundo. Cor só reforça; o estado está no texto.
$Script:PainelCores = @{ Conforme = 'Green'; Anterior = 'Padrao'; Atencao = 'Yellow'; Pendente = 'Yellow'; Falha = 'Red'; SemDado = 'Yellow'; NaoConsultado = 'Padrao'; Info = 'Padrao'; Neutro = 'Padrao'; Estrutura = 'Cyan' }
# Funções de MODELO e RENDERIZAÇÃO que precisam ser puras. Fonte única para
# Tools\Test-Pacote.ps1 (grupo PUREZA) e Tests\Invoke-TestesPainel.ps1 (W4):
# só podem chamar umas às outras, Format-Bytes e cmdlets de pipeline; nada de
# $Host nem de $Script:Estado/Config/Ambiente.
$Script:FuncoesPurasTela = @('New-SegmentoTela', 'Get-TextoLinhaTela', 'Get-CorNivel', 'Format-IdadeTexto', 'Split-TextoPainel', 'ConvertTo-MotivosCurtos',
    'ConvertTo-TextoSimNao', 'Get-ModeloPainel', 'Get-ModeloCabecalho', 'Get-ModeloMenuTecnico', 'Add-LinhaTela', 'Add-LinhasQuebradas', 'Add-LinhaFluida',
    'Add-LinhasCabecalho', 'Add-LinhasPainel', 'Add-CelulasItemMenu', 'Add-LinhasMenu', 'Format-TelaPrincipal', 'Add-LinhasDetalhes', 'Add-LinhasExplicacao',
    'Get-FontesDiagnostico', 'Get-StatusAgregadoDiagnostico', 'Get-FonteDoInventario', 'Get-NomesFontesInventario', 'ConvertTo-DimensoesConsole', 'Get-CorParaFundo',
    'Get-DescontinuidadeRelogio', 'Get-AvaliacaoMedicaoDesvio', 'ConvertTo-IdentidadeSessao', 'Get-ModeloIdentidade', 'Add-LinhasIdentidade', 'Get-LarguraExibicao',
    # rc6 — contexto da identidade, paginação e decisões puras da política AD
    'Get-ModeloContextoIdentidade', 'Add-LinhasContexto', 'Split-TelaEmPaginas', 'Get-LimiteInatividadeMesesUtc', 'ConvertFrom-FileTimeAD',
    'Get-AvaliacaoUsoLocalLimite', 'Get-AvaliacaoAtividadeAD', 'ConvertTo-ResumoEvidenciaAD', 'Get-StatusConsultaAD',
    # rc7 — separador discreto da tela
    'Add-LinhaSeparadora',
    # rc8 — privilégio administrativo no AD (decisão pura)
    'ConvertTo-PrivilegioAdminCount', 'Get-AvaliacaoPrivilegioAD', 'Test-PrecisaPrivilegioAD',
    # rc8 — IP no cabeçalho
    'ConvertTo-CampoIP',
    # 7.5 — decisão ÚNICA das políticas de perfis, autorização por regra, plano,
    # tabela de candidatos, painel/submenu de políticas, paginação e contraste
    'Get-AutorizacaoRegra', 'ConvertTo-RegraPerfil', 'Get-AvaliacaoUsoLocal', 'Get-DecisaoPoliticaPerfil', 'Get-MotivosTemporaisRegra',
    'ConvertTo-ItemPlano', 'Get-ContadoresPlano', 'Get-TextoTotaisSelecao', 'Get-ItensOrdenadosPlano', 'ConvertTo-TextoDataTabela', 'Get-TextoEstadoItem',
    'Add-LinhasTabelaPerfis', 'Add-LinhasPlanoExclusao', 'Split-LinhasEmPaginas', 'Get-ResumoPlanoTexto',
    'Get-ModeloPoliticas', 'Add-LinhasPoliticas', 'Add-LinhasMenuPoliticas', 'Get-RazaoContraste', 'Get-MapaCores')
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
    '13' = @('Atalho da regra AD >9 meses: perfis LOCAIS de contas de domínio cujo último logon no AD (todos os DCs, somente leitura) tem MAIS de 9 meses de calendário — independente do uso local (7.5). ESC cancela a consulta.',
             'SEM BACKUP. A conta no Active Directory é PRESERVADA: só a pasta do perfil e o ProfileList desta máquina são removidos. Sessão, perfil carregado, processos, privilégio e demais proteções continuam bloqueando.',
             'Se o perfil tiver uso local há mais de 365 dias, vale a Local >365 dias (precedência) e ele fica fora deste atalho. Remoção só com VersaoConfig=2, PermitirPoliticaAD9Meses=true, ExcluirContasLocais=true e PermitirRemoverPerfilDominio=true; sem isso, só avalia.',
             'DC sem resposta, identidade ambígua ou data sem prova PRESERVAM o perfil. Cada alvo é revalidado (local + AD) e a remoção exige digitar "EXCLUIR <quantidade>".')
}

function New-SegmentoTela {
    <# PURA: um trecho de linha (texto + cor do console). #>
    param([string]$Texto, [string]$Cor = 'Padrao')
    return [pscustomobject]@{ T = $Texto; C = $Cor }
}

function Get-TextoLinhaTela {
    <# PURA: texto de uma linha renderizada (medição e transcrições). #>
    param($Linha)
    return (-join @(@($Linha) | ForEach-Object { if ($null -ne $_) { $_.T } }))
}

function Get-CorNivel {
    <# PURA: cor do console para um nível do modelo. #>
    param([string]$Nivel)
    $c = $Script:PainelCores[$Nivel]
    if ($c) { return $c }
    return 'Padrao'
}

function Format-IdadeTexto {
    <# PURA: idade (segundos do relógio monotônico) em texto curto. #>
    param([double]$Segundos)
    if ($Segundos -lt 0) { return 'horário inconsistente' }
    if ($Segundos -lt 60) { return 'há menos de 1 min' }
    $min = [int][Math]::Floor($Segundos / 60)
    if ($min -lt 60) { return ('há {0} min' -f $min) }
    $h = [int][Math]::Floor($min / 60); $r = $min % 60
    if ($h -lt 24) { if ($r -gt 0 -and $h -lt 6) { return ('há {0} h {1} min' -f $h, $r) }; return ('há {0} h' -f $h) }
    return ('há {0} d' -f [int][Math]::Floor($h / 24))
}

function Get-LarguraExibicao {
    <#
      PURA (rc4): colunas que o texto ocupa no console. Caracteres largos do
      Leste Asiático (CJK, Hangul, formas de largura total) e pares
      substitutos (ex.: emoji) contam 2; os demais, 1 (marcas combinantes
      também contam 1: a medida só pode sobrar, nunca faltar).
    #>
    param([string]$Texto)
    if (-not $Texto) { return 0 }
    if ($Texto -match '^[\u0000-ჿ]*$') { return $Texto.Length }
    $n = 0
    for ($i = 0; $i -lt $Texto.Length; $i++) {
        $c = [int]$Texto[$i]
        if (($c -ge 0x1100 -and $c -le 0x115F) -or ($c -ge 0x2E80 -and $c -le 0xA4CF) -or ($c -ge 0xAC00 -and $c -le 0xD7A3) -or
            ($c -ge 0xF900 -and $c -le 0xFAFF) -or ($c -ge 0xFE30 -and $c -le 0xFE4F) -or ($c -ge 0xFF00 -and $c -le 0xFF60) -or ($c -ge 0xFFE0 -and $c -le 0xFFE6) -or
            ($c -ge 0xD800 -and $c -le 0xDBFF)) { $n += 2 }
        elseif ($c -ge 0xDC00 -and $c -le 0xDFFF) { }
        else { $n += 1 }
    }
    return $n
}

function Split-TextoPainel {
    <#
      PURA: quebra por palavra. Marcadores "[...]" e o rótulo crítico
      "SEM BACKUP" são indivisíveis; palavra maior que a linha só é partida
      como último recurso (ex.: caminho longo nos detalhes, conta sem espaços).
      rc4: com caracteres fora do bloco latino/comum (ex.: CJK) a medida é a
      LARGURA DE EXIBIÇÃO (Get-LarguraExibicao), não o número de caracteres.
    #>
    param([string]$Texto, [int]$Largura, [int]$LarguraDemais = 0)
    if ($Largura -lt 8) { $Largura = 8 }
    if ($LarguraDemais -lt 8) { $LarguraDemais = $Largura }
    # rc6 — ">9 meses" (rótulo crítico da opção 13) também é indivisível
    # rc7 — "próximo início" (opção 14: o reparo exige reiniciar) também é indivisível
    # 7.5 — a pontuação COLADA ao rótulo indivisível fica no mesmo token: antes "(regra AD >9 meses)"
    # virava "(regra AD >9 meses )" (o ")" era outra palavra e ganhava um espaço na junção)
    $tokens = @([regex]::Matches("$Texto", '\S*?(?:\[[^\]]*\]|SEM BACKUP|>9 meses|próximo início)\S*|\S+') | ForEach-Object { $_.Value })
    $linhas = New-Object System.Collections.ArrayList
    $atual = ''; $lim = $Largura
    if ("$Texto" -match '^[\u0000-ჿ]*$') {
        foreach ($t in $tokens) {
            while ($t.Length -gt $lim -and -not $atual) {
                [void]$linhas.Add($t.Substring(0, $lim)); $t = $t.Substring($lim); $lim = $LarguraDemais
            }
            if (-not $atual) { $atual = $t; continue }
            if (($atual.Length + 1 + $t.Length) -le $lim) { $atual += ' ' + $t; continue }
            [void]$linhas.Add($atual); $atual = ''; $lim = $LarguraDemais
            while ($t.Length -gt $lim) { [void]$linhas.Add($t.Substring(0, $lim)); $t = $t.Substring($lim) }
            $atual = $t
        }
        if ($atual) { [void]$linhas.Add($atual) }
        return @($linhas)
    }
    # caminho com largura de exibição (caracteres largos)
    $corte = { param($s, $max) $k = 0; $w = 0
        while ($k -lt $s.Length) { $d = Get-LarguraExibicao $s.Substring($k, 1); if ($w + $d -gt $max) { break }; $w += $d; $k++ }
        if ($k -eq 0) { $k = 1 }
        $k }
    foreach ($t in $tokens) {
        while ((Get-LarguraExibicao $t) -gt $lim -and -not $atual) {
            $k = & $corte $t $lim; [void]$linhas.Add($t.Substring(0, $k)); $t = $t.Substring($k); $lim = $LarguraDemais
        }
        if (-not $atual) { $atual = $t; continue }
        if (((Get-LarguraExibicao $atual) + 1 + (Get-LarguraExibicao $t)) -le $lim) { $atual += ' ' + $t; continue }
        [void]$linhas.Add($atual); $atual = ''; $lim = $LarguraDemais
        while ((Get-LarguraExibicao $t) -gt $lim) { $k = & $corte $t $lim; [void]$linhas.Add($t.Substring(0, $k)); $t = $t.Substring($k) }
        $atual = $t
    }
    if ($atual) { [void]$linhas.Add($atual) }
    return @($linhas)
}

function ConvertTo-MotivosCurtos {
    <#
      PURA: motivos de Get-DecisaoAutorizacaoExclusao -> termos curtos para as
      notas do menu (rc3: mais curtos, para caber numa linha da coluna). A
      explicação completa aparece antes do executor (Show-ExplicacaoOpcao).
    #>
    param([string[]]$Motivos)
    $r = @()
    foreach ($m in @($Motivos)) {
        if (-not $m) { continue }
        $c = if ($m -match 'trava global') { 'trava global ativa' }
             elseif ($m -match 'política automática') { 'política 365' }
             elseif ($m -match '^\[TRAVA\] política .* desligada') { 'regra desligada' }        # 7.5 (inclui a AD >9 meses)
             elseif ($m -match '^\[BACKUP\]') { 'backup não configurado' }
             elseif ($m -match '^\[MIGRACAO\]') { 'migração da configuração pendente' }         # 7.5
             elseif ($m -match '^\[DOMINIO\]') { 'domínio não permitido' }                     # 7.5
             elseif ($m -match '^\[ENTRA\]') { 'Entra ID não permitido' }                      # 7.5
             elseif ($m -match '^\[CONTA_LOCAL\]') { 'conta local não permitida' }             # 7.5
             elseif ($m -match '^\[TIPO\]') { 'identidade indeterminada' }                    # 7.5
             elseif ($m -match '^\[DESTRUTIVO\].*Auditoria') { 'modo Auditoria' }
             elseif ($m -match '^\[DESTRUTIVO\]') { 'destrutivas travadas' }
             elseif ($m -match '^\[([A-Z_]+)\]') { $Matches[1].ToLowerInvariant() }
             else { $m }
        if ($r -notcontains $c) { $r += $c }
    }
    return @($r)
}

function ConvertTo-TextoSimNao {
    <# PURA: $true/$false/$null -> sim/não/n/d. #>
    param($Valor)
    if ($null -eq $Valor) { return 'n/d' }
    if ($Valor -eq $true) { return 'sim' }
    if ($Valor -eq $false) { return 'não' }
    return "$Valor"
}

function Get-ModeloPainel {
    <#
      PURA (rc2): estado coletado -> painel de segurança da tela principal.
      Regras (fail-closed na apresentação):
        - sem coleta => "Não consultado — opção 7" (nunca OK);
        - consulta com falha => "Não foi possível verificar" (Falha);
        - desativado, ausente, não suportado e não verificado têm textos
          próprios;
        - OK só para TPM 'Conforme', Secure Boot 'Ativo' e certificados
          'Atualizado', com consulta realizada e conformidade explícita;
          qualquer outro valor — inclusive desconhecido — nunca vira OK;
        - rc3: consulta que não se completou (falha, acesso negado, estado
          indeterminado) é [SEM DADO]; [FALHA] fica para falha comprovada do
          equipamento/processo (UEFICA2023Error, firmware recusou). Desconhecido
          nunca vira ausente, desativado ou OK;
        - consulta incompleta, antiga ou atualização que falhou aparecem no
          título do painel: dado antigo nunca parece recém-confirmado;
        - solicitação da opção 12 POSTERIOR à coleta invalida o item de
          certificados (pendente de confirmação pela opção 7).
    #>
    param($Seguranca, $Tentativa, $SolicitacaoUEFI, $Hora, [bool]$Administrador, [bool]$VerificacaoInicial = $true,
          [double]$AgoraSeg = 0, [double]$LimiteAntigoSeg = $Script:PainelCacheAntigoSeg)
    $item = { param($Chave, $Rotulo, $Nivel, $Texto, [bool]$Complementar = $false)
        [pscustomobject]@{ Chave = $Chave; Rotulo = $Rotulo; Nivel = $Nivel; Marcador = $Script:PainelMarcadores[$Nivel]; Texto = $Texto; Complementar = $Complementar } }
    $tem = [bool]$Seguranca
    $props = if ($tem) { @($Seguranca.PSObject.Properties.Name) } else { @() }
    $coletaSeg = $null; $coletaUtc = $null; $idade = $null
    if ($props -contains 'ColetadoEmSeg' -and $null -ne $Seguranca.ColetadoEmSeg) { $coletaSeg = [double]$Seguranca.ColetadoEmSeg; $idade = $AgoraSeg - $coletaSeg }
    if ($props -contains 'ColetadoEmUtc' -and $null -ne $Seguranca.ColetadoEmUtc) { $coletaUtc = [datetime]$Seguranca.ColetadoEmUtc }
    $completo = ($props -contains 'Completo') -and ($Seguranca.Completo -eq $true)
    $falhou = $Tentativa -and ($Tentativa.Concluida -ne $true) -and ((-not $tem) -or ($null -eq $coletaSeg) -or ([double]$Tentativa.InicioSeg -ge $coletaSeg))
    # (nome distinto de $Hora: variáveis do PowerShell não diferenciam maiúsculas)
    $fmtHora = { param($Utc, [switch]$SoHora) if ($null -eq $Utc) { return 'horário desconhecido' }
              $l = ([datetime]$Utc).ToLocalTime(); if ($SoHora) { return $l.ToString('HH:mm') }; return $l.ToString('dd/MM HH:mm') }
    $idadeTxt = if ($null -ne $idade) { Format-IdadeTexto $idade } else { 'idade desconhecida' }
    $validaAteUtc = if ($null -ne $coletaUtc) { $coletaUtc.AddSeconds($LimiteAntigoSeg) } else { $null }   # rc4 — validade do resumo

    # ---- título do painel ----
    $estado = if (-not $tem -and $falhou) { 'FalhaSemDados' }
              elseif (-not $tem) { 'NaoConsultado' }
              elseif ($falhou) { 'FalhaAtualizacao' }
              elseif ($null -eq $idade -or $idade -lt 0 -or $idade -gt $LimiteAntigoSeg) { 'Antiga' }
              elseif (-not $completo) { 'Incompleta' }
              else { 'Recente' }
    $incomp = if (-not $completo) { ' | INCOMPLETA' } else { '' }
    # rc7 — consulta RECENTE (validade de 30 min): só a hora, como na proposta visual; a data
    # continua nos estados em que o dado pode ser de outro dia (ANTIGA, falha de atualização).
    switch ($estado) {
        'NaoConsultado'    { $st = $(if ($VerificacaoInicial) { 'Ainda não consultado — use a opção 7' } else { 'Verificação inicial desativada — use a opção 7' }); $stN = 'NaoConsultado'; $stC = 'não consultada — use 7' }
        'FalhaSemDados'    { $st = ('Consulta de {0} FALHOU — sem dados' -f (& $fmtHora $Tentativa.InicioUtc -SoHora)); $stN = 'SemDado'; $stC = 'consulta FALHOU' }
        'FalhaAtualizacao' { $st = ('Atualização de {0} FALHOU — dados de {1} ({2})' -f (& $fmtHora $Tentativa.InicioUtc -SoHora), (& $fmtHora $coletaUtc), $idadeTxt); $stN = 'SemDado'; $stC = 'atualização FALHOU, dados antigos' }
        'Antiga'           { $st = ('Consulta ANTIGA: {0} ({1}; validade de {2} min vencida){3} — use 7' -f (& $fmtHora $coletaUtc), $idadeTxt, [int]($LimiteAntigoSeg / 60), $incomp); $stN = 'Atencao'; $stC = ('ANTIGA, {0}' -f $idadeTxt) }
        'Incompleta'       { $st = ('Última consulta: {0} • {1}; válida até {2} — INCOMPLETA' -f (& $fmtHora $coletaUtc -SoHora), $idadeTxt, (& $fmtHora $validaAteUtc -SoHora)); $stN = 'Atencao'; $stC = ('INCOMPLETA, {0}' -f $idadeTxt) }
        default            { $st = ('Última consulta: {0} • {1}; válida até {2}' -f (& $fmtHora $coletaUtc -SoHora), $idadeTxt, (& $fmtHora $validaAteUtc -SoHora)); $stN = 'Neutro'; $stC = $idadeTxt }
    }
    $semDados = if ($estado -eq 'FalhaSemDados') { 'SemDado' } else { 'NaoConsultado' }
    $semDadosTxt = if ($estado -eq 'FalhaSemDados') { 'Não foi possível verificar (consulta falhou)' } else { 'Não consultado — opção 7' }
    $semElev = if (-not $Administrador) { ' (sessão sem elevação)' } else { '' }

    # ---- TPM ----
    $t = if ($tem) { $Seguranca.TPM } else { $null }
    $iTpm = if (-not $t) { & $item 'TPM' 'TPM' $semDados $semDadosTxt }
            elseif ($t.ConsultaRealizada -ne $true -or "$($t.Resultado)" -eq 'ConsultaFalhou') { & $item 'TPM' 'TPM' 'SemDado' ("Não foi possível verificar$semElev") }
            else {
                $v = if ($t.Versao) { ("$($t.Versao)" -split ',')[0].Trim() } else { $null }
                $rotTpm = if ($v) { 'TPM {0}' -f $v } else { 'TPM' }   # rc7 — proposta: "TPM 2.0 | Pronto para uso"
                switch ("$($t.Resultado)") {
                    'Conforme'                   { if ($t.Conforme -eq $true -and $t.Presente -eq $true) { & $item 'TPM' $rotTpm 'Conforme' $(if ($v) { 'Pronto para uso' } else { 'Presente, pronto para uso' }) } else { & $item 'TPM' 'TPM' 'SemDado' 'Estado indeterminado' } }
                    'Ausente'                    { & $item 'TPM' 'TPM' 'Atencao' 'Ausente (não detectado pelo Windows)' }
                    'VersaoNaoConforme'          { & $item 'TPM' 'TPM' 'Atencao' ('Versão {0} (o Windows 11 exige 2.0)' -f $v) }
                    'NaoPronto'                  { if ($t.Habilitado -eq $false) { & $item 'TPM' 'TPM' 'Atencao' 'Presente, desativado' }
                                                   elseif ($t.Ativado -eq $false) { & $item 'TPM' 'TPM' 'Atencao' 'Presente, não ativado' }
                                                   else { & $item 'TPM' $rotTpm 'Atencao' $(if ($v) { 'Não pronto para uso' } else { 'Presente, não pronto para uso' }) } }
                    'PresenteVersaoDesconhecida' { & $item 'TPM' 'TPM' 'Atencao' 'Presente, versão não identificada' }
                    default                      { & $item 'TPM' 'TPM' 'SemDado' 'Estado indeterminado' }
                }
            }

    # ---- Secure Boot ----
    $s = if ($tem) { $Seguranca.SecureBoot } else { $null }
    $iSb = if (-not $s) { & $item 'SecureBoot' 'Secure Boot' $semDados $semDadosTxt }
           else {
               switch ("$($s.Resultado)") {
                   'Ativo'         { if ($s.ConsultaRealizada -eq $true -and $s.Ativo -eq $true) { & $item 'SecureBoot' 'Secure Boot' 'Conforme' 'Ativado' } else { & $item 'SecureBoot' 'Secure Boot' 'SemDado' 'Estado indeterminado' } }
                   'Desativado'    { & $item 'SecureBoot' 'Secure Boot' 'Atencao' 'Desativado' }
                   'NaoSuportado'  { & $item 'SecureBoot' 'Secure Boot' 'Atencao' 'Não suportado (firmware sem UEFI)' }
                   'SemPrivilegio' { & $item 'SecureBoot' 'Secure Boot' 'SemDado' 'Não foi possível verificar (acesso negado)' }
                   'ConsultaFalhou' { & $item 'SecureBoot' 'Secure Boot' 'SemDado' ("Não foi possível verificar$semElev") }
                   default         { & $item 'SecureBoot' 'Secure Boot' 'SemDado' 'Estado indeterminado' }
               }
           }

    # ---- certificados UEFI ----
    $c = if ($tem) { $Seguranca.CertificadosUEFI } else { $null }
    $iUefi = if (-not $c) { & $item 'CertificadosUEFI' 'Certificados UEFI' $semDados $semDadosTxt }
             elseif ($c.ConsultaRealizada -ne $true) { & $item 'CertificadosUEFI' 'Certificados UEFI' 'SemDado' ("Não foi possível verificar$semElev") }
             else {
                 $e = $c.Estado
                 $pol = if ($e.GerenciadoPorPolitica -eq $true) { ' — gerenciado por política' } else { '' }
                 switch ("$($e.Resultado)") {
                     'Atualizado'            { if ($e.Conforme -eq $true) { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Conforme' ('Atualizados (CA 2023){0}' -f $pol) } else { & $item 'CertificadosUEFI' 'Certificados UEFI' 'SemDado' 'Estado indeterminado' } }
                     'PendenteReinicio'      { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Pendente' ('Aguardando reinício{0}' -f $pol) }
                     'EmAndamento'           { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Pendente' ('Em andamento{0}' -f $pol) }
                     'NaoIniciado'           { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' ('Migração 2023 não iniciada{0}' -f $pol) }
                     'MigracaoIncompleta'    { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' ('Migração 2023 incompleta{0}' -f $pol) }
                     'BloqueadoBitLocker'    { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' 'Bloqueado pelo BitLocker (evento 1032)' }
                     'BloqueadoFirmware'     { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Falha' ('Firmware recusou (evento {0})' -f $e.UltimoEvento) }
                     'KEKOEMAusente'         { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' 'KEK do fabricante ausente (firmware OEM)' }
                     'BloqueadoPreRequisito' { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' 'Pré-requisito de certificado ausente' }
                     'Erro'                  { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Falha' ('Erro na atualização (UEFICA2023Error={0})' -f $e.Erro) }
                     default                 { & $item 'CertificadosUEFI' 'Certificados UEFI' 'SemDado' 'Estado indeterminado' }
                 }
             }
    # solicitação da opção 12 depois da coleta: o item anterior deixa de valer
    if ($SolicitacaoUEFI -and (($null -eq $coletaSeg) -or ([double]$SolicitacaoUEFI.TentadaEmSeg -gt $coletaSeg))) {
        $iUefi = if ($SolicitacaoUEFI.Registrada -eq $true) {
                     if ("$($SolicitacaoUEFI.Resultado)" -eq 'PendenteReinicio') { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Pendente' 'Solicitado; aguarda reinício — confirme na 7' }
                     else { & $item 'CertificadosUEFI' 'Certificados UEFI' 'Pendente' 'Solicitado; não confirmado — confirme na 7' }
                 } else { & $item 'CertificadosUEFI' 'Certificados UEFI' 'SemDado' 'Opção 12 interrompida; estado incerto — use 7' }
    }

    # ---- complementares ----
    $comp = @()
    $d = if ($props -contains 'Disco') { $Seguranca.Disco } else { $null }
    if ($d) {
        $rot = 'Disco {0}' -f $d.Unidade
        $comp += if ($d.Erro) { & $item 'Disco' $rot 'SemDado' 'Não foi possível verificar' $true }
                 elseif ($d.Percentual -lt 10) { & $item 'Disco' $rot 'Atencao' ('{0} livres ({1}%) — pouco espaço' -f (Format-Bytes $d.Livre), $d.Percentual) $true }
                 else { & $item 'Disco' $rot 'Info' ('{0} livres de {1} ({2}%)' -f (Format-Bytes $d.Livre), (Format-Bytes $d.Total), $d.Percentual) $true }
    }
    $comp += if (-not $Hora) { & $item 'Relogio' 'Data e hora' 'NaoConsultado' 'Não sincronizado nesta execução (opção 8)' $true }
             elseif ($Hora.Simulado -eq $true) { & $item 'Relogio' 'Data e hora' 'Info' 'Sincronização apenas simulada' $true }
             elseif ($Hora.Realizado -eq $true) {
                 $hh = '?'; try { $hh = ([datetime]::Parse("$($Hora.Fim)", [Globalization.CultureInfo]::InvariantCulture)).ToString('HH:mm') } catch { }
                 $fonte = ("$($Hora.FonteDepois)" -replace ',0x[0-9A-Fa-f]+$', '')
                 & $item 'Relogio' 'Data e hora' 'Conforme' ('Sincronizado às {0} ({1})' -f $hh, $fonte) $true
             }
             elseif ($Hora.Tentado -ne $true) { & $item 'Relogio' 'Data e hora' 'Atencao' 'Não sincronizado (requer administrador)' $true }
             else { & $item 'Relogio' 'Data e hora' 'Atencao' 'Sincronização não confirmada (ver log)' $true }

    # Dado ANTIGO ou de antes de uma atualização que FALHOU (rc3):
    #   - conformidade antiga NÃO é [OK]: vira [ANTERIOR] (cor padrão), porque
    #     não está comprovada agora;
    #   - problema antigo MANTÉM o marcador ([AVISO], [PENDENTE], [FALHA],
    #     [SEM DADO]) — um alerta não some por envelhecer;
    #   - todo item da coleta antiga diz "(anterior)"; o título dá o horário.
    # (Data e hora não vem desta coleta: tem horário próprio e não muda.)
    if ($estado -in @('Antiga', 'FalhaAtualizacao')) {
        foreach ($i in @($iTpm, $iSb, $iUefi)) {
            if ($i.Nivel -eq 'Conforme') { $i.Nivel = 'Anterior'; $i.Marcador = $Script:PainelMarcadores['Anterior'] }
            $i.Texto = '{0} (anterior)' -f $i.Texto
        }
    }
    return [pscustomobject]@{
        Titulo = 'Segurança do sistema'; Estado = $estado; Status = $st; StatusNivel = $stN; StatusCurto = $stC
        Itens = @($iTpm, $iSb, $iUefi); Complementares = @($comp)
        Dica = '7: nova consulta e detalhes. Nenhuma atualização é iniciada pelo painel.'
        ColetadoEmUtc = $coletaUtc; IdadeSeg = $idade; Completo = $completo
        Rodada = $(if ($props -contains 'Rodada') { $Seguranca.Rodada } else { $null })
    }
}

function ConvertTo-IdentidadeSessao {
    <#
      PURA (rc4): dados brutos -> identidade da SESSÃO e de EXECUÇÃO com
      status explícito. Sessão:
        Verificada     WTS respondeu para a sessão DO PROCESSO com usuário;
        NaoDisponivel  sessão 0 (serviços, tarefa sem usuário interativo) ou
                       sessão sem usuário conectado;
        Falha          sessão do processo desconhecida, erro WTS ou resposta de
                       OUTRA sessão (descartada — nada é misturado).
      Execução: token efetivo (Verificada/Falha). A conta é exibida como veio
      (domínio/autoridade\usuário): conta local = nome do computador; Entra =
      AzureAD\...; nada é deduzido do domínio da máquina nem de variáveis de
      ambiente. Mesma = as duas verificadas e com a mesma conta.
    #>
    param($SessionId, $Wts, $Token, [double]$ColetadaEmSeg = 0, $ColetadaEmUtc = $null)
    $estados = @{ 0 = 'ativa'; 1 = 'conectada'; 2 = 'consultando'; 3 = 'sombra'; 4 = 'desconectada'; 5 = 'ociosa'; 6 = 'escutando'; 7 = 'reiniciando'; 8 = 'inativa'; 9 = 'iniciando' }
    $protocolos = @{ 0 = 'console'; 1 = 'ICA'; 2 = 'RDP' }
    $sess = [ordered]@{ Status = 'Falha'; Conta = $null; Usuario = $null; Dominio = $null; SessionId = $SessionId; Estacao = $null
                        Estado = $null; Protocolo = $null; Origem = 'WTS'; Motivo = $null }
    if ($null -eq $SessionId) { $sess.Motivo = 'sessão do processo não identificada' }
    elseif ([int]$SessionId -eq 0) { $sess.Status = 'NaoDisponivel'; $sess.Motivo = 'processo na sessão 0 (serviços): sem sessão interativa associada' }
    elseif (-not $Wts) { $sess.Motivo = 'consulta WTS não realizada' }
    elseif ($null -eq $Wts.SessionId -or [int]$Wts.SessionId -ne [int]$SessionId) { $sess.Motivo = ('resposta WTS de outra sessão ({0}) descartada' -f $Wts.SessionId) }
    elseif ($Wts.Erro) { $sess.Motivo = ('consulta WTS falhou: {0}' -f $Wts.Erro) }
    elseif (-not "$($Wts.Usuario)".Trim()) { $sess.Status = 'NaoDisponivel'; $sess.Motivo = 'sessão sem usuário conectado' }
    else {
        $sess.Status = 'Verificada'; $sess.Usuario = "$($Wts.Usuario)"; $sess.Dominio = "$($Wts.Dominio)"
        $sess.Conta = if ("$($Wts.Dominio)".Trim()) { '{0}\{1}' -f $Wts.Dominio, $Wts.Usuario } else { "$($Wts.Usuario)" }
        $sess.Motivo = 'consulta WTS da sessão do processo'
    }
    if ($Wts -and $sess.Status -ne 'Falha') {
        $sess.Estacao = $Wts.Estacao
        if ($null -ne $Wts.EstadoConexao -and $estados.ContainsKey([int]$Wts.EstadoConexao)) { $sess.Estado = $estados[[int]$Wts.EstadoConexao] }
        if ($null -ne $Wts.Protocolo -and $protocolos.ContainsKey([int]$Wts.Protocolo)) { $sess.Protocolo = $protocolos[[int]$Wts.Protocolo] }
    }
    $exe = [ordered]@{ Status = 'Falha'; Conta = $null; Sid = $null; EhSistema = $false; Representacao = $false; Origem = 'Token'; Motivo = $null }
    if (-not $Token) { $exe.Motivo = 'token não consultado' }
    elseif ($Token.Erro -or -not "$($Token.Conta)".Trim()) { $exe.Motivo = $(if ($Token.Erro) { 'consulta do token falhou: {0}' -f $Token.Erro } else { 'token sem nome de conta' }) }
    else { $exe.Status = 'Verificada'; $exe.Conta = "$($Token.Conta)"; $exe.Sid = $Token.Sid; $exe.EhSistema = [bool]$Token.EhSistema; $exe.Representacao = [bool]$Token.Representacao; $exe.Motivo = 'token efetivo do processo' }
    $mesma = ($sess.Status -eq 'Verificada') -and ($exe.Status -eq 'Verificada') -and ("$($sess.Conta)" -ieq "$($exe.Conta)")
    return [pscustomobject]@{ SessionIdProcesso = $SessionId; Sessao = [pscustomobject]$sess; Execucao = [pscustomobject]$exe; Mesma = $mesma
                              ColetadaEmSeg = $ColetadaEmSeg; ColetadaEmUtc = $ColetadaEmUtc }
}

function Get-ModeloIdentidade {
    <#
      PURA (rc4): identidade -> linhas do cabeçalho (rótulo, conta, nível) e o
      privilégio do TOKEN. Contas nunca são cortadas: o desenho quebra a linha.
        mesma conta      "Usuário (sessão e execução): D\u | Administrador"
        contas diferentes "Usuário da sessão: D\u" + "Executando como: D\x | ..."
        sem sessão        "Sessão interativa: não disponível" + execução
        falha             "... Não identificado"
    #>
    param($Identidade, [bool]$Administrador)
    $priv = [pscustomobject]@{ Texto = $(if ($Administrador) { 'Administrador' } else { 'Sem elevação' }); Nivel = $(if ($Administrador) { 'Info' } else { 'Atencao' }) }
    $linha = { param($Rotulo, $Valor, $Nivel, $ComPriv = $false) [pscustomobject]@{ Rotulo = $Rotulo; Valor = $Valor; Nivel = $Nivel; Privilegio = $(if ($ComPriv) { $priv } else { $null }) } }
    if (-not $Identidade) { return @(& $linha 'Usuário:' 'não consultado (use a opção 7)' 'NaoConsultado' $true) }
    $s = $Identidade.Sessao; $e = $Identidade.Execucao
    $contaExe = if ($e.Status -eq 'Verificada') { '{0}{1}' -f $e.Conta, $(if ($e.Representacao) { ' (representação)' } else { '' }) } else { 'Não identificado' }
    $nivelExe = if ($e.Status -eq 'Verificada') { 'Info' } else { 'SemDado' }
    if ($Identidade.Mesma -and -not $e.Representacao) { return @(& $linha 'Usuário (sessão e execução):' $s.Conta 'Info' $true) }
    $l1 = switch ($s.Status) {
        'Verificada'    { & $linha 'Usuário da sessão:' $s.Conta 'Info' }
        'NaoDisponivel' { & $linha 'Sessão interativa:' 'não disponível' 'Info' }
        default         { & $linha 'Usuário da sessão:' 'Não identificado' 'SemDado' }
    }
    return @($l1, (& $linha 'Executando como:' $contaExe $nivelExe $true))
}

function ConvertTo-CampoIP {
    <#
      PURA (rc8): endereços IP coletados -> campo curto do cabeçalho.
        "IP 192.168.0.10"         um endereço
        "IP 192.168.0.10 (+1)"    vários (lista completa nos detalhes, opção 7)
        "IP 169.254.3.4 (APIPA)"  só endereço automático (sem DHCP)
        "IP não disponível"       nenhuma interface ativa com IPv4
        "IP não verificado"       coleta falhou ou não feita
    #>
    param($Enderecos)
    if (-not $Enderecos -or $Enderecos.Consultado -ne $true) { return [pscustomobject]@{ Texto = 'IP não verificado'; Nivel = 'NaoConsultado'; Opcional = $true } }
    $l = @(@($Enderecos.Enderecos) | Where-Object { $_ -and "$($_.Endereco)" })
    if ($l.Count -eq 0) { return [pscustomobject]@{ Texto = 'IP não disponível'; Nivel = 'Atencao'; Opcional = $true } }
    $t = 'IP {0}{1}{2}' -f $l[0].Endereco, $(if ($l[0].Apipa) { ' (APIPA)' } else { '' }), $(if ($l.Count -gt 1) { ' (+{0}: ver 7)' -f ($l.Count - 1) } else { '' })
    return [pscustomobject]@{ Texto = $t; Nivel = $(if ($l[0].Apipa) { 'Atencao' } else { 'Info' }); Opcional = $true }   # Opcional: sai só no cabeçalho de uma linha
}

function Get-ModeloCabecalho {
    <#
      PURA (rc2; rc4): cabeçalho em blocos — (1) título e versão; (2)
      computador | Windows | interface [| modo]; (3) identidade da sessão e de
      execução, com o privilégio do TOKEN; (4) alertas ([SIMULADO],
      configuração degradada). Build e caminho completo do log saem da tela
      principal e ficam nos detalhes (opção 7).
    #>
    param([string]$AppNome, [string]$Versao, $Ambiente, [string]$Modo, [string]$Interface, [bool]$Simulacao, [bool]$ConfigDegradada, [string]$LogFile, $Identidade = $null,
          # rc6 — situação da última consulta AD (Estado.PoliticaInativosAD) e relógio monotônico atual
          $ConsultaAD = $null, [double]$AgoraSeg = 0)
    $adm = [bool]$Ambiente.Administrador
    $modoTxt = switch ($Modo) { 'Simulacao' { 'Simulação' } 'Interativo' { '' } '' { '' } default { "$Modo" } }
    # rc7 — proposta visual: "v<versão> • Interface técnica" à direita do título e
    # "Windows 11 | PC-EXEMPLO | Administrador" na 2ª linha (o privilégio é do
    # token do processo; "Executando como" logo abaixo diz de quem é o token).
    $intTxt = if ($Interface -eq 'Domestico') { 'Interface doméstica' } else { 'Interface técnica' }
    $campos = @(
        [pscustomobject]@{ Texto = "$($Ambiente.Geracao)"; Nivel = 'Info' }
        [pscustomobject]@{ Texto = "$($Ambiente.Computador)"; Nivel = 'Info' }
    )
    # rc8 — IP da máquina (pedido do solicitante), coletado na inicialização e na
    # opção 7; o redesenho só lê. Sem coleta (propriedade ausente), nada é mostrado.
    if ($Ambiente -and $Ambiente.PSObject.Properties['EnderecosIP']) { $campos += (ConvertTo-CampoIP $Ambiente.EnderecosIP) }
    $campos += [pscustomobject]@{ Texto = $(if ($adm) { 'Administrador' } else { 'Sem elevação' }); Nivel = $(if ($adm) { 'Info' } else { 'Atencao' }) }
    if ($modoTxt) { $campos += [pscustomobject]@{ Texto = $modoTxt; Nivel = 'Info' } }
    $marcas = @(); if ($Simulacao) { $marcas += [pscustomobject]@{ Texto = '[SIMULADO] nada será alterado (WhatIf)'; Nivel = 'Atencao' } }
    $avisos = @(); if ($ConfigDegradada) { $avisos += [pscustomobject]@{ Texto = '[AVISO] Configuração inválida: operações destrutivas bloqueadas'; Nivel = 'Atencao' } }
    $nomeLog = if ($LogFile) { [IO.Path]::GetFileName($LogFile) } else { $null }
    $build = if ($Ambiente.Build) { ' build {0}' -f $Ambiente.Build } else { '' }
    # rc6 — título em caixa normal (menos maiúsculas); contexto da identidade em linha própria
    # 7.5 — título "Manutenção Windows 7.5" (versão curta); a versão completa fica à direita
    $verCurta = if ("$Versao" -match '^(\d+)\.(\d+)') { '{0}.{1}' -f $Matches[1], $Matches[2] } else { "$Versao" }
    return [pscustomobject]@{ Titulo = $AppNome; TituloExibicao = ('{0} {1}' -f $AppNome, $verCurta); Versao = ('v{0}' -f $Versao); InterfaceTexto = $intTxt; Campos = $campos
                              PrivilegioNosCampos = $true   # rc7 — as linhas de identidade não repetem o privilégio
                              Identidade = @(Get-ModeloIdentidade -Identidade $Identidade -Administrador $adm)
                              Contexto = (Get-ModeloContextoIdentidade -Identidade $Identidade -Ambiente $Ambiente -ConsultaAD $ConsultaAD -AgoraSeg $AgoraSeg)
                              Marcas = $marcas; Avisos = $avisos
                              LogNome = $nomeLog; LogCompleto = $LogFile; Computador = "$($Ambiente.Computador)"; Administrador = $adm
                              Sistema = ('{0}{1}{2}' -f $Ambiente.Geracao, $build, $(if ($Ambiente.SO) { ' — {0}' -f $Ambiente.SO } else { '' })) }
}

function Get-ModeloContextoIdentidade {
    <#
      PURA (rc6): contexto legível da identidade, SEM deduções:
        Autoridade  domínio/autoridade da conta da SESSÃO, como o WTS informou
                    (NetBIOS); conta local = nome do computador "(conta local)";
                    AzureAD = Microsoft Entra ID; sessão 0 = sem sessão interativa;
        Computador  ingresso da MÁQUINA pela coleta real: AD <nome DNS do
                    Win32_ComputerSystem>, Entra, híbrido, grupo de trabalho —
                    nunca um FQDN montado a partir do NetBIOS;
        ConsultaAD  resultado da ÚLTIMA avaliação explícita (opção 13): não
                    consultada, completa, parcial, indisponível ou falha — nunca
                    inferida pela sessão WTS, por logon em cache nem pelo ingresso.
      Só exibição: nenhuma autorização usa este modelo.
    #>
    param($Identidade, $Ambiente, $ConsultaAD = $null, [double]$AgoraSeg = 0)
    $bloco = { param($Chave, $Rotulo, $RotuloCurto, $Valor, $Nivel, [bool]$Redundante = $false)
        [pscustomobject]@{ Chave = $Chave; Rotulo = $Rotulo; RotuloCurto = $RotuloCurto; Valor = "$Valor"; Nivel = $Nivel; Redundante = $Redundante } }
    # 1) autoridade da sessão
    $s = if ($Identidade) { $Identidade.Sessao } else { $null }
    $computador = if ($Ambiente) { "$($Ambiente.Computador)" } else { '' }
    $aut = if (-not $s) { & $bloco 'Autoridade' 'Domínio/autoridade:' 'Autoridade:' 'não consultada' 'NaoConsultado' }
           elseif ($s.Status -eq 'NaoDisponivel') { & $bloco 'Autoridade' 'Domínio/autoridade:' 'Autoridade:' 'sem sessão interativa' 'Info' $true }
           elseif ($s.Status -ne 'Verificada') { & $bloco 'Autoridade' 'Domínio/autoridade:' 'Autoridade:' 'Não identificado' 'SemDado' }
           else {
               $d = "$($s.Dominio)".Trim()
               $local = ($computador -and $d -ieq $computador)
               $txt = if (-not $d) { 'não informada pela sessão' }
                      elseif ($local) { '{0} (conta local)' -f $d }
                      elseif ($d -ieq 'AzureAD') { 'AzureAD (Microsoft Entra ID)' }
                      else { $d }
               # Redundante = o domínio já é o prefixo visível da conta ("EMPRESA\maria"):
               # nas telas compactas ele sai; conta local e Entra sempre aparecem.
               $redund = [bool]$d -and -not $local -and ($d -ine 'AzureAD') -and ("$($s.Conta)" -like ('{0}\*' -f $d))
               & $bloco 'Autoridade' 'Domínio/autoridade:' 'Autoridade:' $txt 'Info' $redund
           }
    # 2) ingresso do computador (coleta real)
    $verif = $Ambiente -and (($Ambiente.IngressoVerificado -eq $true) -or ($Ambiente.PartOfDomain -eq $true) -or ($Ambiente.EntraJoined -eq $true))
    $ing = if (-not $verif) { 'ingresso não verificado' }
           elseif ($Ambiente.PartOfDomain -eq $true -and $Ambiente.EntraJoined -eq $true) { 'híbrido: AD {0} + Entra ID' -f $(if ("$($Ambiente.DominioDNS)") { $Ambiente.DominioDNS } else { '(DNS não informado)' }) }
           elseif ($Ambiente.PartOfDomain -eq $true) { 'AD {0}' -f $(if ("$($Ambiente.DominioDNS)") { $Ambiente.DominioDNS } else { '(DNS não informado)' }) }
           elseif ($Ambiente.EntraJoined -eq $true) { 'Microsoft Entra ID' }
           else { 'grupo de trabalho{0}' -f $(if ("$($Ambiente.Workgroup)") { " $($Ambiente.Workgroup)" } else { '' }) }
    $maq = & $bloco 'Computador' 'Computador:' 'Máquina:' $ing $(if ($verif) { 'Info' } else { 'SemDado' })
    # 3) consulta AD (última avaliação explícita)
    $idade = ''
    if ($ConsultaAD -and $null -ne $ConsultaAD.ColetadaEmSeg -and $AgoraSeg -gt 0) {
        $seg = $AgoraSeg - [double]$ConsultaAD.ColetadaEmSeg
        if ($seg -ge 0) { $idade = ' ({0})' -f (Format-IdadeTexto $seg) }
    }
    $cad = if (-not $ConsultaAD) { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' 'não feita' 'NaoConsultado' }
           else {
               switch ("$($ConsultaAD.StatusConsultaAD)") {
                   'Completa'     { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('completa{0}' -f $idade) 'Info' }
                   'Parcial'      { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('PARCIAL{0} — perfis preservados' -f $idade) 'Atencao' }
                   'Indisponivel' { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('indisponível{0} — perfis preservados' -f $idade) 'Atencao' }
                   'Falha'        { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('FALHOU{0} — perfis preservados' -f $idade) 'Atencao' }
                   default        { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('não feita{0}' -f $idade) 'NaoConsultado' }
               }
           }
    # Máquina VERIFICADA fora do AD e nenhuma consulta feita: o bloco da
    # consulta AD fica só nos detalhes (opção 7) — no cabeçalho ele não
    # informaria nada e custaria uma linha. Ingresso desconhecido o mantém.
    $mostrarAD = [bool]$ConsultaAD -or (-not $verif) -or ($Ambiente.PartOfDomain -eq $true)
    if ($mostrarAD) { return @($aut, $maq, $cad) }
    return @($aut, $maq)
}

function Add-LinhasContexto {
    <#
      PURA (rc6): linha(s) de contexto do cabeçalho. Rótulos completos quando a
      linha cabe; senão rótulos curtos; se ainda não couber, os blocos quebram
      em linhas (o valor nunca é cortado).
    #>
    param([System.Collections.ArrayList]$Destino, $Blocos, [int]$Largura = 80, [switch]$Compacto)
    # -Compacto (telas apertadas): omite só o bloco REDUNDANTE com o que já está
    # visível na linha da identidade (ex.: "EMPRESA" de "EMPRESA\maria").
    $itens = @(@($Blocos) | Where-Object { $_ -and -not ($Compacto -and $_.Redundante -eq $true) })
    if ($itens.Count -eq 0) { return }
    $monta = { param([bool]$Curto)
        @($itens | ForEach-Object {
            $cor = if ($_.Nivel -in @('Info', 'NaoConsultado')) { 'Padrao' } else { Get-CorNivel $_.Nivel }
            ,@((New-SegmentoTela ('{0} ' -f $(if ($Curto) { $_.RotuloCurto } else { $_.Rotulo })) 'Padrao'), (New-SegmentoTela $_.Valor $cor)) }) }
    $completo = @(& $monta $false)
    $tamCompleto = 1 + (@($completo | ForEach-Object { Get-LarguraExibicao (Get-TextoLinhaTela $_) }) | Measure-Object -Sum).Sum + 3 * ($completo.Count - 1)
    $blocos = if ($tamCompleto -le ($Largura - 1)) { $completo } else { @(& $monta $true) }
    Add-LinhaFluida -Destino $Destino -Blocos $blocos -Largura $Largura -Separador ' | '
}

function Split-TelaEmPaginas {
    <#
      PURA (rc6): quando a tela não cabe na janela, divide o conteúdo em
      PÁGINAS de no máximo Altura-1 linhas (o prompt fica na última). O
      cabeçalho (identidade, contexto, alertas) e a mensagem são FIXOS em
      toda página; o rodapé de cada página diz como navegar e que todos os
      números continuam valendo. Nada é omitido: o conjunto das páginas
      contém todas as linhas.
    #>
    param([object[]]$Linhas, [int]$Fixas = 0, [object[]]$Mensagem = @(), [int]$Altura = 25, [int]$Largura = 80)
    $todas = @($Linhas)
    $fix = if ($Fixas -gt 0) { @($todas | Select-Object -First $Fixas) } else { @() }
    $resto = @($todas | Select-Object -Skip ([Math]::Max(0, $Fixas)))
    $msg = @($Mensagem)
    $rodTmp = New-Object System.Collections.ArrayList
    Add-LinhasQuebradas -Destino $rodTmp -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto '[Página 9/9] P próxima · A anterior · 0 sai · as opções 1–14 valem em qualquer página' -Cor 'Yellow' -Largura $Largura -Recuo 3
    $nRod = $rodTmp.Count
    $porPag = ($Altura - 1) - $fix.Count - $msg.Count - $nRod
    if ($porPag -lt 3) { $fix = @(); $porPag = ($Altura - 1) - $msg.Count - $nRod }   # cabeçalho não cabe: páginas sem as fixas
    if ($porPag -lt 1) { $porPag = 1 }
    $n = [int][Math]::Max(1, [Math]::Ceiling($resto.Count / [double]$porPag))
    $paginas = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $n; $i++) {
        $p = New-Object System.Collections.ArrayList
        foreach ($x in $fix) { [void]$p.Add($x) }
        foreach ($x in @($resto | Select-Object -Skip ($i * $porPag) -First $porPag)) { [void]$p.Add($x) }
        foreach ($x in $msg) { [void]$p.Add($x) }
        Add-LinhasQuebradas -Destino $p -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página {0}/{1}] P próxima · A anterior · 0 sai · as opções 1–14 valem em qualquer página' -f ($i + 1), $n) -Cor 'Yellow' -Largura $Largura -Recuo 3
        [void]$paginas.Add($p)
    }
    return ,$paginas
}

function Add-LinhasIdentidade {
    <#
      PURA (rc4): linhas de identidade do cabeçalho. Numa linha quando cabe
      ("Rótulo conta | privilégio"); senão o rótulo, a conta QUEBRADA por
      largura de exibição (nunca cortada nem abreviada) e o privilégio abaixo.
    #>
    param([System.Collections.ArrayList]$Destino, $Linhas, [int]$Largura = 80, [switch]$SemPrivilegio)
    foreach ($ln in @($Linhas)) {
        if (-not $ln) { continue }
        $val = "$($ln.Valor)"; $rot = "$($ln.Rotulo) "
        $corVal = if ($ln.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $ln.Nivel }
        $segPriv = @()
        if ($ln.Privilegio -and -not $SemPrivilegio) { $segPriv = @((New-SegmentoTela ' | ' 'Padrao'), (New-SegmentoTela $ln.Privilegio.Texto $(if ($ln.Privilegio.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $ln.Privilegio.Nivel }))) }
        $tam = 1 + $rot.Length + (Get-LarguraExibicao $val) + (Get-TextoLinhaTela $segPriv).Length
        if ($tam -le ($Largura - 1)) {
            Add-LinhaTela -Destino $Destino -Segmentos (@((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela $rot 'Padrao'), (New-SegmentoTela $val $corVal)) + $segPriv)
            continue
        }
        if ((1 + $rot.Length) -le ($Largura - 1 - 8)) {
            Add-LinhasQuebradas -Destino $Destino -Prefixo @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela $rot 'Padrao')) -Texto $val -Cor $corVal -Largura $Largura -Recuo 3
        } else {
            # janela muito estreita: o próprio rótulo é quebrado; a conta vem abaixo, inteira
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $rot.Trim() -Cor 'Padrao' -Largura $Largura -Recuo 1
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $val -Cor $corVal -Largura $Largura -Recuo 3
        }
        if ($segPriv.Count) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $segPriv[1].T -Cor $segPriv[1].C -Largura $Largura -Recuo 3 }
    }
}

function Add-LinhasCabecalho {
    <#
      PURA (rc4): cabeçalho — título à esquerda e versão à direita; computador
      | Windows | interface; identidade e privilégio; alertas em linhas
      próprias. -UmaLinha junta título e computador (a identidade e os alertas
      NUNCA são omitidos); -ComLog acrescenta o nome curto do log.
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$UmaLinha, [switch]$ComLog, [switch]$ContextoCompacto)
    $tit = if ($Modelo.TituloExibicao) { "$($Modelo.TituloExibicao)" } else { "$($Modelo.Titulo)" }
    $ver = "$($Modelo.Versao)"
    # rc7 — proposta visual: título (ciano) à esquerda; "v<versão> • Interface técnica" à direita
    $dir = if ($Modelo.PSObject.Properties['InterfaceTexto'] -and $Modelo.InterfaceTexto) { '{0} • {1}' -f $ver, $Modelo.InterfaceTexto } else { $ver }
    $privCampos = [bool]($Modelo.PSObject.Properties['PrivilegioNosCampos'] -and $Modelo.PrivilegioNosCampos)
    $campos = @($Modelo.Campos | ForEach-Object { ,@(New-SegmentoTela $_.Texto $(if ($_.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $_.Nivel })) })
    if ($UmaLinha) {
        # título (já com a versão curta) e os campos (computador e PRIVILÉGIO nunca somem)
        $blocosUma = @(,@(New-SegmentoTela $(if ($Modelo.TituloExibicao) { $tit } else { '{0} {1}' -f $tit, $ver }) 'Cyan'))
        # rc8 — o IP (campo Opcional) sai só nesta linha única do nível mais compacto; continua na opção 7
        if ($privCampos) { $blocosUma += @($Modelo.Campos | Select-Object -Skip 1 | Where-Object { -not ($_.PSObject.Properties['Opcional'] -and $_.Opcional) } | ForEach-Object { ,@(New-SegmentoTela $_.Texto $(if ($_.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $_.Nivel })) }) }
        else { $blocosUma += ,@(New-SegmentoTela $Modelo.Computador 'Padrao') }
        Add-LinhaFluida -Destino $Destino -Blocos $blocosUma -Largura $Largura -Separador ' | '
    } else {
        $livre = ($Largura - 1) - 1 - $tit.Length - $dir.Length
        if ($livre -ge 2) {
            Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ' * $livre) 'Padrao'), (New-SegmentoTela $dir 'Padrao'))
        } else {
            Add-LinhaFluida -Destino $Destino -Blocos @(,@(New-SegmentoTela $tit 'Cyan'), ,@(New-SegmentoTela $dir 'Padrao')) -Largura $Largura -Separador ' '
        }
        Add-LinhaFluida -Destino $Destino -Blocos $campos -Largura $Largura -Separador ' | '
    }
    Add-LinhasIdentidade -Destino $Destino -Linhas $Modelo.Identidade -Largura $Largura -SemPrivilegio:$privCampos
    if ($Modelo.PSObject.Properties['Contexto'] -and $Modelo.Contexto) { Add-LinhasContexto -Destino $Destino -Blocos $Modelo.Contexto -Largura $Largura -Compacto:$ContextoCompacto }   # rc6
    foreach ($a in @($Modelo.Marcas) + @($Modelo.Avisos)) { if ($a) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $a.Texto -Cor (Get-CorNivel $a.Nivel) -Largura $Largura -Recuo 3 } }
    if ($ComLog) {
        $t = if ($Modelo.LogNome) { 'Log: {0}' -f $Modelo.LogNome } else { 'Log: indisponível' }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $t -Cor 'Padrao' -Largura $Largura -Recuo 3
    }
}

function Get-ModeloMenuTecnico {
    <#
      PURA (rc2): opções 0–14 com numeração e despachos INALTERADOS, rótulos
      curtos e motivo legível de indisponibilidade. O motivo é informativo:
      cada executor continua fazendo TODAS as próprias verificações.
      rc3: cada nota tem Texto (completo) e TextoCurto (1º motivo + "(+N)");
      o desenho usa o curto quando o completo não cabe na coluna, para que a
      nota nunca continue numa linha ao lado das ações da outra coluna.
    #>
    # rc6: a opção 13 descreve a política Inativos9MesesAD (-AutorizacaoAD,
    # -SemBackupAD). -Autorizacao365 continua aceito por compatibilidade, mas a
    # política 365 (depreciada) saiu do menu e não é mais exibida.
    param([bool]$Administrador, [bool]$PermitirUEFI, [bool]$Simulacao, $Autorizacao365, $AutorizacaoManual, $AutorizacaoAD = $null, [bool]$SemBackupAD = $false,
          # 7.5 — autorização das três regras (Local180, AD9Meses, Local365) para a opção 5
          $AutorizacoesPoliticas = $null)
    $it = { param($N, $Texto, [bool]$Adm = $false, $Nota = $null) [pscustomobject]@{ Numero = $N; Texto = $Texto; RequerAdm = $Adm; Nota = $Nota; Destaque = ($N -eq '7') } }   # rc7 — 7 (consulta) em destaque, como na proposta
    $novaNota = { param($Marcador, $Nivel, [string[]]$Motivos)
        # rc7 — proposta visual: nota começa em maiúscula ("[BLOQUEADO] Trava global ativa")
        if ($Motivos.Count -and "$($Motivos[0])") { $Motivos[0] = "$($Motivos[0])".Substring(0, 1).ToUpperInvariant() + "$($Motivos[0])".Substring(1) }
        $txt = ($Motivos -join ' + ')
        # 7.5 — nada de "(+N)" ambíguo: o texto curto diz ONDE estão os demais motivos
        $curto = if ($Motivos.Count -gt 1) { '{0} (+{1}: ver 7)' -f $Motivos[0], ($Motivos.Count - 1) } else { $txt }
        [pscustomobject]@{ Marcador = $Marcador; Nivel = $Nivel; Texto = $txt; TextoCurto = $curto } }
    $semAdm = -not $Administrador

    # 7.5 — opção 5: políticas de perfis (submenu). A nota diz se ela SÓ AVALIA ou pode remover.
    $t5 = 'Perfis inativos — políticas'
    $n5 = $null
    if ($AutorizacoesPoliticas) {
        $habs = @(foreach ($k in 'Local180', 'AD9Meses', 'Local365') { if ($AutorizacoesPoliticas.$k -and $AutorizacoesPoliticas.$k.Autorizado -eq $true) { $k } })
        if ($Simulacao) { $n5 = & $novaNota '[SIMULADO]' 'Info' @('só registra o que faria') }
        elseif ($habs.Count -eq 0) {
            $m5 = @(ConvertTo-MotivosCurtos -Motivos @(foreach ($k in 'Local180', 'AD9Meses', 'Local365') { @($AutorizacoesPoliticas.$k.Motivos) }))
            # "só avalia" vem PRIMEIRO: é o que sobra na forma curta (o que a opção faz nunca some)
            $n5 = & $novaNota '[BLOQUEADO]' 'Atencao' $(if ($m5.Count) { @('só avalia') + @($m5) } else { @('só avalia', 'exclusão bloqueada') })
        } else {
            $rot = @{ Local180 = '>180d local com backup'; AD9Meses = 'AD >9m SEM BACKUP'; Local365 = '>365d SEM BACKUP' }
            $n5 = & $novaNota '[HABILITADA]' 'Atencao' @(@($habs | ForEach-Object { $rot[$_] }) + @('exige EXCLUIR <n>'))
        }
    }

    $n12 = if (-not $PermitirUEFI) { & $novaNota '[BLOQUEADO]' 'Atencao' @('desativado na configuração') }
           elseif ($Simulacao) { & $novaNota '[SIMULADO]' 'Info' @('só registra o que faria') }
           else { $null }

    $m13 = @(); if ($AutorizacaoAD) { $m13 = @(ConvertTo-MotivosCurtos -Motivos $AutorizacaoAD.Motivos) }
    $n13 = if (-not $AutorizacaoAD -or $AutorizacaoAD.Autorizado -ne $true) { & $novaNota '[BLOQUEADO]' 'Atencao' $(if ($m13.Count) { @('só avalia') + @($m13) } else { @('só avalia', 'autorização não verificada') }) }   # 7.5 — 'só avalia' primeiro (sobra na forma curta)
           elseif ($Simulacao) { & $novaNota '[SIMULADO]' 'Info' @('só registra o que faria') }
           elseif ($SemBackupAD) { & $novaNota '[HABILITADA]' 'Atencao' @('SEM BACKUP', 'exige EXCLUIR <n>') }
           else { & $novaNota '[HABILITADA]' 'Atencao' @('com backup; exige EXCLUIR <n>') }

    # rc7 — rótulos da proposta visual (Proposta-painel-principal.svg); a 13 continua
    # descrevendo a política AD da rc6 (a proposta é anterior a ela).
    $g1 = @((& $it '1' 'Manutenção rápida'), (& $it '2' 'Manutenção completa — sem exclusão'), (& $it '3' 'Limpar temporários'),
            (& $it '4' 'Limpar navegadores'), (& $it '5' $t5 $true $n5), (& $it '6' 'Auditoria do sistema'),
            (& $it '7' 'Atualizar diagnóstico / detalhes'), (& $it '8' 'Sincronizar data e hora' $true), (& $it '9' 'Simular operação'))
    $g2 = @((& $it '10' 'Configurações'), (& $it '11' 'Verificar e reparar o Windows' $true), (& $it '12' 'Atualizar certificados UEFI' $true $n12),
            (& $it '13' 'AD >9 meses — avaliar/remover' $true $n13), (& $it '14' 'Agendar reparo no próximo início' $true), (& $it '0' 'Sair'))
    return [pscustomobject]@{
        # rc6 — títulos em caixa normal (menos maiúsculas); a cor ciano continua marcando os títulos
        Grupos = @([pscustomobject]@{ Titulo = 'Manutenção e diagnóstico'; Itens = $g1 }, [pscustomobject]@{ Titulo = 'Configuração e operações avançadas'; Itens = $g2 })
        SemAdm = $semAdm
        Legenda = $(if ($semAdm) { '[ADM] requer administrador — esta sessão está sem elevação' } else { $null })
    }
}

function Add-LinhaTela {
    <# PURA: acrescenta uma linha (lista de segmentos) ao destino. #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Segmentos = @())
    [void]$Destino.Add([object[]]@(@($Segmentos) | Where-Object { $null -ne $_ }))
}

function Add-LinhasQuebradas {
    <# PURA: texto quebrado por palavra; 1ª linha com -Prefixo, demais com recuo. #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Prefixo = @(), [string]$Texto, [string]$Cor = 'Padrao', [int]$Largura = 80, [int]$Recuo = -1)
    $lp = (Get-TextoLinhaTela $Prefixo).Length
    if ($Recuo -lt 0) { $Recuo = $lp }
    # Janela estreita demais para prefixo + texto (ex.: 40 colunas com o
    # prefixo de 30 do painel): o prefixo ocupa uma linha e o texto vem abaixo,
    # em vez de forçar uma linha maior que a janela.
    if (($Largura - 1 - $lp) -lt 12 -and $lp -gt 3) {
        Add-LinhaTela -Destino $Destino -Segmentos @($Prefixo)
        $Prefixo = @(New-SegmentoTela '   ' 'Padrao'); $lp = 3; $Recuo = 3
    }
    if (($Largura - 1 - $Recuo) -lt 8) { $Recuo = [Math]::Max(0, $Largura - 1 - 8) }
    $partes = @(Split-TextoPainel -Texto $Texto -Largura ([Math]::Max(8, $Largura - 1 - $lp)) -LarguraDemais ([Math]::Max(8, $Largura - 1 - $Recuo)))
    if ($partes.Count -eq 0) { $partes = @('') }
    Add-LinhaTela -Destino $Destino -Segmentos (@($Prefixo) + @(New-SegmentoTela $partes[0] $Cor))
    for ($i = 1; $i -lt $partes.Count; $i++) {
        Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela (' ' * $Recuo) 'Padrao'), (New-SegmentoTela $partes[$i] $Cor))
    }
}

function Add-LinhaSeparadora {
    <#
      PURA (rc7): separação DISCRETA entre blocos (proposta visual): uma linha
      "─" (U+2500, presente nas páginas de código do console) com a largura útil,
      na cor apagada. É só decoração: nenhum estado depende dela.
    #>
    param([System.Collections.ArrayList]$Destino, [int]$Largura = 80)
    $n = [Math]::Max(1, $Largura - 2)
    Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela ([string][char]0x2500 * $n) 'DarkGray'))
}

function Add-LinhaFluida {
    <# PURA: distribui blocos indivisíveis (listas de segmentos) em linhas de até Largura-1. #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Blocos, [int]$Largura = 80, [string]$Separador = ' | ', [int]$Recuo = 1)
    $util = $Largura - 1
    $atual = New-Object System.Collections.ArrayList; $comp = $Recuo; $vazia = $true
    [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao'))
    foreach ($b in @($Blocos)) {
        $segs = @($b); $lb = (Get-TextoLinhaTela $segs).Length
        if ($lb -gt ($util - $Recuo)) {
            # Bloco maior que a linha inteira (janela muito estreita): fecha a
            # linha atual e quebra o texto do bloco por palavra, na cor dele.
            if (-not $vazia) { Add-LinhaTela -Destino $Destino -Segmentos @($atual) }
            $cor = if ($segs.Count) { $segs[0].C } else { 'Padrao' }
            foreach ($p in @(Split-TextoPainel -Texto (Get-TextoLinhaTela $segs) -Largura ([Math]::Max(8, $util - $Recuo)))) {
                Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela (' ' * $Recuo) 'Padrao'), (New-SegmentoTela $p $cor))
            }
            $atual = New-Object System.Collections.ArrayList; [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao')); $comp = $Recuo; $vazia = $true
            continue
        }
        if (-not $vazia -and ($comp + $Separador.Length + $lb) -gt $util) {
            Add-LinhaTela -Destino $Destino -Segmentos @($atual)
            $atual = New-Object System.Collections.ArrayList; [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao')); $comp = $Recuo; $vazia = $true
        }
        if (-not $vazia) { [void]$atual.Add((New-SegmentoTela $Separador 'Padrao')); $comp += $Separador.Length }
        foreach ($s in $segs) { [void]$atual.Add($s) }
        $comp += $lb; $vazia = $false
    }
    if (-not $vazia) { Add-LinhaTela -Destino $Destino -Segmentos @($atual) }
}

function Add-LinhasPainel {
    <# PURA: bloco "SEGURANÇA DO SISTEMA" do painel (completo, sem complementares ou numa linha). #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$SemComplementares, [switch]$SemDica, [switch]$UmaLinha)
    $util = $Largura - 1
    $corSt = Get-CorNivel $Modelo.StatusNivel
    if ($UmaLinha) {
        $abrev = @{ TPM = 'TPM'; SecureBoot = 'Secure Boot'; CertificadosUEFI = 'UEFI' }
        $blocos = @(,@((New-SegmentoTela 'Segurança' 'Cyan'), (New-SegmentoTela (' ({0}):' -f $Modelo.StatusCurto) $corSt)))
        foreach ($i in @($Modelo.Itens)) { $blocos += ,@((New-SegmentoTela ('{0} ' -f $abrev[$i.Chave]) 'Padrao'), (New-SegmentoTela $i.Marcador (Get-CorNivel $i.Nivel))) }
        Add-LinhaFluida -Destino $Destino -Blocos $blocos -Largura $Largura -Separador '  '
        return
    }
    $tit = New-SegmentoTela $Modelo.Titulo 'Cyan'
    if ((1 + $Modelo.Titulo.Length + 2 + $Modelo.Status.Length) -le $util) {
        # rc7 — proposta visual: "Segurança do sistema" à esquerda, consulta alinhada à direita
        $vao = $util - 1 - $Modelo.Titulo.Length - $Modelo.Status.Length
        Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), $tit, (New-SegmentoTela (' ' * [Math]::Max(2, $vao)) 'Padrao'), (New-SegmentoTela $Modelo.Status $(if ($Modelo.StatusNivel -eq 'Neutro') { 'Padrao' } else { $corSt })))
    } else {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Modelo.Titulo -Cor 'Cyan' -Largura $Largura -Recuo 1
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Modelo.Status -Cor $corSt -Largura $Largura -Recuo 3
    }
    # rc3 — janela estreita (menos de 12 colunas para o texto depois do prefixo
    # de 30): marcador e rótulo sem preenchimento numa linha, texto abaixo.
    $estreito = (($util - 30) -lt 12)
    $lista = @($Modelo.Itens); if (-not $SemComplementares) { $lista += @($Modelo.Complementares) }
    foreach ($i in $lista) {
        $cor = Get-CorNivel $i.Nivel
        $corTxt = switch ($i.Nivel) { 'Conforme' { 'Padrao' } 'Info' { 'Padrao' } 'NaoConsultado' { 'Padrao' } 'Anterior' { 'Padrao' } default { $cor } }
        if ($estreito) {
            Add-LinhaFluida -Destino $Destino -Blocos @(,@(New-SegmentoTela "$($i.Marcador)" $cor), ,@(New-SegmentoTela "$($i.Rotulo)" 'Padrao')) -Largura $Largura -Separador ' '
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $i.Texto -Cor $corTxt -Largura $Largura -Recuo 3
            continue
        }
        # rc7 — colunas da proposta (marcador | item | estado), mais largas a partir de 100 colunas
        $wM = if ($Largura -ge 100) { 12 } else { 10 }; $wR = if ($Largura -ge 100) { 20 } else { 17 }
        $pref = @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela ("$($i.Marcador)".PadRight($wM)) $cor), (New-SegmentoTela ' ' 'Padrao'),
                  (New-SegmentoTela ("$($i.Rotulo)".PadRight($wR)) 'Padrao'), (New-SegmentoTela ' ' 'Padrao'))
        Add-LinhasQuebradas -Destino $Destino -Prefixo $pref -Texto $i.Texto -Cor $corTxt -Largura $Largura
    }
    if (-not $SemDica -and $Modelo.Dica) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Modelo.Dica -Cor 'Padrao' -Largura $Largura -Recuo 3 }
}

function Get-ModeloPoliticas {
    <#
      PURA (7.5): resumo das POLÍTICAS DE PERFIS da tela principal — as três
      regras com o backup de cada uma (a SEM BACKUP nunca sai da tela), a
      precedência, o MODO (avaliação/exclusão bloqueada ou habilitada) e a
      última avaliação. "Não avaliado" ou "AD não consultado" nunca é "zero".
    #>
    param($Autorizacoes = $null, [bool]$Simulacao = $false, $Plano = $null, [double]$AgoraSeg = 0)
    $def = @(
        [pscustomobject]@{ Chave = 'Local180'; Rotulo = 'Local >180 dias'; Backup = 'Backup obrigatório'; SemBackup = $false; Extra = '' },
        [pscustomobject]@{ Chave = 'AD9Meses'; Rotulo = 'AD >9 meses'; Backup = 'Sem backup'; SemBackup = $true; Extra = '' },
        [pscustomobject]@{ Chave = 'Local365'; Rotulo = 'Local >365 dias'; Backup = 'Sem backup'; SemBackup = $true; Extra = 'precedência sobre as demais' })
    # motivos COMUNS às três regras (trava global, migração, modo) vão para a linha do
    # modo; cada regra mostra só os SEUS — nada se repete e nada some
    $curtos = @{}
    foreach ($d in $def) {
        $a = if ($Autorizacoes -and $Autorizacoes.PSObject.Properties[$d.Chave]) { $Autorizacoes.($d.Chave) } else { $null }
        $curtos[$d.Chave] = @(ConvertTo-MotivosCurtos -Motivos @(if ($a) { @($a.Motivos) }))
    }
    $comuns = @($curtos['Local180'] | Where-Object { ($curtos['AD9Meses'] -contains $_) -and ($curtos['Local365'] -contains $_) })
    $linhas = foreach ($d in $def) {
        $a = if ($Autorizacoes -and $Autorizacoes.PSObject.Properties[$d.Chave]) { $Autorizacoes.($d.Chave) } else { $null }
        $hab = [bool]($a -and $a.Autorizado -eq $true)
        $mc = @($curtos[$d.Chave] | Where-Object { $comuns -notcontains $_ })
        [pscustomobject]@{ Chave = $d.Chave; Rotulo = $d.Rotulo; Backup = $d.Backup; SemBackup = $d.SemBackup; Extra = $d.Extra; Habilitada = $hab
                           Marcador = $(if ($hab) { '[HABILITADA]' } else { '[BLOQUEADA]' }); Nivel = $(if ($hab) { 'Atencao' } else { 'Info' })
                           Motivo = $(if ($hab) { 'exige EXCLUIR <n>' } elseif (-not $a) { 'autorização não verificada' } elseif ($mc.Count) { $mc -join ' + ' } else { '' })
                           MotivoCompleto = $(if ($a) { @($a.Motivos) -join ' / ' } else { '' }) }
    }
    $hab = @($linhas | Where-Object { $_.Habilitada })
    $modo = if ($Simulacao) { 'simulação (WhatIf) — nada é removido' }
            elseif ($hab.Count -eq 0) { 'avaliação / exclusão bloqueada{0}' -f $(if ($comuns.Count) { ' ({0})' -f ($comuns -join ' + ') } else { '' }) }
            else { 'exclusão HABILITADA: {0}' -f (($hab | ForEach-Object { $_.Rotulo }) -join ', ') }
    $resumo = 'Última avaliação: nenhuma nesta execução (opção 5)'; $resNivel = 'Info'
    if ($Plano) {
        $idade = if ($AgoraSeg -gt 0 -and $null -ne $Plano.ColetadaEmSeg -and ($AgoraSeg - [double]$Plano.ColetadaEmSeg) -ge 0) { ' ({0})' -f (Format-IdadeTexto ($AgoraSeg - [double]$Plano.ColetadaEmSeg)) } else { '' }
        $c = $Plano.Contadores
        if ("$($Plano.Modo)" -eq 'Bloqueada') { $resumo = 'Última execução{0}: BLOQUEADA pela autorização — nada avaliado' -f $idade; $resNivel = 'Atencao' }
        elseif ($c) {
            $ad = if (-not $Plano.ADConsultado) { 'AD não consultado' } else { switch ("$($Plano.StatusConsultaAD)") { 'Completa' { 'AD completo' } 'Parcial' { 'AD PARCIAL' } 'Indisponivel' { 'AD indisponível' } 'Falha' { 'AD com falha' } default { 'AD não consultado' } } }
            $resumo = 'Última avaliação{0}: {1} autorizado(s) · {2} sem permissão · {3} bloqueado(s) · {4} indeterminado(s) · {5}' -f $idade, $c.Autorizados, $c.NaoAutorizados, $c.Bloqueados, $c.Indeterminados, $ad
            if ($c.Removidos -or $c.Falhas -or $c.Abortados) { $resumo += (' · removidos {0}, abortados {1}, falhas {2}' -f $c.Removidos, $c.Abortados, $c.Falhas) }
            if ("$($Plano.StatusConsultaAD)" -in @('Parcial', 'Falha', 'Indisponivel') -or $c.Falhas) { $resNivel = 'Atencao' }
        }
    }
    $modoCurto = if ($Simulacao) { 'simulação' } elseif ($hab.Count -eq 0) { 'só avaliação' } else { 'exclusão habilitada' }
    return [pscustomobject]@{ Titulo = 'Políticas de perfis'; Modo = ('Modo: {0}' -f $modo); ModoCurto = $modoCurto; ModoNivel = $(if ($hab.Count -and -not $Simulacao) { 'Atencao' } else { 'Info' })
                              Linhas = @($linhas); Resumo = $resumo; ResumoNivel = $resNivel }
}

function Add-LinhasPoliticas {
    <#
      PURA (7.5): bloco "Políticas de perfis" — título à esquerda e MODO à
      direita; uma linha por regra (rótulo, backup, precedência e, se couber,
      [HABILITADA]/[BLOQUEADA] com o motivo curto); a última avaliação.
      -Compacto: regras numa linha; -UmaLinha: tudo numa linha fluida. Em
      NENHUMA forma o "SEM BACKUP" das regras AD >9 meses e Local >365 dias sai.
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$Compacto, [switch]$UmaLinha, [switch]$SemResumo)
    if (-not $Modelo) { return }
    $util = $Largura - 1
    $sp = New-SegmentoTela ' ' 'Padrao'
    $corModo = if ($Modelo.ModoNivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $Modelo.ModoNivel }
    if ($UmaLinha) {
        # o 1º bloco leva o rótulo e a 1ª regra (sem "· " solto depois dos dois-pontos)
        $blocos = @()
        $k = 0
        foreach ($l in @($Modelo.Linhas)) {
            $segs = @()
            if ($k -eq 0) { $segs += New-SegmentoTela 'Políticas' 'Cyan'; $segs += New-SegmentoTela (' ({0}): ' -f $(if ($Modelo.PSObject.Properties['ModoCurto'] -and $Modelo.ModoCurto) { $Modelo.ModoCurto } else { "$($Modelo.Modo)" -replace '^Modo: ', '' })) $corModo }
            $segs += New-SegmentoTela ('{0} ' -f $l.Rotulo) 'Padrao'
            $segs += New-SegmentoTela $(if ($l.SemBackup) { 'SEM BACKUP' } else { 'com backup' }) $(if ($l.SemBackup) { 'Yellow' } else { 'Padrao' })
            $blocos += ,$segs
            $k++
        }
        Add-LinhaFluida -Destino $Destino -Blocos $blocos -Largura $Largura -Separador ' · '
        return
    }
    $tit = "$($Modelo.Titulo)"; $modo = "$($Modelo.Modo)"
    if ((1 + $tit.Length + 2 + $modo.Length) -le $util) {
        Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ' * [Math]::Max(2, $util - 1 - $tit.Length - $modo.Length)) 'Padrao'), (New-SegmentoTela $modo $corModo))
    } else {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $tit -Cor 'Cyan' -Largura $Largura -Recuo 1
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $modo -Cor $corModo -Largura $Largura -Recuo 3
    }
    if ($Compacto) {
        $txt = (@($Modelo.Linhas) | ForEach-Object { '{0}: {1}{2}' -f $_.Rotulo, $(if ($_.SemBackup) { 'SEM BACKUP' } else { 'backup obrigatório' }), $(if ($_.Extra) { ' (precede)' } else { '' }) }) -join ' · '
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $txt -Cor 'Padrao' -Largura $Largura -Recuo 3
    } else {
        $wR = 18
        $wB = [int](@(@($Modelo.Linhas) | ForEach-Object { ('{0}{1}' -f $_.Backup, $(if ($_.Extra) { ' · ' + $_.Extra } else { '' })).Length }) | Measure-Object -Maximum).Maximum
        foreach ($l in @($Modelo.Linhas)) {
            $bk = '{0}{1}' -f $l.Backup, $(if ($l.Extra) { ' · ' + $l.Extra } else { '' })
            $segs = @($sp, (New-SegmentoTela ("$($l.Rotulo)".PadRight($wR)) 'Padrao'), (New-SegmentoTela $l.Backup $(if ($l.SemBackup) { 'Yellow' } else { 'Padrao' })))
            if ($l.Extra) { $segs += New-SegmentoTela (' · ' + $l.Extra) 'Padrao' }
            if ((1 + $wR + $wB + 2 + $l.Marcador.Length) -le $util) {
                $segs += New-SegmentoTela (' ' * ($wB - $bk.Length + 2)) 'Padrao'
                $segs += New-SegmentoTela $l.Marcador $(if ($l.Habilitada) { Get-CorNivel 'Atencao' } else { 'Padrao' })
                $pos = 1 + $wR + $wB + 2 + $l.Marcador.Length
                if (-not "$($l.Motivo)") { }
                elseif (($pos + 1 + "$($l.Motivo)".Length) -le $util) { $segs += New-SegmentoTela (' ' + $l.Motivo) $(if ($l.Habilitada) { Get-CorNivel 'Atencao' } else { 'Padrao' }) }
                elseif (($util - $pos - 1) -ge 12) {
                    Add-LinhasQuebradas -Destino $Destino -Prefixo @($segs + @(New-SegmentoTela ' ' 'Padrao')) -Texto "$($l.Motivo)" -Cor 'Padrao' -Largura $Largura -Recuo ($pos + 1)
                    continue
                }
            }
            Add-LinhaTela -Destino $Destino -Segmentos $segs
        }
    }
    if (-not $SemResumo -and $Modelo.Resumo) {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto "$($Modelo.Resumo)" -Cor $(if ($Modelo.ResumoNivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $Modelo.ResumoNivel }) -Largura $Largura -Recuo 3
    }
}

function Add-CelulasItemMenu {
    <#
      PURA: células (linhas de uma coluna) de uma opção: número, rótulo, [ADM] e
      nota de bloqueio. rc3: a nota usa o texto completo quando cabe, senão o
      curto; só quebra se nem o curto couber (janela estreita), sempre com a
      continuação alinhada sob o texto da nota.
    #>
    param([System.Collections.ArrayList]$Destino, $Item, [bool]$SemAdm, [int]$Largura, [bool]$NotaNaLinha)
    $tag = if ($Item.RequerAdm -and $SemAdm) { ' [ADM]' } else { '' }
    # rc3 — se o [ADM] não cabe ao lado do rótulo (janela estreita), vai para
    # uma linha própria em vez de passar da largura.
    # rc7 — o limite considera o maior rótulo crítico indivisível ("próximo início", 14):
    # com a etiqueta ao lado ele seria partido em janelas de 25 colunas.
    $tagSeparada = ($tag -and (($Largura - 4 - $tag.Length) -lt 16))
    $partes = @(Split-TextoPainel -Texto $Item.Texto -Largura ([Math]::Max(10, $Largura - 4 - $(if ($tagSeparada) { 0 } else { $tag.Length }))))
    $celulas = New-Object System.Collections.ArrayList
    # rc7 — proposta visual: números e rótulos na cor de leitura; só a ação de
    # CONSULTA (7) em ciano. O número continua um segmento próprio, alinhado.
    $corItem = if ($Item.PSObject.Properties['Destaque'] -and $Item.Destaque) { 'Cyan' } else { 'Padrao' }
    for ($i = 0; $i -lt $partes.Count; $i++) {
        $segs = New-Object System.Collections.ArrayList
        if ($i -eq 0) { [void]$segs.Add((New-SegmentoTela ('{0,2}' -f $Item.Numero) $corItem)); [void]$segs.Add((New-SegmentoTela '  ' 'Padrao')) }
        else { [void]$segs.Add((New-SegmentoTela '    ' 'Padrao')) }
        [void]$segs.Add((New-SegmentoTela $partes[$i] $corItem))
        if ($i -eq $partes.Count - 1 -and $tag -and -not $tagSeparada) { [void]$segs.Add((New-SegmentoTela $tag 'Yellow')) }
        [void]$celulas.Add($segs)
    }
    if ($tagSeparada) { $s = New-Object System.Collections.ArrayList; [void]$s.Add((New-SegmentoTela '    ' 'Padrao')); [void]$s.Add((New-SegmentoTela $tag.Trim() 'Yellow')); [void]$celulas.Add($s) }
    if ($Item.Nota) {
        $n = $Item.Nota; $corM = Get-CorNivel $n.Nivel
        $curto = if ($n.PSObject.Properties.Name -contains 'TextoCurto' -and $n.TextoCurto) { "$($n.TextoCurto)" } else { "$($n.Texto)" }
        $ultima = $celulas[$celulas.Count - 1]
        $lu = (Get-TextoLinhaTela @($ultima)).Length
        $naLinha = $null
        if ($NotaNaLinha) {
            foreach ($cand in @("$($n.Texto)", $curto)) { if (($lu + 1 + $n.Marcador.Length + 1 + $cand.Length) -le $Largura) { $naLinha = $cand; break } }
        }
        # rc7 — proposta visual: a nota INTEIRA na cor do estado (o marcador
        # "[BLOQUEADO]" continua sendo o texto equivalente à cor).
        if ($null -ne $naLinha) {
            [void]$ultima.Add((New-SegmentoTela ' ' 'Padrao')); [void]$ultima.Add((New-SegmentoTela $n.Marcador $corM)); [void]$ultima.Add((New-SegmentoTela (' ' + $naLinha) $corM))
        } else {
            $disp = $Largura - 4 - $n.Marcador.Length - 1
            $texto = if ("$($n.Texto)".Length -le $disp) { "$($n.Texto)" } else { $curto }
            $tmp = New-Object System.Collections.ArrayList
            Add-LinhasQuebradas -Destino $tmp -Prefixo @((New-SegmentoTela '    ' 'Padrao'), (New-SegmentoTela $n.Marcador $corM), (New-SegmentoTela ' ' 'Padrao')) -Texto $texto -Cor $corM -Largura ($Largura + 1) -Recuo $(if ($Largura -lt 40) { 4 } else { 4 + $n.Marcador.Length + 1 })
            foreach ($c in $tmp) { $s = New-Object System.Collections.ArrayList; foreach ($x in @($c)) { [void]$s.Add($x) }; [void]$celulas.Add($s) }
        }
    }
    foreach ($c in $celulas) { [void]$Destino.Add($c) }
}

function Add-LinhasMenu {
    <# PURA: menu técnico em duas colunas agrupadas (-DuasColunas) ou uma coluna. #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$DuasColunas, [switch]$NotasNaLinha, [switch]$SemTitulos, [switch]$SemEspacos)
    $util = $Largura - 1
    $grupos = @($Modelo.Grupos)
    if ($DuasColunas) {
        $colW = [int][Math]::Floor(($util - 1 - 2) / 2)
        $cols = @()
        foreach ($g in $grupos) {
            $cel = New-Object System.Collections.ArrayList
            if (-not $SemTitulos) { $t = New-Object System.Collections.ArrayList; [void]$t.Add((New-SegmentoTela $g.Titulo 'Cyan')); [void]$cel.Add($t) }
            foreach ($it in @($g.Itens)) {
                # rc7 — proposta visual: "0 Sair" na altura da última opção da coluna esquerda
                if ("$($it.Numero)" -eq '0' -and $cols.Count -eq 1) {
                    $falta = $cols[0].Count - $cel.Count - 1
                    for ($k = 0; $k -lt $falta; $k++) { [void]$cel.Add((New-Object System.Collections.ArrayList)) }
                }
                Add-CelulasItemMenu -Destino $cel -Item $it -SemAdm ([bool]$Modelo.SemAdm) -Largura $colW -NotaNaLinha $false
            }
            $cols += ,$cel
        }
        $n = [Math]::Max($cols[0].Count, $cols[1].Count)
        for ($r = 0; $r -lt $n; $r++) {
            # Atribuição direta de @(...): um "if" como expressão desembrulharia a
            # célula de UM segmento e, no Windows PowerShell 5.1, [pscustomobject]
            # não tem .Count — o título da coluna direita sumia (visto na captura
            # real do conhost; teste R14).
            $esq = @(); if ($r -lt $cols[0].Count) { $esq = @($cols[0][$r]) }
            $dir = @(); if ($r -lt $cols[1].Count) { $dir = @($cols[1][$r]) }
            $pad = $colW - (Get-TextoLinhaTela $esq).Length
            $segs = @(New-SegmentoTela ' ' 'Padrao') + $esq
            if ($dir.Count) { $segs += @(New-SegmentoTela (' ' * ([Math]::Max(0, $pad) + 2)) 'Padrao') + $dir }
            Add-LinhaTela -Destino $Destino -Segmentos $segs
        }
        return
    }
    $primeiro = $true
    foreach ($g in $grupos) {
        if (-not $primeiro -and -not $SemEspacos) { Add-LinhaTela -Destino $Destino -Segmentos @() }
        $primeiro = $false
        if (-not $SemTitulos) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $g.Titulo -Cor 'Cyan' -Largura $Largura -Recuo 1 }
        $cel = New-Object System.Collections.ArrayList
        foreach ($it in @($g.Itens)) { Add-CelulasItemMenu -Destino $cel -Item $it -SemAdm ([bool]$Modelo.SemAdm) -Largura ($util - 1) -NotaNaLinha ([bool]$NotasNaLinha) }
        foreach ($c in $cel) { Add-LinhaTela -Destino $Destino -Segmentos (@(New-SegmentoTela ' ' 'Padrao') + @($c)) }
    }
}

function Format-TelaPrincipal {
    <#
      PURA (rc2): tela principal — cabeçalho, painel, menu e rodapé — para a
      largura e a altura informadas. Nunca consulta o Windows.
        Largura >= 100: menu em duas colunas agrupadas; 40–99: uma coluna.
        rc3 — abaixo do MÍNIMO SUPORTADO ($Script:TelaLarguraMinima = 40)
        a tela passa ao layout 'Minima', desenhado para a largura REAL (a rc2
        elevava 30 para 40 e produzia linhas de 39): aviso de janela
        estreita, painel numa linha e todas as opções em uma coluna. Abaixo de
        $Script:TelaLarguraAbsoluta (20) não há como desenhar sem dobrar
        linhas; o layout mínimo é feito para 20 e o console dobra.
        Altura: níveis de compactação aplicados em ordem até caber, com a
        linha do prompt reservada:
          1 sem linhas em branco e sem dica   2 sem disco/relógio e sem log
          3 notas na mesma linha, se couberem 4 sem títulos de grupo
          5 painel numa linha                 7 título e computador numa linha
        rc4 — identidade (sessão/execução e privilégio), alertas, bloqueios e
        opções NUNCA são omitidos em nenhum nível; o nome do log é o primeiro
        a sair (caminho completo: opção 7).
        rc3 — se nem assim couber, NADA é escondido: um aviso logo acima do
        prompt diz a altura da janela e a necessária (Excede = $true,
        AlturaNecessaria); o início da tela rola, as opções continuam todas.
        Opções 0–14, legenda [ADM], mensagem e prompt NUNCA são omitidos;
        rótulos críticos (SEM BACKUP, BLOQUEADO, REINÍCIO) não são cortados —
        texto longo quebra por palavra.
      -SomenteMenu (modo silencioso): só o menu, sem cabeçalho nem painel.
    #>
    param($Cabecalho, $Painel, $Menu, [int]$Largura = 80, [int]$Altura = 25, [string]$Mensagem, [switch]$SomenteMenu,
          # 7.5 — resumo das políticas de perfis (Get-ModeloPoliticas); ausente = bloco omitido (compatibilidade)
          $Politicas = $null)
    $real = $Largura
    if ($Largura -lt $Script:TelaLarguraAbsoluta) { $Largura = $Script:TelaLarguraAbsoluta }
    $minima = ($Largura -lt $Script:TelaLarguraMinima)
    $duas = ($Largura -ge 100)
    $layout = if ($minima) { 'Minima' } elseif ($duas) { 'DuasColunas' } else { 'UmaColuna' }
    $rodape = {
        param($Destino, [bool]$ComLog)
        if ($Menu.Legenda) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Menu.Legenda -Cor 'Yellow' -Largura $Largura -Recuo 3 }
        if ($ComLog) {
            $t = if ($Cabecalho.LogNome) { 'Log: {0} • caminho completo nos detalhes' -f $Cabecalho.LogNome } else { 'Log: indisponível' }   # rc7 — texto da proposta visual
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $t -Cor 'Padrao' -Largura $Largura -Recuo 3
        }
        if ($Mensagem) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
    }
    # rc6 — linhas da mensagem (fixas em cada página quando houver paginação)
    $msgTmp = New-Object System.Collections.ArrayList
    if ($Mensagem) { Add-LinhasQuebradas -Destino $msgTmp -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
    $fechar = {
        # AlturaNecessaria = linhas da tela SEM o aviso + a linha do prompt: com
        # essa altura a mesma tela cabe e o aviso não aparece.
        # rc6 — quando não cabe, além do aviso a tela é dividida em PÁGINAS
        # (Split-TelaEmPaginas): cabeçalho e mensagem fixos, "P" navega. As
        # Linhas completas continuam disponíveis (transcrições e testes).
        param($LinhasTela, $NivelTela, [int]$NCab = -1)
        $necessaria = $LinhasTela.Count + 1
        $excede = ($necessaria -gt $Altura)
        $paginas = @()
        if ($excede -and $NCab -ge 0) {
            $nMsg = $msgTmp.Count
            $semMsg = @($LinhasTela | Select-Object -First ($LinhasTela.Count - $nMsg))
            $lista = Split-TelaEmPaginas -Linhas $semMsg -Fixas $NCab -Mensagem @($msgTmp) -Altura $Altura -Largura $Largura
            $paginas = @($lista)   # (a função devolve a lista com ","; @() aqui enumera as páginas)
        }
        if ($excede) {
            $aviso = '[AVISO] Janela com {0} linhas: o início da tela rolou (role para cima para ver); amplie para {1} linhas ou mais.' -f $Altura, $necessaria
            $tmp = New-Object System.Collections.ArrayList
            Add-LinhasQuebradas -Destino $tmp -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $aviso -Cor 'Yellow' -Largura $Largura -Recuo 3
            foreach ($x in $tmp) { [void]$LinhasTela.Add($x) }
        }
        return [pscustomobject]@{ Linhas = $LinhasTela; Layout = $layout; Nivel = $NivelTela; Largura = $Largura; LarguraReal = $real; Altura = $Altura
                                  Excede = $excede; AlturaNecessaria = $necessaria; Paginas = @($paginas) }
    }
    if ($SomenteMenu) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -DuasColunas:($duas -and -not $minima) -SemEspacos -SemTitulos:$minima
        & $rodape $l $false
        return (& $fechar $l -1)
    }
    if ($minima) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[AVISO] Janela estreita ({0} col.; mínimo {1})' -f $real, $Script:TelaLarguraMinima) -Cor 'Yellow' -Largura $Largura -Recuo 3
        Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('{0} {1}' -f $(if ($Cabecalho.TituloExibicao) { $Cabecalho.TituloExibicao } else { $Cabecalho.Titulo }), $Cabecalho.Versao) -Cor 'Cyan' -Largura $Largura -Recuo 1
        # rc7 — o privilégio saiu da linha de identidade: no layout mínimo vem com computador e Windows
        $privCamposM = [bool]($Cabecalho.PSObject.Properties['PrivilegioNosCampos'] -and $Cabecalho.PrivilegioNosCampos)
        if ($privCamposM) { Add-LinhaFluida -Destino $l -Blocos @($Cabecalho.Campos | ForEach-Object { ,@(New-SegmentoTela $_.Texto $(if ($_.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $_.Nivel })) }) -Largura $Largura -Separador ' | ' }
        Add-LinhasIdentidade -Destino $l -Linhas $Cabecalho.Identidade -Largura $Largura -SemPrivilegio:$privCamposM
        if ($Cabecalho.PSObject.Properties['Contexto'] -and $Cabecalho.Contexto) { Add-LinhasContexto -Destino $l -Blocos $Cabecalho.Contexto -Largura $Largura -Compacto }   # rc6
        foreach ($m in @($Cabecalho.Marcas) + @($Cabecalho.Avisos)) { if ($m) { Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $m.Texto -Cor (Get-CorNivel $m.Nivel) -Largura $Largura -Recuo 3 } }
        $nCab = $l.Count
        Add-LinhasPainel -Destino $l -Modelo $Painel -Largura $Largura -UmaLinha
        if ($Politicas) { Add-LinhasPoliticas -Destino $l -Modelo $Politicas -Largura $Largura -UmaLinha }   # 7.5
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -SemTitulos -SemEspacos
        & $rodape $l $false   # sem a linha do log (o caminho completo está nos detalhes da opção 7)
        return (& $fechar $l 0 $nCab)
    }
    for ($nivel = 0; $nivel -le 7; $nivel++) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasCabecalho -Destino $l -Modelo $Cabecalho -Largura $Largura -UmaLinha:($nivel -ge 7) -ContextoCompacto:($nivel -ge 5)
        $nCab = $l.Count
        # rc7 — proposta visual: separadores discretos entre cabeçalho, segurança,
        # menu e rodapé (no lugar das linhas em branco; saem no 1º nível de compactação)
        if ($nivel -lt 1) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        Add-LinhasPainel -Destino $l -Modelo $Painel -Largura $Largura -SemComplementares:($nivel -ge 2) -SemDica:($nivel -ge 1) -UmaLinha:($nivel -ge 5)
        if ($nivel -lt 1) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        # 7.5 — políticas de perfis: resumo sai no 2º nível; regras numa linha no 4º;
        # tudo numa linha no 6º. O "SEM BACKUP" nunca sai.
        if ($Politicas) {
            Add-LinhasPoliticas -Destino $l -Modelo $Politicas -Largura $Largura -SemResumo:($nivel -ge 2) -Compacto:($nivel -ge 4) -UmaLinha:($nivel -ge 6)
            if ($nivel -lt 1) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        }
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -DuasColunas:$duas -NotasNaLinha:($nivel -ge 3) -SemTitulos:($nivel -ge 4) -SemEspacos:($nivel -ge 1)
        if ($nivel -lt 1) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        & $rodape $l ($nivel -lt 2)
        if (($l.Count + 1) -le $Altura -or $nivel -eq 7) { return (& $fechar $l $nivel $nCab) }
    }
}

function Add-LinhasDetalhes {
    <# PURA (rc2): tela de detalhes da opção 7 — o que foi consultado, quando, e o resultado de cada fonte. #>
    param([System.Collections.ArrayList]$Destino, $Seguranca, $Painel, $Tentativa, $SolicitacaoUEFI, [string]$LogCompleto, [int]$Largura = 80,
          $Identidade = $null, [string]$Sistema = '',
          # rc6 — contexto completo (autoridade, ingresso, consulta AD) e última avaliação AD;
          # -Menu/-AutorizacaoAD: valor COMPLETO das notas que o menu abrevia ("1º motivo (+N)")
          $Contexto = $null, $ConsultaAD = $null, $Menu = $null, $AutorizacaoAD = $null,
          # rc8 — lista completa dos endereços IP (o cabeçalho mostra só o principal)
          $EnderecosIP = $null,
          # 7.5 — último plano das políticas e o mapa de cores efetivo
          $Plano = $null, $Tema = $null)
    $sp = New-SegmentoTela ' ' 'Padrao'
    $par = { param($Rotulo, $Texto, $Cor = 'Padrao') Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("{0,-16}" -f $Rotulo) 'Padrao'), (New-SegmentoTela ' ' 'Padrao')) -Texto $Texto -Cor $Cor -Largura $Largura }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Detalhes do diagnóstico' -Cor 'Cyan' -Largura $Largura -Recuo 1
    # rc4 — valores completos de identidade e sistema (a tela principal pode quebrar/abreviar)
    if ($Sistema) { & $par 'Sistema' $Sistema }
    if ($Identidade) {
        $s = $Identidade.Sessao; $e = $Identidade.Execucao
        $txtS = switch ($s.Status) {
            'Verificada'    { '{0} | sessão {1}{2}{3} | origem WTS da sessão do processo' -f $s.Conta, $s.SessionId, $(if ($s.Protocolo) { ", $($s.Protocolo)" } else { '' }), $(if ($s.Estado) { ", $($s.Estado)" } else { '' }) }
            'NaoDisponivel' { 'não disponível — {0}' -f $s.Motivo }
            default         { 'Não identificado — {0}' -f $s.Motivo }
        }
        & $par 'Usuário sessão' $txtS $(if ($s.Status -eq 'Falha') { Get-CorNivel 'SemDado' } else { 'Padrao' })
        $txtE = if ($e.Status -eq 'Verificada') { '{0} | SID {1}{2} | origem token do processo' -f $e.Conta, $e.Sid, $(if ($e.Representacao) { ' | REPRESENTAÇÃO (token da thread)' } else { '' }) } else { 'Não identificado — {0}' -f $e.Motivo }
        & $par 'Executando como' $txtE $(if ($e.Status -eq 'Falha') { Get-CorNivel 'SemDado' } else { 'Padrao' })
        if ($Identidade.ColetadaEmUtc) { & $par '' ('identidade coletada em {0} (atualizada pela opção 7)' -f ([datetime]$Identidade.ColetadaEmUtc).ToLocalTime().ToString('dd/MM/yyyy HH:mm:ss')) }
    } else { & $par 'Identidade' 'não consultada nesta execução' }
    if ($EnderecosIP) {
        $txtIp = if ($EnderecosIP.Consultado -ne $true) { 'não verificado{0}' -f $(if ($EnderecosIP.Erro) { ' — ' + $EnderecosIP.Erro } else { '' }) }
                 elseif (@($EnderecosIP.Enderecos).Count -eq 0) { 'nenhuma interface ativa com IPv4' }
                 else { (@($EnderecosIP.Enderecos) | ForEach-Object { '{0} ({1}{2}{3})' -f $_.Endereco, $_.Interface, $(if ($_.Gateway) { ', gateway padrão' } else { '' }), $(if ($_.Apipa) { ', APIPA' } else { '' }) }) -join ' | ' }
        & $par 'Endereços IP' $txtIp
    }
    # rc6 — contexto completo (a tela principal pode usar rótulos curtos) e a última avaliação AD
    foreach ($b in @(@($Contexto) | Where-Object { $_ })) {
        & $par ("$($b.Rotulo)".TrimEnd(':')) $b.Valor $(if ($b.Nivel -in @('Info', 'NaoConsultado')) { 'Padrao' } else { Get-CorNivel $b.Nivel })
    }
    if ($ConsultaAD) {
        $cc = $ConsultaAD.Contadores
        & $par 'Política AD' ('modo {0} | limite {1} | consulta AD {2} | perfis {3} | fora do escopo {4} | bloqueados {5} | desconhecidos {6} | candidatos {7} | autorizados {8} | removidos {9}' -f `
            $ConsultaAD.Modo, $(if ($ConsultaAD.LimiteUtc) { $ConsultaAD.LimiteUtc } else { 'não calculado' }), $ConsultaAD.StatusConsultaAD, $cc.Perfis, $cc.ForaDoEscopo, $cc.Bloqueados, $cc.Desconhecidos, $cc.Candidatos, $cc.Autorizados, $cc.Removidos)
        foreach ($a in @(@($ConsultaAD.Alvos) | Where-Object { $_.AD } | Select-Object -First 8)) {
            & $par '' ('{0} ({1}): {2} — AD {3}: {4} | DCs {5}/{6}{7}' -f $a.Nome, $a.SID, $a.Estado, $a.AD.Estado, $a.AD.Codigo, @($a.AD.DcsRespondentes).Count, @($a.AD.DcsEsperados).Count,
                            $(if ($a.AD.MaiorLogonUtc) { ' | maior logon ' + $a.AD.MaiorLogonUtc } else { '' }))
        }
        & $par '' 'Detalhes por alvo (DCs, carimbos, motivos): log e relatório JSON. A conta no AD nunca é alterada.'
    }
    # 7.5 — último plano das políticas de perfis (contadores e motivos completos)
    if ($Plano) {
        foreach ($t in @(Get-ResumoPlanoTexto -Plano $Plano)) { & $par 'Políticas' $t }
    }
    if ($Tema) { & $par 'Cores' ('{0} — {1}' -f $Tema.Efetivo, $Tema.Motivo) }
    # rc6 — notas do menu abreviadas na tela principal: texto completo aqui
    foreach ($g in @(if ($Menu) { $Menu.Grupos })) {
        foreach ($i in @($g.Itens)) {
            if ($i.Nota -and "$($i.Nota.TextoCurto)" -ne "$($i.Nota.Texto)") { & $par ('Opção {0}' -f $i.Numero) ('{0} {1}' -f $i.Nota.Marcador, $i.Nota.Texto) (Get-CorNivel $i.Nota.Nivel) }
        }
    }
    if ($AutorizacaoAD -and @($AutorizacaoAD.Motivos).Count) {
        & $par 'Opção 13 travas' ((@($AutorizacaoAD.Motivos)) -join ' | ') (Get-CorNivel 'Atencao')
    }
    if ($Seguranca -and $Painel.ColetadoEmUtc) {
        $u = [datetime]$Painel.ColetadoEmUtc
        & $par 'Coleta' ('{0} (UTC {1}) | {2} | rodada {3} | origem {4}' -f $u.ToLocalTime().ToString('dd/MM/yyyy HH:mm:ss'), $u.ToString('HH:mm:ss'),
                           $(if ($null -ne $Painel.IdadeSeg) { Format-IdadeTexto $Painel.IdadeSeg } else { 'idade desconhecida' }), $Painel.Rodada, $Seguranca.Origem)
    } elseif ($Seguranca) { & $par 'Coleta' 'horário da coleta não registrado' 'Yellow' }
    else { & $par 'Coleta' 'nenhuma consulta nesta execução' 'Padrao' }
    & $par 'Situação' $Painel.Status (Get-CorNivel $Painel.StatusNivel)
    if ($Seguranca -and ($Seguranca.PSObject.Properties.Name -contains 'Fontes') -and $Seguranca.Fontes) {
        & $par 'Fontes' ((@($Seguranca.Fontes.Values) | ForEach-Object { '{0} = {1}' -f $_.Rotulo, $_.Estado }) -join ' | ')
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasPainel -Destino $Destino -Modelo $Painel -Largura $Largura -SemDica
    if ($Seguranca) {
        $t = $Seguranca.TPM
        if ($t) { & $par 'TPM' ('consulta {0} | resultado {1} | presente {2} | versão {3} | habilitado {4} | ativado {5} | pronto {6}' -f `
                    $(if ($t.ConsultaRealizada) { 'realizada' } else { 'NÃO realizada' }), $t.Resultado, (ConvertTo-TextoSimNao $t.Presente), $(if ($t.Versao) { $t.Versao } else { 'n/d' }),
                    (ConvertTo-TextoSimNao $t.Habilitado), (ConvertTo-TextoSimNao $t.Ativado), (ConvertTo-TextoSimNao $t.Pronto)) }
        $s = $Seguranca.SecureBoot
        if ($s) { & $par 'Secure Boot' ('consulta {0} | resultado {1}' -f $(if ($s.ConsultaRealizada) { 'realizada' } else { 'NÃO realizada' }), $s.Resultado) }
        $c = $Seguranca.CertificadosUEFI
        if ($c) {
            $e = $c.Estado
            & $par 'Certificados' ('consulta {0} | resultado {1} | UEFICA2023Status {2} | AvailableUpdates {3} | política {4} | tarefa Secure-Boot-Update {5}' -f `
                $(if ($c.ConsultaRealizada) { 'realizada' } else { 'NÃO realizada' }), $e.Resultado, $(if ($e.Status) { $e.Status } else { 'n/d' }), $e.AvailableUpdates,
                (ConvertTo-TextoSimNao $e.GerenciadoPorPolitica), $(if ($c.TarefaExiste -eq $true) { 'existe' } elseif ($c.TarefaExiste -eq $false) { 'inexistente' } else { 'não verificada' }))
            & $par '' ('último evento {0}{1} | eventos desde o boot: {2}' -f $(if ($e.UltimoEvento) { $e.UltimoEvento } else { 'nenhum' }), $(if ($e.ClasseUltimoEvento) { " ($($e.ClasseUltimoEvento))" } else { '' }),
                $(if (@($c.Eventos).Count) { (@($c.Eventos) -join ', ') } else { 'nenhum' }))
            if (@($c.Falhas).Count) { & $par '' ('falhas de consulta: {0}' -f (@($c.Falhas) -join '; ')) 'Red' }
            if (@($c.Ausentes).Count) { & $par '' ('dados ausentes esperados: {0}' -f (@($c.Ausentes) -join '; ')) 'Padrao' }
        }
    }
    if ($Tentativa -and $Tentativa.Concluida -ne $true) {
        & $par 'Última tentativa' ('iniciada às {0} NÃO terminou: {1}. Os dados acima são da consulta anterior.' -f ([datetime]$Tentativa.InicioUtc).ToLocalTime().ToString('HH:mm:ss'), $Tentativa.Erro) 'Red'
    }
    if ($SolicitacaoUEFI) {
        & $par 'Opção 12' ('tentativa às {0} | solicitação registrada: {1} | acompanhamento: {2}. Registrar NÃO é concluir: confirme com uma nova consulta.' -f `
            ([datetime]$SolicitacaoUEFI.TentadaEmUtc).ToLocalTime().ToString('HH:mm:ss'), (ConvertTo-TextoSimNao $SolicitacaoUEFI.Registrada), $(if ($SolicitacaoUEFI.Resultado) { $SolicitacaoUEFI.Resultado } else { 'n/d' })) 'Yellow'
    }
    # Caminho do log numa linha própria e SEM quebra manual, para poder ser
    # copiado inteiro (se passar da largura, quem dobra é o console).
    & $par 'Log completo' $(if ($LogCompleto) { '(linha abaixo)' } else { 'indisponível' }) 'Padrao'
    if ($LogCompleto) { Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela '   ' 'Padrao'), (New-SegmentoTela $LogCompleto 'Padrao')) }
    & $par 'Observação' 'Esta opção só consulta. Certificados UEFI só são alterados pela opção 12.' 'Padrao'
}

function Add-LinhasExplicacao {
    <# PURA: explicação completa de uma operação avançada (1ª linha em destaque). #>
    param([System.Collections.ArrayList]$Destino, [string[]]$Linhas, [int]$Largura = 80)
    Add-LinhaTela -Destino $Destino -Segmentos @()
    $i = 0
    foreach ($t in @($Linhas)) {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $t -Cor $(if ($i -eq 0) { 'Yellow' } else { 'Padrao' }) -Largura $Largura
        $i++
    }
}

function ConvertTo-DimensoesConsole {
    <#
      PURA (rc3): tamanho VISÍVEL a partir de janela e buffer — a menor
      largura positiva (nunca exigir rolagem horizontal) e a altura da
      janela, COMO SÃO: não há mínimo inventado (a rc2 elevava tudo abaixo de
      40x10). Sem console (0/ausente: redirecionado, ISE, testes) => 80x25.
    #>
    param([int]$LarguraJanela, [int]$LarguraBuffer, [int]$AlturaJanela)
    $cand = @(@($LarguraJanela, $LarguraBuffer) | Where-Object { $_ -gt 0 })
    $l = 80; if ($cand.Count) { $l = [int](@($cand) | Measure-Object -Minimum).Minimum }
    $a = 25; if ($AlturaJanela -gt 0) { $a = $AlturaJanela }
    return [pscustomobject]@{ Largura = $l; Altura = $a }
}

function Get-DimensoesConsole {
    <#
      Tamanho VISÍVEL do console (lê só $Host.UI.RawUI; não consulta o
      Windows). rc3: repassa os valores reais — quem decide o layout para
      janelas pequenas é Format-TelaPrincipal.
    #>
    $lj = 0; $lb = 0; $aj = 0
    try { $ui = $Host.UI.RawUI; $lj = [int]$ui.WindowSize.Width; $lb = [int]$ui.BufferSize.Width; $aj = [int]$ui.WindowSize.Height } catch { }
    return (ConvertTo-DimensoesConsole -LarguraJanela $lj -LarguraBuffer $lb -AlturaJanela $aj)
}

function Write-LinhasTela {
    <#
      Único ponto que escreve linhas renderizadas: Write-Host por segmento,
      sem ANSI. rc3: cor 'Padrao' = sem -ForegroundColor (cor do tema); o
      ajuste ao fundo claro é feito pelo adaptador Write-Host (Get-CorParaFundo).
    #>
    param($Linhas)
    foreach ($l in @($Linhas)) {
        foreach ($s in @($l)) {
            if ($null -eq $s -or -not "$($s.T)") { continue }
            if ($s.C -and $s.C -ne 'Padrao') { Write-Host $s.T -ForegroundColor $s.C -NoNewline } else { Write-Host $s.T -NoNewline }
        }
        Write-Host ''
    }
}

function Get-ModeloPainelAtual {
    <# Estado da execução -> modelo do painel. Lê só $Script:Estado/Config/Ambiente; não consulta o Windows. #>
    return (Get-ModeloPainel -Seguranca $Script:Estado.Seguranca -Tentativa $Script:Estado.DiagnosticoTentativa -SolicitacaoUEFI $Script:Estado.SolicitacaoUEFI `
                             -Hora $Script:Estado.Hora -Administrador ([bool]$Script:Ambiente.Administrador) `
                             -VerificacaoInicial ([bool]$Script:Config.VerificarSegurancaNoInicio) -AgoraSeg (Get-SegundosMonotonicos))
}

function Get-ModeloCabecalhoAtual {
    <# Estado da execução -> modelo do cabeçalho (sem consulta ao Windows). #>
    return (Get-ModeloCabecalho -AppNome $Script:TituloTela -Versao $Script:Versao -Ambiente $Script:Ambiente -Modo $Script:Estado.ModoEfetivo -Interface $Interface `
                                -Simulacao ([bool]$Script:Estado.Simulacao) -ConfigDegradada ([bool]$Script:Estado.ConfigDegradada) -LogFile $Script:Estado.LogFile `
                                -Identidade $Script:Estado.Identidade -ConsultaAD $Script:Estado.PoliticaInativosAD -AgoraSeg (Get-SegundosMonotonicos))
}

function Get-AutorizacoesPoliticasAtual {
    <# 7.5 — autorização das TRÊS regras (travas independentes do alvo; AD9Meses já como perfil de domínio). Lê só Estado/Config. #>
    return [pscustomobject]@{
        Local180 = (Get-DecisaoAutorizacaoExclusao -Politica 'Local180')
        AD9Meses = (Get-DecisaoAutorizacaoExclusao -Politica 'AD9Meses' -Tipo 'Domínio')
        Local365 = (Get-DecisaoAutorizacaoExclusao -Politica 'Local365')
    }
}

function Get-ModeloPoliticasAtual {
    <# 7.5 — Estado/Config -> resumo das políticas da tela principal (sem consulta ao Windows). #>
    return (Get-ModeloPoliticas -Autorizacoes (Get-AutorizacoesPoliticasAtual) -Simulacao ([bool]$Script:Estado.Simulacao) -Plano $Script:Estado.PoliticasPerfis -AgoraSeg (Get-SegundosMonotonicos))
}

function Get-ModeloMenuAtual {
    <# rc6 — Estado/Config -> modelo do menu Técnico: fonte ÚNICA da tela principal e dos detalhes (sem consulta ao Windows). #>
    $aut = Get-AutorizacoesPoliticasAtual
    return (Get-ModeloMenuTecnico -Administrador ([bool]$Script:Ambiente.Administrador) -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) `
                                  -Simulacao ([bool]$Script:Estado.Simulacao) -Autorizacao365 $aut.Local365 `
                                  -AutorizacaoManual $aut.Local180 -AutorizacaoAD $aut.AD9Meses -SemBackupAD $true -AutorizacoesPoliticas $aut)   # 7.5 — AD >9 meses nunca faz backup
}

$Script:PaginaTela = 0   # rc6 — página atual da tela principal quando ela não cabe na janela

function Show-TelaPrincipal {
    <#
      rc2 — desenha a tela principal do menu Técnico a partir do ESTADO já
      coletado (cache). Redesenhar não consulta TPM, Secure Boot, UEFI, disco,
      NTP, serviços nem tarefas: só lê $Script:Estado e o tamanho do console.
      A última tela fica em $Script:UltimaTela (testes e transcrições).
    #>
    param([string]$Mensagem)
    $dim = Get-DimensoesConsole
    $menu = Get-ModeloMenuAtual
    $Script:UltimaTela = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu `
                                              -Largura $dim.Largura -Altura $dim.Altura -Mensagem $Mensagem -SomenteMenu:([bool]$Silencioso) `
                                              -Politicas (Get-ModeloPoliticasAtual)   # 7.5
    if (-not $Silencioso) { try { Clear-Host } catch { } }   # rc4 — host sem console (saída redirecionada)
    # rc6 — tela maior que a janela: mostra a página atual (cabeçalho e
    # alertas fixos; "P" avança). Sem paginação, a tela inteira.
    $pags = @($Script:UltimaTela.Paginas)
    if ($pags.Count -gt 1) { Write-LinhasTela -Linhas $pags[$Script:PaginaTela % $pags.Count] }
    else { Write-LinhasTela -Linhas $Script:UltimaTela.Linhas }
}

function Show-DetalhesDiagnostico {
    <# rc2 — detalhes da opção 7 (lidos do estado; nenhuma consulta nova). #>
    if ($Silencioso) { return }
    $dim = Get-DimensoesConsole
    $l = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $l -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $Script:Estado.DiagnosticoTentativa `
                       -SolicitacaoUEFI $Script:Estado.SolicitacaoUEFI -LogCompleto $Script:Estado.LogFile -Largura $dim.Largura `
                       -Identidade $Script:Estado.Identidade -Sistema (Get-ModeloCabecalhoAtual).Sistema `
                       -Contexto (Get-ModeloCabecalhoAtual).Contexto -ConsultaAD $Script:Estado.PoliticaInativosAD `
                       -Menu (Get-ModeloMenuAtual) -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio') `
                       -EnderecosIP $(if ($Script:Ambiente.PSObject.Properties['EnderecosIP']) { $Script:Ambiente.EnderecosIP } else { $null }) `
                       -Plano $Script:Estado.PoliticasPerfis -Tema $Script:Estado.TemaCores
    Write-LinhasTela -Linhas $l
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

function Show-Cabecalho {
    <#
      rc2 — cabeçalho COMPACTO das telas secundárias (configurações, menu
      doméstico): nome/versão, computador, Windows/build, privilégio e modo,
      mais o NOME do log (o caminho completo fica nos detalhes da opção 7 e no
      relatório final). Silencioso: nada decorativo.
    #>
    if ($Silencioso) { return }
    try { Clear-Host } catch { }   # rc4 — host sem console
    $l = New-Object System.Collections.ArrayList
    Add-LinhasCabecalho -Destino $l -Modelo (Get-ModeloCabecalhoAtual) -Largura (Get-DimensoesConsole).Largura -ComLog
    Add-LinhaTela -Destino $l -Segmentos @()
    Write-LinhasTela -Linhas $l
}

function Wait-Enter {
    if ($NaoPausar -or $Silencioso) { return }
    Write-Host ''
    Read-Host '   Pressione ENTER para voltar ao menu' | Out-Null
}

function Show-MenuDomestico {
    <#
      Interface simples, SEM qualquer exclusão de contas/perfis. A política de
      exclusão de inativos >365 dias existe apenas na interface Técnica.
      rc2: mesmas opções e despachos; opção inválida mostra uma mensagem curta.
    #>
    $msg = $null
    while ($true) {
        Show-Cabecalho
        Write-Host '   1. Limpeza rápida'
        Write-Host '   2. Limpeza completa'
        Write-Host '   3. Verificar usuários antigos (somente listagem)'
        Write-Host '   4. Diagnóstico (TPM / Secure Boot / certificados)'
        Write-Host '   5. Simulação'
        Write-Host '   6. Sair  (a tecla 0 também sai)'
        Write-Host ''
        Write-Host '   Aqui usuários antigos são apenas LISTADOS; excluir só na interface Técnica.'
        if ($msg) { Write-Host ('   {0}' -f $msg) -ForegroundColor Yellow }
        $msg = $null
        $op = "$(Read-Host '   Escolha uma opção')".Trim()
        switch ($op) {
            '1' { Register-Solicitacao -Tarefas @('WindowsTemp', 'UserTemp', 'Navegadores') -Origem 'Menu'; Invoke-ComProtecao { Start-Cleanup -Rapida } 'Limpeza'; Wait-Enter }
            '2' { Register-Solicitacao -Tarefas @('WindowsTemp', 'Prefetch', 'UserTemp', 'Navegadores') -Origem 'Menu'; Invoke-ComProtecao { Start-Cleanup } 'Limpeza'; Wait-Enter }
            '3' { Register-Solicitacao -Tarefas @('AuditoriaUsuarios') -Origem 'Menu'; Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário'; Wait-Enter }
            '4' { Register-Solicitacao -Tarefas @('Diagnostico') -Origem 'Menu'; Invoke-ComProtecao { $null = Start-SystemDiagnostics -Forcar } 'Diagnóstico'; Wait-Enter }
            '5' { Invoke-ComProtecao { Start-Simulation } 'Simulação'; Wait-Enter }
            '6' { return }
            '0' { return }
            ''  { }
            default { $msg = ("Opção inválida: '{0}'. Digite um número de 0 a 6." -f $(if ($op.Length -gt 12) { $op.Substring(0, 12) + '...' } else { $op })) }
        }
    }
}

function Show-MenuTecnico {
    <#
      rc2 — tela principal com painel de segurança persistente (SEÇÃO 14):
        - redesenhar o menu NUNCA consulta o Windows; o painel vem do estado
          coletado pela opção 7 ou pela preparação inicial;
        - numeração 0–14 e despachos iguais aos da rc1; a opção 7 continua
          sendo só uma NOVA CONSULTA (nunca atualiza certificados) e agora
          mostra também os detalhes;
        - operações avançadas (2, 11, 12, 13) mostram a explicação completa
          antes do executor, que mantém as confirmações e bloqueios próprios;
        - opção inválida: mensagem curta na próxima tela.
    #>
    $msg = $null
    while ($true) {
        Show-TelaPrincipal -Mensagem $msg
        $msg = $null
        # rc7 — proposta visual: prompt em ciano, alinhado à margem das demais linhas
        Write-Host ' Escolha uma opção: ' -ForegroundColor Cyan -NoNewline
        $op = "$(Read-Host)".Trim()
        # rc6 — navegação entre páginas (só quando a tela não coube na janela)
        if ($op -match '^[Pp]$' -and @($Script:UltimaTela.Paginas).Count -gt 1) { $Script:PaginaTela++; continue }
        if ($op -match '^[Aa]$' -and @($Script:UltimaTela.Paginas).Count -gt 1) { $Script:PaginaTela = [Math]::Max(0, $Script:PaginaTela - 1 + @($Script:UltimaTela.Paginas).Count) % @($Script:UltimaTela.Paginas).Count; continue }   # 7.5 — página anterior
        $Script:PaginaTela = 0
        switch ($op) {
            '1'  { Register-Solicitacao -Tarefas @('WindowsTemp', 'UserTemp', 'Navegadores') -Origem 'Menu'; Invoke-ComProtecao { Start-Cleanup -Rapida } 'Limpeza'; Wait-Enter }
            '2'  { Show-ExplicacaoOpcao '2'; Invoke-ComProtecao { Start-FullMaintenance -Origem 'Menu' } 'Manutenção completa'; Wait-Enter }
            '3'  { Register-Solicitacao -Tarefas @('WindowsTemp', 'Prefetch', 'UserTemp') -Origem 'Menu'; Invoke-ComProtecao { Clear-WindowsTemp; Clear-Prefetch; Clear-UserTemp } 'Limpeza de temporários'; Wait-Enter }
            '4'  { Register-Solicitacao -Tarefas @('Navegadores') -Origem 'Menu'; Invoke-ComProtecao { Show-NavegadoresDetectados; Clear-BrowserCaches } 'Navegadores'; Wait-Enter }
            '5'  { Invoke-ComProtecao { Show-MenuPoliticas } $Script:NomesModuloRegra['Todas'] }   # 7.5 — submenu das políticas (avaliar/remover por regra)
            '6'  { Invoke-ComProtecao { Start-Audit } 'Auditoria'; Wait-Enter }
            '7'  { Register-Solicitacao -Tarefas @('Diagnostico') -Origem 'Menu'; Invoke-ComProtecao { $null = Update-IdentidadeSessao; $null = Update-EnderecosAmbiente; $null = Start-SystemDiagnostics -Forcar -Origem 'Menu' -SemResumo } 'Diagnóstico'; Show-DetalhesDiagnostico; Wait-Enter }   # rc8 — IP renovado
            '8'  { Register-Solicitacao -Tarefas @('Hora') -Origem 'Menu'; Invoke-ComProtecao { Sync-SystemTime -Origem 'Menu' -ForcarNovaTentativa } 'Data/hora'; Wait-Enter }
            '9'  { Invoke-ComProtecao { Start-Simulation } 'Simulação'; Wait-Enter }
            '10' { Invoke-ComProtecao { Show-Configuracoes } 'Configurações' }   # rc5 — exceção não encerra mais a ferramenta
            '11' { Show-ExplicacaoOpcao '11'; Invoke-ComProtecao { Start-ServicingSistema -Origem 'Menu' } 'Servicing'; Wait-Enter }
            '12' { Show-ExplicacaoOpcao '12'; Register-Solicitacao -Tarefas @('AtualizarCertificadosUEFI') -Origem 'Menu'; Invoke-ComProtecao { Invoke-AtualizacaoCertificadosUEFI -Origem 'Menu' } 'Certificados UEFI (atualização)'; Wait-Enter }
            '13' { Show-ExplicacaoOpcao '13'; Invoke-ComProtecao { Invoke-PoliticaInativos9MesesAD -Origem 'Menu' } $Script:NomeModuloInativosAD; Wait-Enter }   # rc6 — política AD (a 365 saiu do menu)
            '14' { Invoke-ComProtecao { Request-ReparoOfflineVolume } 'Volume (reparo offline agendado)'; Wait-Enter }
            '0'  { return }
            ''   { }
            default { $msg = ("Opção inválida: '{0}'. Digite um número de 0 a 14." -f $(if ($op.Length -gt 12) { $op.Substring(0, 12) + '...' } else { $op })) }
        }
    }
}


function Add-LinhasMenuPoliticas {
    <#
      PURA (7.5): submenu da opção 5. O resumo das políticas (backup de cada
      regra, precedência, modo) vem primeiro; cada opção diz se SÓ AVALIA ou
      pode REMOVER, com [BLOQUEADO]/[HABILITADA] e o motivo completo (quebrado).
        1 avaliar todas (somente leitura; consulta o AD)
        2 remover Local >180 dias (backup obrigatório)
        3 remover AD >9 meses (SEM BACKUP)  — mesmo fluxo do atalho 13
        4 remover Local >365 dias (SEM BACKUP)
        5 remover todas as autorizadas (plano misto com totais com/sem backup)
        0 voltar
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [string]$Mensagem = '')
    $sp = New-SegmentoTela ' ' 'Padrao'
    Add-LinhasPoliticas -Destino $Destino -Modelo $Modelo -Largura $Largura
    Add-LinhaSeparadora -Destino $Destino -Largura $Largura
    $porChave = @{}; foreach ($l in @($Modelo.Linhas)) { $porChave[$l.Chave] = $l }
    $algum = @($Modelo.Linhas | Where-Object { $_.Habilitada }).Count -gt 0
    $ops = @(
        [pscustomobject]@{ N = '1'; T = 'Avaliar todas as políticas'; Nota = '[SOMENTE LEITURA] nada é removido nem copiado; consulta o AD (ESC cancela)'; Nivel = 'Info' },
        [pscustomobject]@{ N = '2'; T = 'Remover — Local >180 dias (backup obrigatório)'; Linha = $porChave['Local180'] },
        [pscustomobject]@{ N = '3'; T = 'Remover — AD >9 meses (SEM BACKUP)'; Linha = $porChave['AD9Meses'] },
        [pscustomobject]@{ N = '4'; T = 'Remover — Local >365 dias (SEM BACKUP)'; Linha = $porChave['Local365'] },
        [pscustomobject]@{ N = '5'; T = 'Remover — todas as autorizadas (plano misto)'; Nota = $(if ($algum) { '[HABILITADA] plano com totais com/sem backup; exige EXCLUIR <n>' } else { '[BLOQUEADO] só avalia: nenhuma regra autorizada' }); Nivel = $(if ($algum) { 'Atencao' } else { 'Info' }) },
        [pscustomobject]@{ N = '0'; T = 'Voltar'; Nota = $null; Nivel = 'Info' })
    foreach ($o in $ops) {
        $nota = $o.Nota; $niv = $o.Nivel
        if ($o.Linha) {
            $nota = if ($o.Linha.Habilitada) { '[HABILITADA] exige plano e EXCLUIR <n>' } else { '[BLOQUEADO] só avalia: {0}' -f $o.Linha.Motivo }
            $niv = if ($o.Linha.Habilitada) { 'Atencao' } else { 'Info' }
        }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ('{0,2}  ' -f $o.N) 'Cyan')) -Texto $o.T -Cor 'Padrao' -Largura $Largura -Recuo 5
        if ($nota) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     ' 'Padrao') -Texto $nota -Cor $(if ($niv -eq 'Info') { 'Padrao' } else { Get-CorNivel $niv }) -Largura $Largura -Recuo 7 }
    }
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Precedência: Local >365 dias > AD >9 meses > Local >180 dias. A opção escolhida só filtra os alvos: a regra e o backup de cada perfil vêm da decisão única. Atalho legado: opção 13 do menu principal = item 3.' -Cor 'Padrao' -Largura $Largura -Recuo 3
    if ($Mensagem) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
}

function Show-MenuPoliticas {
    <# 7.5 — submenu da opção 5 (despacho documentado em Add-LinhasMenuPoliticas; atalho legado 13 = item 3). #>
    $msg = $null
    while ($true) {
        if (-not $Silencioso) { try { Clear-Host } catch { } }
        $l = New-Object System.Collections.ArrayList
        Add-LinhasMenuPoliticas -Destino $l -Modelo (Get-ModeloPoliticasAtual) -Largura (Get-DimensoesConsole).Largura -Mensagem $msg
        Write-LinhasTela -Linhas $l
        $msg = $null
        Write-Host ' Escolha (0 volta): ' -ForegroundColor Cyan -NoNewline
        $op = "$(Read-Host)".Trim()
        switch ($op) {
            '1' { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Avaliar' -Origem 'Menu' -ConsultarAD } $Script:NomesModuloRegra['Todas']; Wait-Enter }
            '2' { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Local180' -Acao 'Remover' -Origem 'Menu' -ConsultarAD } $Script:NomesModuloRegra['Local180']; Wait-Enter }
            '3' { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'AD9Meses' -Acao 'Remover' -Origem 'Menu' -ConsultarAD } $Script:NomesModuloRegra['AD9Meses']; Wait-Enter }
            '4' { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Local365' -Acao 'Remover' -Origem 'Menu' -ConsultarAD } $Script:NomesModuloRegra['Local365']; Wait-Enter }
            '5' { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Remover' -Origem 'Menu' -ConsultarAD } $Script:NomesModuloRegra['Todas']; Wait-Enter }
            '0' { return }
            ''  { return }
            default { $msg = ("Opção inválida: '{0}'. Digite 0 a 5." -f $(if ($op.Length -gt 12) { $op.Substring(0, 12) + '...' } else { $op })) }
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

function Show-Configuracoes {
    <#
      Só expõe o que o código realmente implementa (paridade com o esquema).
      7.5 — o período da Local >180 dias é FIXO (item 1 só informa); as três
      regras de perfis e a remoção de conta local podem ser ligadas NESTA
      sessão com confirmação digitada (VersaoConfig=1 continua bloqueando por
      [MIGRACAO]); o item 11 define o DESTINO do backup verificado da Local
      >180 dias; o item 13 escolhe o tema de cores (nunca altera o terminal).
    #>
    $liga = { param([string]$Chave, [string]$Aviso, [string]$Rotulo)
        if ($Script:Estado.DestrutivoBloqueado) { Write-Host '   Indisponível (config degradada).' -ForegroundColor Red; Start-Sleep -Seconds 2; return }
        if (-not $Script:Config[$Chave]) {
            Write-Host ('   {0}' -f $Aviso) -ForegroundColor Yellow
            if ((Read-Host '   Digite SIM para ligar nesta sessão') -ceq 'SIM') { $Script:Config[$Chave] = $true; Write-Log ('{0} LIGADA pelo operador (somente nesta sessão).' -f $Rotulo) 'AVISO' }
        } else { $Script:Config[$Chave] = $false; Write-Log ('{0} desligada.' -f $Rotulo) 'OK' }
    }
    $sn = { param($v) if ($v) { 'LIGADA' } else { 'desligada' } }
    while ($true) {
        Show-Cabecalho
        Write-Host '   CONFIGURAÇÕES DA SESSÃO' -ForegroundColor Cyan
        Write-Host ''
        Write-Host ("    1. Local >180 dias: período ..............: FIXO em 180 dias{0}" -f $(if ([int]$Script:Config.DiasInatividade -ne 180) { " (DiasInatividade legado = $($Script:Config.DiasInatividade): regra BLOQUEADA)" } else { '' }))
        Write-Host ("    2. Windows\Temp / Prefetch / User Temp ..: {0} / {1} / {2}" -f $Script:Config.LimparWindowsTemp, $Script:Config.LimparPrefetch, $Script:Config.LimparUserTemp)
        Write-Host ("    3. Chrome / Edge / Firefox ..............: {0} / {1} / {2}" -f $Script:Config.LimparChrome, $Script:Config.LimparEdge, $Script:Config.LimparFirefox)
        Write-Host ("    4. Ignorar navegadores em uso ...........: {0}" -f $Script:Config.IgnorarNavegadoresEmUso)
        Write-Host ("   4b. Outros navegadores (catálogo) ........: {0} [{1}]" -f $Script:Config.LimparOutrosNavegadores, (@($Script:Config.NavegadoresAdicionaisHabilitados) -join ', '))
        Write-Host ("    5. Idade mínima do arquivo (horas) ......: {0}" -f $Script:Config.IdadeMinimaArquivoHoras)
        Write-Host ("    6. Modo simulação .......................: {0}" -f $Script:Estado.Simulacao)
        Write-Host ("   13. Cores da tela ........................: {0}{1}" -f $Script:Config.TemaCores, $(if ($Script:Estado.TemaCores) { ' (efetivo: {0})' -f $Script:Estado.TemaCores.Efetivo } else { '' }))
        Write-Host ''
        Write-Host '   AVANÇADO (destrutivo)' -ForegroundColor Yellow
        Write-Host ("    7. TRAVA GLOBAL — exclusão de perfis ....: {0}" -f $(if ($Script:Config.ExcluirContasLocais) { 'DESTRAVADA' } else { 'BLOQUEADA (recomendado)' }))
        Write-Host ("    8. Permitir remover perfil de domínio ...: {0}" -f $Script:Config.PermitirRemoverPerfilDominio)
        Write-Host ("    9. Permitir remover perfil Entra ID .....: {0} (papéis do Entra não verificáveis: perfis Entra ficam preservados)" -f $Script:Config.PermitirRemoverPerfilEntraID)
        Write-Host ("   10. Encerramento forçado (Local >180) ....: {0}" -f $Script:Config.ForcarEncerramentoProcessos)
        Write-Host ("   11. Destino do backup (Local >180 dias) ..: {0}" -f $(if ($Script:Config.DestinoBackup) { $Script:Config.DestinoBackup } else { 'NÃO CONFIGURADO (a regra fica bloqueada)' }))
        Write-Host ("   12. Dados pessoais do Firefox ............: {0}" -f $(if ($Script:Config.LimparDadosPessoaisFirefox) { 'SIM — cookies + histórico/favoritos' } else { 'NÃO (recomendado)' }))
        Write-Host ("   14. Política Local >180 dias (com backup) : {0}" -f (& $sn $Script:Config.PermitirPoliticaLocal180))
        Write-Host ("   15. Política AD >9 meses (SEM BACKUP) ....: {0}" -f (& $sn $Script:Config.PermitirPoliticaAD9Meses))
        Write-Host ("   16. Política Local >365 dias (SEM BACKUP) : {0}" -f (& $sn $Script:Config.PermitirPoliticaLocal365))
        Write-Host ("   17. Remover CONTA local junto do perfil ..: {0}" -f $Script:Config.PermitirRemoverContaLocal)
        Write-Host ''
        Write-Host '   SOMENTE LEITURA (altere no Config\config.json)'
        Write-Host ("        Formato da configuração (VersaoConfig) ..: {0}{1}" -f $Script:Config.VersaoConfig, $(if ([int]$Script:Config.VersaoConfig -lt 2) { ' — ANTERIOR à 7.5: exclusões BLOQUEADAS até migrar' } else { '' }))
        Write-Host ("        SIDs protegidos adicionais ...............: {0}" -f @($Script:Config.SidsProtegidosAdicionais).Count)
        Write-Host ("        Exigir conta AD desabilitada (AD >9 meses): {0}" -f $Script:Config.ExigirContaADDesabilitada)
        Write-Host ("        Consulta AD: tempo-limite / DCs / teto ....: {0} s / {1} / {2} min" -f $Script:Config.TimeoutConsultaADSegundos, $Script:Config.MaxControladoresConsultaAD, $Script:Config.TempoMaximoAvaliacaoADMinutos)
        Write-Host ("        Atualização de certificados UEFI .........: {0}" -f $Script:Config.PermitirAtualizacaoCertificadosUEFI)
        Write-Host ("        Atestação de recuperação BitLocker .......: {0}" -f $Script:Config.AtestarRecuperacaoBitLockerExterna)
        Write-Host ("        Desvio máx. do relógio / validade ........: {0} s / {1} min" -f $Script:Config.LimiteDesvioRelogioSegundos, $Script:Config.ValidadeEvidenciaTemporalMinutos)
        Write-Host ''
        Write-Host '    0. Voltar'
        Write-Host ''
        Write-Host '   Administradores e contas privilegiadas NUNCA são elegíveis — não há configuração que altere isso.'
        Write-Host '   Alterações valem só para esta sessão; para persistir, edite Config\config.json.'
        Write-Host ''

        if ($Script:Estado.DestrutivoBloqueado) {
            Write-Host '   Opções destrutivas indisponíveis: configuração degradada nesta execução.' -ForegroundColor Yellow
        }

        switch ((Read-Host '   Opção').Trim()) {
            '1' {
                Write-Host '   A Local >180 dias tem período FIXO (7.5): o nome da regra é o período. Não há valor a alterar.' -ForegroundColor Yellow
                Start-Sleep -Seconds 2
            }
            '2' {
                Write-Host '   [1] Windows\Temp  [2] Prefetch  [3] Temporários de perfis'
                switch ((Read-Host '   Alternar qual?').Trim()) {
                    '1' { $Script:Config.LimparWindowsTemp = -not $Script:Config.LimparWindowsTemp }
                    '2' { $Script:Config.LimparPrefetch    = -not $Script:Config.LimparPrefetch }
                    '3' { $Script:Config.LimparUserTemp    = -not $Script:Config.LimparUserTemp }
                }
                Initialize-RaizesTemporarias -Config $Script:Config
            }
            '3' {
                Write-Host '   [1] Chrome  [2] Edge  [3] Firefox'
                switch ((Read-Host '   Alternar qual?').Trim()) {
                    '1' { $Script:Config.LimparChrome  = -not $Script:Config.LimparChrome }
                    '2' { $Script:Config.LimparEdge    = -not $Script:Config.LimparEdge }
                    '3' { $Script:Config.LimparFirefox = -not $Script:Config.LimparFirefox }
                }
                Initialize-RaizesTemporarias -Config $Script:Config
            }
            '4' { $Script:Config.IgnorarNavegadoresEmUso = -not $Script:Config.IgnorarNavegadoresEmUso }
            '4b' { $Script:Config.LimparOutrosNavegadores = -not $Script:Config.LimparOutrosNavegadores
                   Write-Log ('LimparOutrosNavegadores: {0}' -f $Script:Config.LimparOutrosNavegadores) 'INFO'
                   # Alterou o conjunto de alvos => a lista branca precisa ser refeita.
                   Initialize-RaizesTemporarias -Config $Script:Config }
            '5' {
                $v = Read-Host '   Horas (0 = remover qualquer temporário; máx. 8760)'
                $n = ConvertTo-InteiroNaFaixa -Texto $v -Min $Script:Schema.IdadeMinimaArquivoHoras.Min -Max $Script:Schema.IdadeMinimaArquivoHoras.Max
                if ($null -ne $n) { $Script:Config.IdadeMinimaArquivoHoras = $n }
                else { Write-Host '   Valor inválido.' -ForegroundColor Red; Start-Sleep -Seconds 2 }
            }
            '6' { $Script:Estado.Simulacao = -not $Script:Estado.Simulacao; Write-Log ('Modo simulação: {0}' -f $Script:Estado.Simulacao) 'INFO' }
            '13' {
                Write-Host '   [1] Auto (valida a paleta do console)  [2] Claro  [3] Escuro  [4] Sem cores'
                $novo = switch ((Read-Host '   Tema').Trim()) { '1' { 'Auto' } '2' { 'Claro' } '3' { 'Escuro' } '4' { 'SemCores' } default { $null } }
                if ($novo) { $Script:Config.TemaCores = $novo; try { Initialize-TemaCores } catch { $Script:Estado.TemaCores = $null }; Write-Log ('Tema de cores: {0} (sessão; o terminal não é alterado).' -f $novo) 'INFO' }
            }
            '7' {
                if ($Script:Estado.DestrutivoBloqueado) { Write-Host '   Indisponível (config degradada).' -ForegroundColor Red; Start-Sleep -Seconds 2; continue }
                if (-not $Script:Config.ExcluirContasLocais) {
                    Write-Host ''
                    Write-Host '   Isto DESTRAVA a exclusão de perfis nesta sessão.' -ForegroundColor Red
                    Write-Host '   Continuam valendo: proteção de administradores, contas internas, sessões,' -ForegroundColor Yellow
                    Write-Host '   perfis carregados, revalidação imediata e confirmação digitando EXCLUIR <n>.' -ForegroundColor Yellow
                    if ((Read-Host '   Digite DESTRAVAR para confirmar') -ceq 'DESTRAVAR') {
                        $Script:Config.ExcluirContasLocais = $true
                        Write-Log 'TRAVA GLOBAL DESTRAVADA pelo operador (somente nesta sessão).' 'AVISO'
                    }
                } else { $Script:Config.ExcluirContasLocais = $false; Write-Log 'Trava global reativada.' 'OK' }
            }
            '8' {
                if ($Script:Estado.DestrutivoBloqueado) { continue }
                if (-not $Script:Config.PermitirRemoverPerfilDominio) {
                    Write-Host '   Remove apenas o PERFIL LOCAL; a conta no Active Directory não é tocada.' -ForegroundColor Yellow
                    if ((Read-Host '   Digite SIM para permitir') -ceq 'SIM') { $Script:Config.PermitirRemoverPerfilDominio = $true; Write-Log 'PermitirRemoverPerfilDominio habilitado (sessão).' 'AVISO' }
                } else { $Script:Config.PermitirRemoverPerfilDominio = $false }
            }
            '9' {
                if ($Script:Estado.DestrutivoBloqueado) { continue }
                if (-not $Script:Config.PermitirRemoverPerfilEntraID) {
                    Write-Host '   Remove apenas o PERFIL LOCAL; a identidade no Entra ID não é tocada.' -ForegroundColor Yellow
                    Write-Host '   Atenção: papéis do Entra não são verificáveis localmente — perfis Entra continuam preservados.' -ForegroundColor Yellow
                    if ((Read-Host '   Digite SIM para permitir') -ceq 'SIM') { $Script:Config.PermitirRemoverPerfilEntraID = $true; Write-Log 'PermitirRemoverPerfilEntraID habilitado (sessão).' 'AVISO' }
                } else { $Script:Config.PermitirRemoverPerfilEntraID = $false }
            }
            '10' {
                if ($Script:Estado.DestrutivoBloqueado) { continue }
                if (-not $Script:Config.ForcarEncerramentoProcessos) {
                    Write-Host '   Só na Local >180 dias, com operador: cada encerramento exige digitar ENCERRAR. As regras sem backup nunca encerram.' -ForegroundColor Red
                    if ((Read-Host '   Digite SIM para habilitar') -ceq 'SIM') { $Script:Config.ForcarEncerramentoProcessos = $true; Write-Log 'ForcarEncerramentoProcessos habilitado (sessão).' 'AVISO' }
                } else { $Script:Config.ForcarEncerramentoProcessos = $false }
            }
            '11' {
                $d = (Read-Host '   Pasta de destino do backup verificado (ENTER mantém; "-" limpa)').Trim()
                if ($d -eq '-') { $Script:Config.DestinoBackup = ''; Write-Log 'Destino do backup removido: a Local >180 dias fica bloqueada.' 'INFO' }
                elseif ($d) {
                    if (Test-CaminhoSintaxeValida $d) { $Script:Config.DestinoBackup = $d; Write-Log "Destino do backup (Local >180 dias): $d" 'INFO' }
                    else { Write-Host '   Caminho inválido.' -ForegroundColor Red; Start-Sleep -Seconds 2 }
                }
            }
            '12' {
                if ($Script:Estado.DestrutivoBloqueado) { continue }
                if (-not $Script:Config.LimparDadosPessoaisFirefox) {
                    Write-Host ''
                    Write-Host '   ATENÇÃO: remove cookies.sqlite e places.sqlite do Firefox.' -ForegroundColor Red
                    Write-Host '   places.sqlite contém o HISTÓRICO e os FAVORITOS do usuário.' -ForegroundColor Red
                    if ((Read-Host '   Digite SIM para ativar') -ceq 'SIM') { $Script:Config.LimparDadosPessoaisFirefox = $true; Write-Log 'Operador autorizou a remoção de dados pessoais do Firefox.' 'AVISO' }
                } else { $Script:Config.LimparDadosPessoaisFirefox = $false }
            }
            '14' { & $liga 'PermitirPoliticaLocal180' 'Remove perfis com uso local há mais de 180 dias, SEMPRE com backup verificado (exige destino no item 11).' 'Política Local >180 dias' }
            '15' { & $liga 'PermitirPoliticaAD9Meses' 'Remove SEM BACKUP o perfil local de contas de domínio sem logon no AD há mais de 9 meses (independente do uso local). A conta no AD é preservada.' 'Política AD >9 meses' }
            '16' { & $liga 'PermitirPoliticaLocal365' 'Remove SEM BACKUP perfis (e contas locais sem perfil) com uso local há mais de 365 dias.' 'Política Local >365 dias' }
            '17' { & $liga 'PermitirRemoverContaLocal' 'Para identidades LOCAIS a exclusão remove a CONTA e o perfil (as duas ações aparecem no plano).' 'Remoção de conta local' }
            '0' { return }
            default { }
        }
    }
}

# =============================================================================
#  SEÇÃO 15 — MODO CORPORATIVO (conservador por padrão)
# =============================================================================


function Get-TarefasNormalizadas {
    <#
      Aceita, de forma equivalente:
         -Tarefas Diagnostico,Hora
         -Tarefas "Diagnostico;Hora"
         -Tarefas "Diagnostico, Hora"
         -Tarefas @('Diagnostico','Hora')
      Normaliza (separadores, espaços, caixa) e valida item a item.
      Retorna Lista + Erros; no Corporativo, item inválido => código 7.
    #>
    param([string[]]$Entrada)

    $validas = Get-TarefasValidas
    $lista = @(); $erros = @()
    foreach ($bruto in @($Entrada)) {
        if (-not $bruto) { continue }
        foreach ($parte in ($bruto -split '[,;]+')) {
            $t = $parte.Trim()
            if (-not $t) { continue }
            $descont = @($Script:TarefasDescontinuadas.Keys | Where-Object { $_ -ieq $t })
            if ($descont.Count -gt 0) { $erros += $Script:TarefasDescontinuadas[$descont[0]]; continue }
            $match = $validas | Where-Object { $_ -ieq $t } | Select-Object -First 1
            if (-not $match) { $erros += "Tarefa desconhecida: '$t'. Valores aceitos: $($validas -join ', ')."; continue }
            if ($lista -contains $match) { continue }   # duplicata é apenas ignorada
            $lista += $match
        }
    }
    return [pscustomobject]@{ Lista = @($lista); Erros = @($erros) }
}


# =============================================================================
#  SEÇÃO 16 — INICIALIZAÇÃO E PONTO DE ENTRADA
# =============================================================================

function Initialize-Application {
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
    try { $Host.UI.RawUI.WindowTitle = "$Script:AppNome v$Script:Versao" } catch { }

    $Script:Estado.ModoEfetivo = $Modo
    if ($Modo -eq 'Corporativo') { $Script:Silencioso = $true; $Script:NaoPausar = $true }

    # --- 1) configuração (fail-closed) ---
    $res = Import-AppConfig -Caminho $ConfigPath
    $Script:Config = $res.Config
    $Script:Estado.ConfigOrigem = $res.Origem
    $errosCfg = @($res.Erros)

    # --- 2) ambiente (necessário para regras cruzadas) ---
    $Script:Ambiente = Get-SystemInformation
    # rc4 — identidade da sessão/execução para o cabeçalho (cache; SÓ exibição).
    # Silencioso/Corporativo não exibe cabeçalho: não coleta.
    if (-not $Silencioso) { try { $null = Update-IdentidadeSessao } catch { $Script:Estado.Identidade = $null } }

    $coer = Test-ConfigCoerencia -Config $Script:Config -Ambiente $Script:Ambiente
    $errosCfg += @($coer.Erros)
    $avisosCfg = @($res.Avisos) + @($coer.Avisos)

    # --- 3) parâmetros sobrepõem o arquivo ---
    if ($DiasInatividade) { $Script:Config.DiasInatividade = $DiasInatividade }
    if ($Script:Config.ModoSimulacao -or $Simular -or $Modo -in @('Simulacao', 'Auditoria')) { $Script:Estado.Simulacao = $true }
    if ($Modo -eq 'Auditoria') { $Script:Estado.DestrutivoBloqueado = $true }

    # --- 4) decisão fail-closed sobre configuração inválida ---
    $configInvalida = $errosCfg.Count -gt 0
    $abortar = $false
    if ($configInvalida) {
        if ($res.Explicito -or $Modo -eq 'Corporativo') { $abortar = $true }
        else { $Script:Config = Disable-OperacoesDestrutivas -Config (Get-DefaultConfig) -Motivo 'configuração inválida' }
    }

    # --- 5) log (mesmo em caso de aborto, para deixar rastro) ---
    Start-Logging -Config $Script:Config -Ambiente $Script:Ambiente

    foreach ($e in $errosCfg)  { Write-Log "CONFIGURAÇÃO: $e" 'ERRO' }
    foreach ($a in $avisosCfg) { Write-Log "CONFIGURAÇÃO: $a" 'AVISO' }

    if ($abortar) {
        Write-Log 'Execução abortada: configuração inválida em contexto que exige fail-closed (-ConfigPath explícito ou modo Corporativo).' 'ERRO'
        Set-StatusModulo 'Configuração' 'FALHOU'
        return $Script:ExitCode.ConfiguracaoInvalida
    }
    if ($configInvalida) {
        Write-Log 'Prosseguindo com PADRÕES INTERNOS SEGUROS. Todas as operações destrutivas ficam bloqueadas nesta execução.' 'AVISO'
        Set-StatusModulo 'Configuração' 'PARCIAL'
    }

    if ($Script:Estado.LogIndisponivel) { return $Script:ExitCode.ConfiguracaoInvalida }

    if (-not $Script:Ambiente.Suportado) {
        Write-Log ('Ambiente não suportado: {0}' -f $Script:Ambiente.MotivoNaoSuporte) 'ERRO'
        return $Script:ExitCode.AmbienteNaoSuportado
    }
    if (-not (Test-AssinaturaScript)) { return $Script:ExitCode.AssinaturaInvalida }
    if ($Script:Estado.Simulacao) { Write-Log 'MODO SIMULAÇÃO ATIVO — nenhuma alteração será realizada.' 'SIM' }
    if ($Script:Estado.DestrutivoBloqueado) { Write-Log 'Operações destrutivas bloqueadas nesta execução.' 'INFO' }
    # 7.5 — -DiasInatividade é LEGADO: a Local >180 dias tem período fixo
    if ($DiasInatividade -and $DiasInatividade -ne 180) {
        Write-Log ('-DiasInatividade {0}: a Local >180 dias tem período FIXO; ela fica BLOQUEADA [MIGRACAO] nesta execução (remova o parâmetro ou use 180).' -f $DiasInatividade) 'AVISO'
    }

    Initialize-RaizesTemporarias -Config $Script:Config
    # 7.5 — cores validadas pela paleta efetiva (só leitura; o terminal nunca é alterado)
    try { Initialize-TemaCores } catch { $Script:Estado.TemaCores = $null }
    return $Script:ExitCode.Sucesso
}


# =============================================================================
#  IMPORTAÇÃO CONTROLADA (testes) — 7.4.0
# =============================================================================
# Carregado com dot-source (". .\Manutencao-Windows.ps1"), o arquivo define
# funções e estado e PARA na linha abaixo: nada de diagnóstico de launcher,
# nada de Invoke-Main. Tests\Harness.ps1 verifica, pelo parser, que todas as
# instruções anteriores são definições/atribuições sem efeito colateral e que
# esta é a primeira instrução executável. Não mova nem altere esta linha.
if ($MyInvocation.InvocationName -eq '.') { return }

# ---------------------------------------------------------------------------
if ($DiagnosticoLauncher) {
    foreach ($k in $PSBoundParameters.Keys) { Write-Output ('PARAM|{0}|{1}' -f $k, (@($PSBoundParameters[$k]) -join [char]0x00A7)) }
    # 7.4.0 — qual executável do PowerShell o launcher realmente iniciou.
    $hostExe = ''
    try { $hostExe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName } catch { }
    Write-Output ('PARAM|__Host|{0}' -f $hostExe)
    exit $DiagnosticoCodigoSaida
}

$ErrorActionPreference = 'Stop'
$codigoSaida = $Script:ExitCode.ErroGeral
try {
    $null = Invoke-Main     # 7.3.0: qualquer saída acidental é descartada
    $codigoSaida = [int]$Script:Estado.ExitCodeFinal
} catch {
    $msg = $_.Exception.Message
    Write-Host ''
    Write-Host "  [ERRO FATAL] $msg" -ForegroundColor Red
    if ($Script:Estado.LogFile) {
        try { Add-Content -LiteralPath $Script:Estado.LogFile -Encoding UTF8 -ErrorAction Stop -Value ("ERRO FATAL: $msg`r`n$($_.ScriptStackTrace)") } catch { }
    }
    $codigoSaida = $Script:ExitCode.ErroGeral
} finally {
    Exit-BloqueioManutencao
    if (-not $Silencioso) { Write-Host ''; Write-Host ("  Código de saída: {0}" -f $codigoSaida) -ForegroundColor DarkGray }
    # 7.4.0 — a instância criada pela auto-elevação abre outra janela, que
    # fechava sem permitir ler o relatório final (o .bat pausa só a original).
    if ($Elevado -and -not $NaoPausar -and -not $Silencioso) {
        try { Read-Host '  Pressione ENTER para fechar esta janela elevada' | Out-Null } catch { }
    }
}
exit $codigoSaida
