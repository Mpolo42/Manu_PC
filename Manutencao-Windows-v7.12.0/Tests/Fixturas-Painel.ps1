#Requires -Version 5.1
<#
.SYNOPSIS
    Cenários FICTÍCIOS do painel principal (carregar com dot-source DEPOIS do
    script principal e do Tests\Harness.ps1).

.DESCRIPTION
    Cada cenário descreve o estado que a coleta (opção 7 / preparação) teria
    deixado em $Script:Estado — nenhum dado vem do computador que roda os
    testes. Os objetos de TPM, Secure Boot e certificados UEFI são montados
    pelas próprias funções PURAS de decisão do script (Get-ResultadoTPM,
    Get-ResultadoSecureBoot, Get-EstadoCertificadosUEFI), então um cenário
    nunca "inventa" um estado que a coleta real não produziria.

    Nomes, computador, caminhos e horários são fictícios.
#>

$Script:FixturaColetaSeg = 1000.0
$Script:FixturaColetaUtc = [datetime]::SpecifyKind([datetime]'2026-09-26T17:05:00', [DateTimeKind]::Utc)
$Script:FixturaLog = 'C:\ProgramData\Manutencao-Windows\Logs\Manutencao_Windows_2026-09-26_140500_EXEMPLO00001.log'

function New-FixturaTPM {
    param([string]$Tipo = 'Conforme')
    switch ($Tipo) {
        'Conforme'    { return (Get-ResultadoTPM -Cim ([pscustomobject]@{ SpecVersion = '2.0, 0, 1.59'; IsEnabled_InitialValue = $true; IsActivated_InitialValue = $true }) -GetTpm ([pscustomobject]@{ TpmPresent = $true; TpmReady = $true; TpmEnabled = $true; TpmActivated = $true }) -CimFalhou $false -GetTpmFalhou $false) }
        'NaoPronto'   { return (Get-ResultadoTPM -Cim ([pscustomobject]@{ SpecVersion = '2.0, 0, 1.59'; IsEnabled_InitialValue = $true; IsActivated_InitialValue = $true }) -GetTpm ([pscustomobject]@{ TpmPresent = $true; TpmReady = $false; TpmEnabled = $true; TpmActivated = $true }) -CimFalhou $false -GetTpmFalhou $false) }
        'Desativado'  { return (Get-ResultadoTPM -Cim ([pscustomobject]@{ SpecVersion = '2.0, 0, 1.59'; IsEnabled_InitialValue = $false; IsActivated_InitialValue = $false }) -GetTpm ([pscustomobject]@{ TpmPresent = $true; TpmReady = $false; TpmEnabled = $false; TpmActivated = $false }) -CimFalhou $false -GetTpmFalhou $false) }
        'Ausente'     { return (Get-ResultadoTPM -Cim $null -GetTpm ([pscustomobject]@{ TpmPresent = $false; TpmReady = $false; TpmEnabled = $null; TpmActivated = $null }) -CimFalhou $false -GetTpmFalhou $false) }
        'Falhou'      { return (Get-ResultadoTPM -Cim $null -GetTpm $null -CimFalhou $true -GetTpmFalhou $true) }
        'Versao12'    { return (Get-ResultadoTPM -Cim ([pscustomobject]@{ SpecVersion = '1.2, 2, 3'; IsEnabled_InitialValue = $true; IsActivated_InitialValue = $true }) -GetTpm ([pscustomobject]@{ TpmPresent = $true; TpmReady = $true; TpmEnabled = $true; TpmActivated = $true }) -CimFalhou $false -GetTpmFalhou $false) }
        default       { throw "TPM de fixtura desconhecido: $Tipo" }
    }
}

