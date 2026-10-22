# Manutenção Windows Unificada — módulo ManutencaoWindows
# 02-Configuracao
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.
# 7.9.1 — dividido por responsabilidade: aqui o ESQUEMA, os padrões e os validadores de
# formato; a carga fail-closed está em 02b-Configuracao-Carga e a coerência/degradação
# em 02c-Configuracao-Coerencia (definições só MOVIDAS: texto idêntico ao da 7.9.0).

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
    GerarRelatorioHtml         = @{ Tipo = 'bool'; Padrao = $true; Destrutiva = $false }   # Relatório principal local ao encerrar; continua opcional e sem abrir navegador.
    TelaAscii                  = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }   # 7.8 — símbolos da tela em ASCII (fontes raster / consoles sem "─")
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
    # 7.9 — SELEÇÃO SEM BACKUP (interativa, opções 5 e 13): uso local há 364 dias ou mais, OU há 270 dias ou
    # mais com a conta comprovadamente FORA do AD. Consentimento PRÓPRIO (as chaves Local365/AD9Meses não o
    # concedem) e VERSIONADO: VersaoRegraSelecaoSemBackup precisa ser a versão atual da regra
    # ($Script:VersaoRegraSelecaoSemBackup); outra versão (ou 0) = consentimento desatualizado => bloqueado.
    PermitirSelecaoSemBackup        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    VersaoRegraSelecaoSemBackup     = @{ Tipo = 'int'; Padrao = 0; Min = 0; Max = 1; Destrutiva = $true }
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
    # 7.6 — PowerShell 7: leituras por DC simultâneas (somente leitura); false = em sequência, como até a 7.5
    ColetaParalela                  = @{ Tipo = 'bool'; Padrao = $true; Destrutiva = $false }
    # 7.6 — telemetria estruturada (opt-in): o TOKEN nunca fica aqui — só o NOME da variável de ambiente que o contém
    TelemetriaHabilitada            = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }
    TelemetriaUrl                   = @{ Tipo = 'url'; Padrao = ''; Destrutiva = $false }
    TelemetriaVariavelToken         = @{ Tipo = 'identificador'; Padrao = 'MW_TELEMETRIA_TOKEN'; Destrutiva = $false }
    TelemetriaMascararIdentidade    = @{ Tipo = 'bool'; Padrao = $true; Destrutiva = $false }
    TelemetriaTimeoutSegundos       = @{ Tipo = 'int'; Padrao = 2; Min = 1; Max = 30; Destrutiva = $false }   # 7.7 — 5 -> 2 s: o envio é o último passo antes de a ferramenta terminar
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
