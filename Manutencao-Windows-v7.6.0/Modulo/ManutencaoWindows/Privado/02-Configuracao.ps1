# Manutenção Windows Unificada — módulo ManutencaoWindows (7.6.0)
# 02-Configuracao
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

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
    # 7.6 — PowerShell 7: leituras por DC simultâneas (somente leitura); false = em sequência, como até a 7.5
    ColetaParalela                  = @{ Tipo = 'bool'; Padrao = $true; Destrutiva = $false }
    # 7.6 — telemetria estruturada (opt-in): o TOKEN nunca fica aqui — só o NOME da variável de ambiente que o contém
    TelemetriaHabilitada            = @{ Tipo = 'bool'; Padrao = $false; Destrutiva = $false }
    TelemetriaUrl                   = @{ Tipo = 'url'; Padrao = ''; Destrutiva = $false }
    TelemetriaVariavelToken         = @{ Tipo = 'identificador'; Padrao = 'MW_TELEMETRIA_TOKEN'; Destrutiva = $false }
    TelemetriaMascararIdentidade    = @{ Tipo = 'bool'; Padrao = $true; Destrutiva = $false }
    TelemetriaTimeoutSegundos       = @{ Tipo = 'int'; Padrao = 5; Min = 1; Max = 30; Destrutiva = $false }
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
            'url' {
                # 7.6 — URL do coletor de telemetria: vazio = nenhum; senão https (http só para o próprio computador)
                if ($v -isnot [string]) { $erros += "'$nome' deve ser um texto (URL). Recebido: $tipoRecebido." }
                elseif (-not $v.Trim()) { $cfg[$destino] = '' }
                else { $vu = Test-UrlTelemetria -Url $v.Trim(); if ($vu.Valida) { $cfg[$destino] = $v.Trim() } else { $erros += ("'{0}' inválida: {1}." -f $nome, $vu.Motivo) } }
            }
            'identificador' {
                # 7.6 — nome (de variável de ambiente): letras, dígitos e _, sem começar por dígito
                if ($v -isnot [string] -or $v -notmatch '^[A-Za-z_][A-Za-z0-9_]{0,63}$') { $erros += ("'{0}' deve ser um nome de variável (letras, dígitos e _). Recebido: '{1}'." -f $nome, $v) }
                else { $cfg[$destino] = $v }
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