function New-FixturaSecureBoot {
    param([string]$Tipo = 'Ativo')
    switch ($Tipo) {
        'Ativo'         { return (Get-ResultadoSecureBoot -Valor $true) }
        'Desativado'    { return (Get-ResultadoSecureBoot -Valor $false) }
        'NaoSuportado'  { return (Get-ResultadoSecureBoot -TipoErro 'PlatformNotSupportedException') }
        'SemPrivilegio' { return (Get-ResultadoSecureBoot -TipoErro 'UnauthorizedAccessException') }
        'Falhou'        { return (Get-ResultadoSecureBoot -TipoErro 'CmdletAusente') }
        default         { throw "Secure Boot de fixtura desconhecido: $Tipo" }
    }
}

function New-FixturaUEFI {
    <# Inventário no formato de Get-InventarioCertificadosUEFI, decidido por Get-EstadoCertificadosUEFI. #>
    param([string]$Status = 'Updated', [int64]$AvailableUpdates = 0, [int64]$Politica = 0, [int64]$Erro = 0,
          [int[]]$Eventos = @(), [string[]]$Falhas = @(), [object]$Tarefa = $true)
    $reg = [pscustomobject]@{ AvailableUpdates = $AvailableUpdates; AvailableUpdatesPolicy = $Politica; UEFICA2023Status = $Status
                              UEFICA2023Error = $Erro; UEFICA2023ErrorEvent = $null }
    $marc = [pscustomobject]@{ WindowsUEFICA2023NoDb = ($Status -eq 'Updated'); MicrosoftUEFICA2023NoDb = ($Status -eq 'Updated'); KEK2023 = ($Status -eq 'Updated'); Falha = $null }
    $est = Get-EstadoCertificadosUEFI -Registro $reg -Eventos $Eventos -Marcadores $marc
    $det = @(for ($i = 0; $i -lt $Eventos.Count; $i++) { [pscustomobject]@{ Id = $Eventos[$i]; TimeCreatedUtc = $Script:FixturaColetaUtc.AddMinutes(-30 + $i).ToString('o'); RecordId = 5000 + $i } })
    return [pscustomobject]@{ ConsultaRealizada = (@($Falhas).Count -eq 0); Falhas = @($Falhas); Ausentes = @(); Registro = $reg; Marcadores = $marc
                              Eventos = @($Eventos); EventosDetalhe = $det; TarefaExiste = $Tarefa; Estado = $est }
}

function New-FixturaDisco {
    param([double]$LivreGB = 82.3, [double]$TotalGB = 200, [string]$Erro)
    if ($Erro) { return [pscustomobject]@{ Unidade = 'C:'; Livre = $null; Total = $null; Percentual = $null; Erro = $Erro } }
    return [pscustomobject]@{ Unidade = 'C:'; Livre = [double]($LivreGB * 1GB); Total = [double]($TotalGB * 1GB); Percentual = [Math]::Round(($LivreGB / $TotalGB) * 100, 1); Erro = $null }
}

function New-FixturaSeguranca {
    <#
      Objeto no formato de $Script:Estado.Seguranca (rc2), com metadados de
      coleta. As fontes e o agregado vêm das funções PURAS do script
      (Get-FontesDiagnostico / Get-StatusAgregadoDiagnostico) quando existem.
    #>
    param($TPM, $SecureBoot, $CertificadosUEFI, $Disco = (New-FixturaDisco), [double]$ColetadoEmSeg = $Script:FixturaColetaSeg,
          [datetime]$ColetadoEmUtc = $Script:FixturaColetaUtc, [int]$Rodada = 1, [string]$Origem = 'Preparacao')
    $fontes = $null; $agr = $null
    if (Get-Command -Name 'Get-FontesDiagnostico' -ErrorAction SilentlyContinue) {
        $fontes = Get-FontesDiagnostico -TPM $TPM -SecureBoot $SecureBoot -Certificados $CertificadosUEFI -Disco $Disco
        $agr = Get-StatusAgregadoDiagnostico -Fontes $fontes
    }
    return [pscustomobject]@{
        RunId = $Script:Estado.RunId; TPM = $TPM; SecureBoot = $SecureBoot; CertificadosUEFI = $CertificadosUEFI; Disco = $Disco
        ColetadoEmUtc = $ColetadoEmUtc; ColetadoEmSeg = $ColetadoEmSeg; Origem = $Origem; Rodada = $Rodada
        Fontes = $fontes; Completo = $(if ($agr) { [bool]$agr.Realizado } else { $null }); Status = $(if ($agr) { $agr.Status } else { $null })
    }
}

