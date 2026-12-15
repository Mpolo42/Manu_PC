# Manutenção Windows Unificada — módulo ManutencaoWindows
# 01-Identidade-Estado
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 1 — IDENTIDADE, CÓDIGOS DE SAÍDA E ESTADO
# =============================================================================

# FONTE ÚNICA DA VERSÃO. Tools\Test-Pacote.ps1 recusa empacotar se .NOTES,
# launcher, config.json, README ou o nome do CHANGELOG divergirem deste valor.
$Script:Versao  = '8.0.0'
$Script:AppNome = 'Manutenção Windows Unificada'
$Script:TituloTela = 'Manutenção Windows'   # 7.5 — título da tela: "Manutenção Windows 7.5"
# 7.6 — o código mora em Modulo\ManutencaoWindows\Privado: a raiz do módulo é um nível
# acima e a do aplicativo, três (vale na importação do módulo e no dot-source dos testes).
# 7.7 — no pacote entregue o módulo vem EMPACOTADO (um único .psm1, sem Privado): aí este
# código roda na PRÓPRIA pasta do módulo. A raiz do módulo é a pasta que tem o manifesto;
# a do aplicativo fica dois níveis acima dela, nos dois formatos. $Script:ModuloEmpacotado
# é definido SÓ pelo cabeçalho do .psm1 empacotado (Tools\New-BundleModulo.ps1) — defini-lo
# aqui sobrescreveria o valor do cabeçalho, que roda antes desta região.
# Invoke-ManutencaoWindows substitui a entrada e a raiz pelo caminho REAL da execução.
$Script:RaizModulo = if ($PSScriptRoot) { if ([IO.File]::Exists([IO.Path]::Combine($PSScriptRoot, 'ManutencaoWindows.psd1'))) { [IO.Path]::GetFullPath($PSScriptRoot) } else { [IO.Path]::GetFullPath($PSScriptRoot + '\..') } } else { (Get-Location).Path }
$Script:RaizApp = if ($PSScriptRoot) { [IO.Path]::GetFullPath($Script:RaizModulo + '\..\..') } else { (Get-Location).Path }
$Script:CaminhoEntrada = [IO.Path]::Combine($Script:RaizApp, 'Manutencao-Windows.ps1')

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
    RequisitoIndisponivel = 10  # 7.6 — pré-voo: AD ou Secure Boot exigido pela tarefa pedida e indisponível
}

$Script:Estado = [ordered]@{
    RunId        = ([guid]::NewGuid()).ToString('N').Substring(0, 12).ToUpper()
    Inicio       = Get-Date
    InicioSeg    = 0.0            # 7.8 (QA-06) — início no relógio MONOTÔNICO (o Stopwatch abaixo começa junto): a duração nunca depende do relógio civil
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
    TelaAscii = $false             # 7.8 — símbolos da tela em ASCII (Test-TelaAscii; config TelaAscii / MW_TELA_ASCII=1)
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
    Equipamento = $null            # 7.3.7 — diagnóstico só de leitura do equipamento e do Windows (opção 7; tela e relatório)
    Analise = $null                # 8.0.0 — análise de problemas só de leitura (opção 17; tela, índice de saúde e relatório)
    Programas = $null              # 8.0.0 — programas instalados e itens de inicialização (opção 18; tela, CSV e relatório)
    Atendimento = $null            # 8.0.0 — chamado, técnico e observação desta sessão (opção 19; relatório e log)
    Servicing = $null              # DISM / SFC / CHKDSK
    PreparacaoConcluida = $false
    TarefasSolicitadas = @()       # tarefas explicitamente pedidas pelo operador
    ExitCodeElevado = $null       # código real devolvido pela instância elevada
    PreVoo = $null                # 7.6 — resultado do pré-voo (Corporativo): requisitos por tarefa
    PreVooCodigo = $null          # 7.6 — código do aborto do pré-voo (2 ou 10); nulo = aprovado/não executado
    EncerradoPorElevacao = $false # 7.6 — opção [ADM] do menu relançou a ferramenta elevada; esta instância só encerra
    AssinaturaOk = $null          # resultado de Test-AssinaturaScript
    DestrutivoBloqueado = $false  # trava geral de operações destrutivas
    StatusFinal  = 'INDETERMINADO'
    ExitCodeFinal = 1
    HistoricoPlanos = (New-Object System.Collections.ArrayList)   # 7.8 (QA-07) — TODOS os planos de políticas da sessão, na ordem
    Backups      = (New-Object System.Collections.ArrayList)      # 7.8 — evidências dos backups VERIFICADOS (manifesto, hash, limites)
    Publicacoes  = (New-Object System.Collections.ArrayList)      # 7.8 — artefatos publicados DEPOIS do fechamento (JSON, HTML) e o estado confirmado
    Fechamento   = $null                                          # 7.8 — snapshot imutável da execução (Close-SnapshotExecucao), fechado UMA vez
    FechamentoCanonico = $null                                    # 7.9 (R3) — texto canônico (JSON compacto) do snapshot no fechamento
    FechamentoSha256   = $null                                    # 7.9 (R3) — SHA-256 desse texto: toda leitura confere que nada foi alterado
    SelecaoSemBackup   = $null                                    # 7.9 — última sessão da seleção sem backup (plano, pré-seleção, escolha final, confirmação)
    SelecoesSemBackup  = (New-Object System.Collections.ArrayList)   # 7.9 — TODAS as sessões da seleção sem backup, na ordem (relatório)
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
# 7.8 (QA-03) — o que a SIMULAÇÃO teria feito: contadores próprios, nunca somados aos reais ($Script:Stats)
$Script:StatsSimulados = @{ ArquivosRemovidos = 0; ArquivosIgnorados = 0; EspacoLiberado = 0.0; UsuariosSelecionados = 0; UsuariosExcluidos = 0; BackupsCriados = 0 }
# 7.8 — registro de operações da sessão (OperationId, natureza) e totais de perfis da SESSÃO por identidade (QA-07)
$Script:RegistroOperacoes = New-Object System.Collections.ArrayList
$Script:SessaoPerfis = @{ Analisados = (New-Object 'System.Collections.Generic.HashSet[string]'); Elegiveis = (New-Object 'System.Collections.Generic.HashSet[string]')
                          SelecionadosReais = (New-Object 'System.Collections.Generic.HashSet[string]'); SelecionadosSimulados = (New-Object 'System.Collections.Generic.HashSet[string]') }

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
