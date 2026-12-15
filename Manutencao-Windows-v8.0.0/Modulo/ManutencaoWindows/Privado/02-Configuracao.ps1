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
    # 7.5). 7.3.4 — não bloqueia mais nada (até a 7.3.3 a versão 1 bloqueava as
    # políticas de exclusão com [MIGRACAO]); continua no relatório.
    VersaoConfig               = @{ Tipo = 'int';  Padrao = 2;     Min = 1; Max = 2; Destrutiva = $false }
    # LEGADA (7.5): a política Local180 tem período FIXO de 180 dias. 7.3.4 — o
    # valor é ignorado (antes, diferente de 180 bloqueava a Local180 [MIGRACAO]).
    DiasInatividade            = @{ Tipo = 'int';  Padrao = 180;   Min = 1; Max = 3650; Destrutiva = $false; Legada = 'a política Local >180 dias tem período FIXO (180 dias): o valor é ignorado' }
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
    # 7.3.4 — SEM TRAVAS (pedido do usuário: "remover as travas do código"): a
    # exclusão de perfis não depende mais de chaves. As antigas travas ficam
    # LEGADAS — aceitas no config.json (o arquivo antigo continua válido), sem
    # efeito, com aviso na carga. Proteções (administradores, sessão, perfil
    # carregado, processos, SIDs protegidos, prova de idade, revalidação,
    # confirmação "EXCLUIR <n>", Auditoria/Simulação) continuam todas.
    ExcluirContasLocais        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'a exclusão de perfis não tem mais trava global (7.3.4): o valor é ignorado' }
    PermitirRemoverPerfilDominio = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'perfis de conta de DOMÍNIO são removíveis pelas regras (7.3.4): o valor é ignorado' }
    # Entra ID continua SEMPRE preservado (papéis do Entra não são verificáveis localmente)
    PermitirRemoverPerfilEntraID = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'perfis Microsoft Entra ID são SEMPRE preservados (papéis não verificáveis localmente): o valor é ignorado' }
    ForcarEncerramentoProcessos  = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true }
    # 7.5 — identidade LOCAL: a exclusão remove a CONTA e o perfil (contrato
    # conta+perfil; nunca vira "só o perfil"). 7.3.4 — sem chave de permissão.
    PermitirRemoverContaLocal  = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'contas LOCAIS são removíveis pelas regras, conta e perfil (7.3.4): o valor é ignorado' }
    # LEGADA (7.5): esta chave não liga nem desliga nada.
    CriarBackupPerfil          = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false; Legada = 'nenhuma regra faz backup (7.3.4): o valor é ignorado' }
    # LEGADA (7.3.4): era o destino do backup verificado da Local180 — nenhuma regra faz backup.
    DestinoBackup              = @{ Tipo = 'path'; Padrao = '';      Destrutiva = $false; Legada = 'nenhuma regra faz backup (7.3.4): o destino é ignorado' }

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
    VerificarIntegridadeBackupPorHash = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false; Legada = 'nenhuma regra faz backup (7.3.4): o valor é ignorado' }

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
    # Precedência: Local365 > AD9Meses > Local180 > preservar. 7.3.4 — SEM
    # TRAVAS e SEM BACKUP: as chaves por regra e o consentimento da seleção são
    # LEGADOS (aceitos, ignorados, com aviso).
    #   Local180 : uso local há mais de 180 dias (fixo) — SEM backup (7.3.4)
    #   AD9Meses : último logon no AD há mais de 9 meses de calendário, independente
    #              do uso local; remove só o perfil local — SEM backup
    #   Local365 : uso local há mais de 365 dias — SEM backup; precede as demais
    PermitirPoliticaLocal180        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'a Local >180 dias não tem mais chave própria (7.3.4): o valor é ignorado' }
    PermitirPoliticaAD9Meses        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'a AD >9 meses não tem mais chave própria (7.3.4): o valor é ignorado' }
    PermitirPoliticaLocal365        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'a Local >365 dias não tem mais chave própria (7.3.4): o valor é ignorado' }
    # 7.9 — SELEÇÃO SEM BACKUP (interativa, opções 5 e 13): uso local há 364 dias ou mais, OU há 270 dias ou
    # mais com a conta comprovadamente FORA do AD. 7.3.4 — sem consentimento em chave (as duas são legadas);
    # a regra continua versionada ($Script:VersaoRegraSelecaoSemBackup) nos registros e relatórios.
    PermitirSelecaoSemBackup        = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'a seleção sem backup não tem mais consentimento em chave (7.3.4): o valor é ignorado' }
    VersaoRegraSelecaoSemBackup     = @{ Tipo = 'int'; Padrao = 0; Min = 0; Max = 1; Destrutiva = $true; Legada = 'a seleção sem backup não tem mais consentimento em chave (7.3.4): o valor é ignorado' }
    # SIDs protegidos ADICIONAIS (contas ou grupos): conta com esse SID, membro
    # (transitivo) de grupo local com esse SID ou com o SID nos grupos do token
    # do AD (tokenGroups) nunca é removida.
    SidsProtegidosAdicionais        = @{ Tipo = 'array<sid>'; Padrao = @(); Destrutiva = $false }
    # Cores da tela: Auto valida a paleta EFETIVA do console (contraste WCAG
    # >= 4,5:1) e, sem paleta verificável (ex.: Windows Terminal), usa a cor
    # padrão do tema; Claro/Escuro forçam o mapa validado para esse fundo;
    # SemCores desliga as cores. Esses quatro nunca alteram o terminal.
    # 7.3.2 — Azul: pinta o fundo do console de azul escuro com texto branco
    # enquanto o menu está aberto e devolve as cores originais ao sair.
    # 7.3.3 — Azul é o PADRÃO (a tela igual à imagem de referência): com VT, o
    # fundo é o azul-marinho #012456 (cor DarkBlue redefinida, também no
    # Windows Terminal); sem VT, como na 7.3.2. Auto continua disponível.
    TemaCores                       = @{ Tipo = 'enum'; Padrao = 'Azul'; Valores = @('Auto', 'Claro', 'Escuro', 'SemCores', 'Azul'); Destrutiva = $false }
    # LEGADAS (7.5) — aceitas para migração, não autorizam nada:
    PermitirRemoverPerfisInativosAD = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $true; Legada = 'substituída por PermitirPoliticaAD9Meses (VersaoConfig 2; AD independente do uso local)' }
    # 7.3.4 — o valor é ignorado (até a 7.3.3, false explícito bloqueava a AD9Meses [MIGRACAO]).
    PerfisInativosADSemBackup       = @{ Tipo = 'bool'; Padrao = $true;  Destrutiva = $true; Legada = 'nenhuma regra faz backup (7.3.4): o valor é ignorado' }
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
    # --- 7.3.6: rede (opção 15) — teste de conectividade guiado (somente leitura) ---
    # false = só a configuração local e o gateway; alvos "host:porta" (entrada inválida é ignorada com AVISO no teste)
    TestarConectividadeExterna      = @{ Tipo = 'bool'; Padrao = $true; Destrutiva = $false }
    AlvosConectividade              = @{ Tipo = 'array<string>'; Padrao = @('outlook.office365.com:443', 'login.microsoftonline.com:443'); Destrutiva = $false }
    TimeoutConectividadeSegundos    = @{ Tipo = 'int'; Padrao = 3; Min = 1; Max = 30; Destrutiva = $false }
    # 7.3.6 — impressão (opção 16): trabalho TRAVADO = com erro ou na fila há pelo menos estes minutos. Destrutiva:
    # define o que o item 2 pode remover (configuração degradada volta ao padrão)
    MinutosTrabalhoTravado          = @{ Tipo = 'int'; Padrao = 30; Min = 1; Max = 1440; Destrutiva = $true }
}

<#
Configuração padrão: dicionário ordenado com o valor "Padrao" de cada chave do esquema ($Script:Schema).
Usada sem config.json e como base segura quando a configuração lida é inválida.
#>
function Get-DefaultConfig {
    $c = [ordered]@{}
    foreach ($k in $Script:Schema.Keys) { $c[$k] = $Script:Schema[$k].Padrao }
    return $c
}

<#
Sintaxe de caminho: $true para vazio (não definido) ou para um caminho que o .NET consegue normalizar;
$false com caractere inválido ou formato recusado por GetFullPath. Não toca o disco.
#>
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