function New-FixturaHora {
    param([string]$Tipo = 'Sincronizada')
    $base = [ordered]@{ RunId = $Script:Estado.RunId; Origem = 'Preparacao'; Tentado = $true; Realizado = $true; Simulado = $false
                        FonteAntes = 'a.ntp.exemplo'; FonteDepois = 'a.ntp.exemplo'; CodigoResync = 0; Alteracoes = @()
                        Inicio = '2026-09-26T14:04:40.0000000-03:00'; Fim = '2026-09-26T14:04:52.0000000-03:00'; DuracaoSegundos = 12; Tentativas = 1; ConcluidoEmSeg = 990; ValidadoUtc = $Script:FixturaColetaUtc.AddSeconds(-10) }
    switch ($Tipo) {
        'Sincronizada' { }
        'Bloqueada'    { $base.ValidadoUtc = $null; $base.Tentado = $false; $base.Realizado = $false; $base.FonteDepois = $null; $base.CodigoResync = $null }
        'Falhou'       { $base.ValidadoUtc = $null; $base.Realizado = $false; $base.CodigoResync = 1; $base.FonteDepois = 'Local CMOS Clock' }
        'Simulada'     { $base.ValidadoUtc = $null; $base.Tentado = $false; $base.Realizado = $false; $base.Simulado = $true }
        'Nenhuma'      { return $null }
    }
    return [pscustomobject]$base
}

function New-FixturaIdentidade {
    <#
      rc4 — identidade FICTÍCIA montada pelo construtor puro do próprio script
      (ConvertTo-IdentidadeSessao): sessão (WTS) e execução (token).
      -SessionId 0 = sem sessão interativa; -ErroWts/-ErroToken = falha.
    #>
    param([string]$Dominio = 'PC-EXEMPLO', [string]$Usuario = 'tecnico', [string]$ContaExecucao = 'PC-EXEMPLO\tecnico',
          [object]$SessionId = 1, [int]$Protocolo = 0, [int]$Estado = 0, [string]$ErroWts, [string]$ErroToken, [switch]$Representacao)
    $wts = if ($null -ne $SessionId -and [int]$SessionId -gt 0) { [pscustomobject]@{ SessionId = [int]$SessionId; Usuario = $Usuario; Dominio = $Dominio; Estacao = 'Console'; EstadoConexao = $Estado; Protocolo = $Protocolo
                                                                                 Erro = $(if ($ErroWts) { $ErroWts } else { $null }) } } else { $null }
    $tok = [pscustomobject]@{ Conta = $(if ($ErroToken) { $null } else { $ContaExecucao }); Sid = 'S-1-5-21-1000-2000-3000-1001'; EhSistema = ($ContaExecucao -eq 'NT AUTHORITY\SYSTEM')
                              Representacao = [bool]$Representacao; Erro = $(if ($ErroToken) { $ErroToken } else { $null }) }
    return (ConvertTo-IdentidadeSessao -SessionId $SessionId -Wts $wts -Token $tok -ColetadaEmSeg $Script:FixturaColetaSeg -ColetadaEmUtc $Script:FixturaColetaUtc)
}

function Get-FixturasPainel {
    <# Lista ordenada dos cenários exigidos + um cenário pós-opção 12. #>
    $f = New-Object System.Collections.ArrayList
    $novo = { param($Nome, $Descricao, $Seguranca, [double]$Idade = 180, [bool]$Adm = $true, $Hora = (New-FixturaHora), [hashtable]$Config = @{}, [bool]$Simulacao = $false,
                    $Tentativa = $null, $SolicitacaoUEFI = $null, [bool]$VerificacaoInicial = $true, $Identidade = $null, [hashtable]$Ingresso = $null, $ConsultaAD = $null)
        if (-not $Identidade) { $Identidade = New-FixturaIdentidade }
        [void]$f.Add([pscustomobject]@{ Nome = $Nome; Descricao = $Descricao; Seguranca = $Seguranca; AgoraSeg = $Script:FixturaColetaSeg + $Idade
                                        Administrador = $Adm; Hora = $Hora; Config = $Config; Simulacao = $Simulacao; Tentativa = $Tentativa
                                        SolicitacaoUEFI = $SolicitacaoUEFI; VerificacaoInicial = $VerificacaoInicial; Identidade = $Identidade
                                        Ingresso = $Ingresso; ConsultaAD = $ConsultaAD }) }
    # rc6 — ingresso AD coletado (Win32_ComputerSystem.Domain) e última avaliação AD fictícia
    $ad = { param([string]$Dns) @{ PartOfDomain = $true; DominioDNS = $Dns; Workgroup = $null; TipoIngresso = "Domínio Active Directory ($Dns)" } }
    $consultaAD = { param([string]$Status, [double]$Seg = ($Script:FixturaColetaSeg + 60)) [pscustomobject]@{ Politica = 'Inativos9MesesAD'; Modo = 'Avaliacao'; StatusConsultaAD = $Status; ColetadaEmSeg = $Seg
                    LimiteUtc = $Script:FixturaColetaUtc.AddMonths(-9).ToString('o'); Contadores = [ordered]@{ Perfis = 4; ForaDoEscopo = 1; Bloqueados = 1; ConsultadosAD = 2; AtivosAD = 1; Desconhecidos = 1; FalhasAD = 0; Candidatos = 0; Autorizados = 0; Simulados = 0; Removidos = 0; Abortados = 0; Falhas = 0 }
                    Alvos = @() } }
    $ok = { New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'Updated') }

    & $novo 'TodosConformes' 'TPM pronto, Secure Boot ativo, certificados 2023 aplicados; consulta recente' (& $ok)
    & $novo 'TpmNaoPronto' 'TPM 2.0 presente, porém não pronto para uso' (New-FixturaSeguranca -TPM (New-FixturaTPM 'NaoPronto') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'Updated'))
    & $novo 'SecureBootDesativado' 'Secure Boot desativado no firmware; migração 2023 não iniciada' (New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Desativado') -CertificadosUEFI (New-FixturaUEFI -Status 'NotStarted'))
    & $novo 'UefiAguardandoReinicio' 'Solicitação oficial em curso: AvailableUpdates=0x4100, evento 1800' (New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'InProgress' -AvailableUpdates 0x4100 -Eventos @(1800))) -Config @{ PermitirAtualizacaoCertificadosUEFI = $true }
    & $novo 'GerenciadoPorPolitica' 'Atualização conduzida por política corporativa (AvailableUpdatesPolicy)' (New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'InProgress' -AvailableUpdates 0x5944 -Politica 0x5944))
    & $novo 'AcessoNegado' 'Sessão sem elevação: TPM e tarefa ilegíveis, Secure Boot com acesso negado' (New-FixturaSeguranca -TPM (New-FixturaTPM 'Falhou') -SecureBoot (New-FixturaSecureBoot 'SemPrivilegio') -CertificadosUEFI (New-FixturaUEFI -Status 'NotStarted' -Falhas @('tarefa \Microsoft\Windows\PI\Secure-Boot-Update: Acesso negado.') -Tarefa $null)) -Adm $false -Hora (New-FixturaHora 'Bloqueada')
    & $novo 'CacheAusente' 'Verificação inicial desativada na configuração; nada consultado ainda' $null -Hora (New-FixturaHora 'Nenhuma') -Config @{ VerificarSegurancaNoInicio = $false; SincronizarHoraNoInicio = $false } -VerificacaoInicial $false
    & $novo 'CacheAntigo' 'Última consulta há 3 horas' (& $ok) -Idade 10800
    $tent = [pscustomobject]@{ InicioUtc = $Script:FixturaColetaUtc.AddMinutes(65); InicioSeg = $Script:FixturaColetaSeg + 3900; Origem = 'Menu'; Concluida = $false; Erro = 'Get-InventarioCertificadosUEFI: tempo esgotado (simulado)' }
    & $novo 'FalhaAtualizacao' 'Opção 7 falhou; os dados exibidos são da consulta anterior' (& $ok) -Idade 3960 -Tentativa $tent
    & $novo 'ModoSimulacao' 'Simulação ativa; atualização UEFI habilitada na configuração' (New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'NotStarted')) -Simulacao $true -Hora (New-FixturaHora 'Simulada') -Config @{ PermitirAtualizacaoCertificadosUEFI = $true }
    $sol = [pscustomobject]@{ TentadaEmUtc = $Script:FixturaColetaUtc.AddMinutes(4); TentadaEmSeg = $Script:FixturaColetaSeg + 240; Registrada = $true; Resultado = 'NaoIniciado' }
    & $novo 'AposOpcao12' 'Opção 12 registrou a solicitação depois da última consulta' (New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'NotStarted')) -Idade 300 -SolicitacaoUEFI $sol -Config @{ PermitirAtualizacaoCertificadosUEFI = $true }
    # rc4 — executando com OUTRA conta (RunAs) numa sessão RDP de domínio
    & $novo 'ExecucaoOutraConta' 'Sessão RDP de EMPRESA\maria; ferramenta executada como EMPRESA\suporte.admin (RunAs)' (& $ok) `
        -Identidade (New-FixturaIdentidade -Dominio 'EMPRESA' -Usuario 'maria' -ContaExecucao 'EMPRESA\suporte.admin' -SessionId 3 -Protocolo 2) -Ingresso (& $ad 'empresa.exemplo')
    # rc4 — nomes longos e acentuados (quebra sem cortar a identidade)
    & $novo 'IdentidadeLonga' 'Domínio e contas longos com acentos; execução com outra conta, sem elevação' (& $ok) -Adm $false `
        -Identidade (New-FixturaIdentidade -Dominio 'CONTOSO-CORPORATE-EMEA' -Usuario 'maria.conceição.albuquerque.silva' -ContaExecucao 'CONTOSO-CORPORATE-EMEA\suporte.nível3.estações.regionais' -SessionId 2 -Protocolo 2) `
        -Ingresso (& $ad 'corp.contoso-corporate-emea.exemplo')
    # rc6 — contexto de domínio: AD inacessível (logon em cache), conta local numa máquina do AD,
    # SYSTEM na sessão 0 e usuário de outro domínio (confiança) numa máquina de empresa.exemplo
    & $novo 'AdIndisponivel' 'Sessão de domínio com logon em cache; a última avaliação AD não alcançou nenhum DC' (& $ok) `
        -Identidade (New-FixturaIdentidade -Dominio 'EMPRESA' -Usuario 'maria' -ContaExecucao 'EMPRESA\maria') -Ingresso (& $ad 'empresa.exemplo') -ConsultaAD (& $consultaAD 'Indisponivel')
    & $novo 'ContaLocalEmMaquinaAD' 'Conta LOCAL PC-EXEMPLO\tecnico numa máquina ingressada em empresa.exemplo; consulta AD completa' (& $ok) `
        -Identidade (New-FixturaIdentidade) -Ingresso (& $ad 'empresa.exemplo') -ConsultaAD (& $consultaAD 'Completa')
    & $novo 'SessaoSistema' 'Execução como SYSTEM na sessão 0 (tarefa/psexec): sem sessão interativa' (& $ok) `
        -Identidade (New-FixturaIdentidade -SessionId 0 -ContaExecucao 'NT AUTHORITY\SYSTEM') -Ingresso (& $ad 'empresa.exemplo')
    & $novo 'DominioDiferente' 'Usuário PARCEIRO\joao (domínio de confiança) numa máquina de empresa.exemplo; consulta AD parcial' (& $ok) `
        -Identidade (New-FixturaIdentidade -Dominio 'PARCEIRO' -Usuario 'joao' -ContaExecucao 'PARCEIRO\joao' -SessionId 4 -Protocolo 2) -Ingresso ((& $ad 'empresa.exemplo') + @{ EnderecosIP = [pscustomobject]@{ Consultado = $true; Erro = $null; Enderecos = @([pscustomobject]@{ Endereco = '10.20.30.40'; Interface = 'Ethernet'; Gateway = $true; Apipa = $false }, [pscustomobject]@{ Endereco = '172.16.5.9'; Interface = 'VPN'; Gateway = $false; Apipa = $false }) } }) -ConsultaAD (& $consultaAD 'Parcial')
    return @($f)
}

function Set-EstadoFixtura {
    <#
      Aplica um cenário ao estado do script (dentro da sandbox). Ambiente e log
      são fictícios. O relógio monotônico é simulado para a idade do cenário.
    #>
    param([Parameter(Mandatory = $true)]$Fixtura)
    $Script:Config = Get-DefaultConfig
    foreach ($k in @($Fixtura.Config.Keys)) { $Script:Config[$k] = $Fixtura.Config[$k] }
    $Script:Ambiente = [pscustomobject]@{
        Administrador = [bool]$Fixtura.Administrador; UsuarioSID = 'S-1-5-21-1000-2000-3000-1001'; Usuario = 'tecnico'; Sessoes = @(); SessoesCompleto = $true
        PartOfDomain = $false; PapelMaquina = 1; PapelMaquinaTexto = 'Estação'; Computador = 'PC-EXEMPLO'; SO = 'Microsoft Windows 11 Pro'
        Versao = '10.0.26100'; Build = 26100; Arquitetura = '64 bits'; Geracao = 'Windows 11'; TipoIngresso = 'Workgroup'; PerfilAmbiente = 'Doméstico/pequeno escritório'
        Suportado = $true
        # rc6 — ingresso da máquina como Get-SystemInformation o coleta
        IngressoVerificado = $true; Workgroup = 'WORKGROUP'; DominioDNS = $null; EntraJoined = $false
        # rc8 — IP (fictício, faixa privada) como Get-EnderecosIP o coleta
        EnderecosIP = [pscustomobject]@{ Consultado = $true; Erro = $null; Enderecos = @([pscustomobject]@{ Endereco = '192.168.0.10'; Interface = 'Ethernet'; Gateway = $true; Apipa = $false }) }
    }
    # rc6 — cenários de domínio: ingresso AD (DNS coletado, nunca deduzido do NetBIOS)
    if ($Fixtura.PSObject.Properties['Ingresso'] -and $Fixtura.Ingresso) {
        foreach ($k in @($Fixtura.Ingresso.Keys)) { $Script:Ambiente | Add-Member -NotePropertyName $k -NotePropertyValue $Fixtura.Ingresso[$k] -Force }
    }
    if ($Script:Estado.Contains('PoliticaInativosAD')) { $Script:Estado.PoliticaInativosAD = $(if ($Fixtura.PSObject.Properties['ConsultaAD']) { $Fixtura.ConsultaAD } else { $null }) }
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = [bool]$Fixtura.Simulacao
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ConfigDegradada = $false
    $Script:Estado.LogFile = $Script:FixturaLog
    $Script:Estado.Seguranca = $Fixtura.Seguranca
    $Script:Estado.Hora = $Fixtura.Hora
    if ($Script:Estado.Contains('Identidade')) { $Script:Estado.Identidade = $Fixtura.Identidade }   # rc4
    foreach ($k in @('DiagnosticoTentativa', 'SolicitacaoUEFI')) { if ($Script:Estado.Contains($k)) { $Script:Estado[$k] = $null } }
    if ($Script:Estado.Contains('DiagnosticoTentativa')) { $Script:Estado.DiagnosticoTentativa = $Fixtura.Tentativa }
    if ($Script:Estado.Contains('SolicitacaoUEFI')) { $Script:Estado.SolicitacaoUEFI = $Fixtura.SolicitacaoUEFI }
    $Script:FixturaAgoraSeg = [double]$Fixtura.AgoraSeg
    Set-Mock 'Get-SegundosMonotonicos' { return $Script:FixturaAgoraSeg }
}
