# Manutenção Windows Unificada — módulo ManutencaoWindows
# 09b-Perfis-Regras
# 8.0.0 — parte nova da DIVISÃO de 09-Identidade-Perfis.ps1 (as partes do módulo ficam com até 600 linhas): tipo de identidade, último uso do perfil, proteções, autorização por regra e a lista de inativos.
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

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
    } catch { <# NTUSER.DAT ilegível: a data sai das outras fontes #> }
    try {
        if (Test-Path -LiteralPath $Perfil.LocalPath) { $aux += [pscustomobject]@{ D = (Get-Item -LiteralPath $Perfil.LocalPath -Force).LastWriteTime; F = 'Pasta do perfil' } }
    } catch { <# pasta do perfil ilegível: a data sai das outras fontes #> }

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
      AUTORIZAÇÃO CENTRAL de exclusão (7.4.0). Consultada por Test-ProtectedUser,
      Assert-OperationAllowed (Perfil/Conta/Registro), Invoke-RevalidacaoImediata e
      pelas políticas — nenhum ponto de mutação decide sozinho. A decisão é a de
      Get-AutorizacaoRegra: 7.3.4 — SEM travas de configuração (sem trava global,
      chave por regra, consentimento nem backup); continuam a configuração inválida e
      o modo Auditoria, o escopo da regra, o Entra ID sempre preservado e a identidade
      indeterminada. -Tipo vazio avalia só o que não depende da identidade (usado antes
      de conhecê-la).
    #>
    # 7.5 — aceita as REGRAS (Local180, AD9Meses, Local365) e, por
    # compatibilidade, os nomes antigos: Manual -> Local180, Inativos365 ->
    # Local365, Inativos9MesesAD -> AD9Meses. A decisão é a de Get-AutorizacaoRegra.
    param([ValidateSet('Manual', 'Inativos365', 'Inativos9MesesAD', 'Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao')][string]$Politica = $Script:Estado.PoliticaAtiva,
          [string]$Tipo = '', [switch]$SemPerfil)
    $regra = ConvertTo-RegraPerfil $Politica
    $a = Get-AutorizacaoRegra -Regra $regra -Tipo $Tipo -Config $Script:Config -ModoEfetivo $Script:Estado.ModoEfetivo `
                              -DestrutivoBloqueado ([bool]$Script:Estado.DestrutivoBloqueado) -SemPerfil ([bool]$SemPerfil)
    return [pscustomobject]@{ Autorizado = $a.Autorizado; Motivos = @($a.Motivos); Politica = $Politica; Regra = $regra; Tipo = $Tipo }
}

function ConvertTo-RegraPerfil {
    <# PURA (7.5): nome de política antigo ou regra -> regra (Local180 | AD9Meses | Local365; 7.9: SemBackupSelecao). #>
    param([string]$Politica)
    switch ($Politica) {
        'SemBackupSelecao' { return 'SemBackupSelecao' }   # 7.9 — nunca vira outra regra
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
      PURA (7.5): AUTORIZAÇÃO de UMA regra para um tipo de identidade.
      7.3.4 — SEM TRAVAS (decisão do usuário: "remover as travas do código"): não há mais trava
      global, chave por regra, consentimento da seleção, formato mínimo do config.json, backup
      obrigatório nem permissão por tipo para DOMÍNIO e CONTA LOCAL. As chaves antigas
      (ExcluirContasLocais, PermitirPolitica*, PermitirSelecaoSemBackup, VersaoRegraSelecaoSemBackup,
      PermitirRemoverPerfilDominio, PermitirRemoverContaLocal, PermitirRemoverPerfilEntraID,
      DestinoBackup...) são aceitas no config.json e IGNORADAS (legadas). -Config continua aceito
      por compatibilidade e não decide nada. Continua bloqueando:
        1. operações destrutivas travadas nesta execução (configuração inválida) e o modo
           Auditoria [DESTRUTIVO];
        2. escopo: a AD >9 meses só remove perfis de DOMÍNIO; a Local >180 dias e a seleção só
           removem PERFIS (conta sem perfil) [ESCOPO];
        3. tipo: Microsoft Entra ID SEMPRE preservado (papéis do Entra não verificáveis localmente;
           o usuário não o incluiu nos tipos liberados) [ENTRA]; identidade indeterminada nunca [TIPO].
      Nada aqui decide idade ou proteção — só permissão: administradores, sessão, perfil carregado,
      processos, SIDs protegidos, dependências e a prova de idade continuam em
      Get-MotivosProtecaoPerfil e Get-DecisaoPoliticaPerfil, e a revalidação imediata repete tudo
      antes de cada remoção. Regra satisfeita e NÃO autorizada é bloqueio explícito: nunca se tenta
      outra regra (ver Get-DecisaoPoliticaPerfil).
    #>
    param([Parameter(Mandatory = $true)][ValidateSet('Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao')][string]$Regra, [string]$Tipo = '', $Config,
          [string]$ModoEfetivo = 'Interativo', [bool]$DestrutivoBloqueado = $false, [bool]$SemPerfil = $false)
    $m = @()
    if ($DestrutivoBloqueado) { $m += '[DESTRUTIVO] operações destrutivas travadas nesta execução' }
    if ($ModoEfetivo -eq 'Auditoria') { $m += '[DESTRUTIVO] modo Auditoria não altera o sistema' }
    switch ($Regra) {
        'Local180'         { if ($SemPerfil) { $m += '[ESCOPO] conta sem perfil: a Local >180 dias só remove perfis' } }
        'AD9Meses'         { if ($Tipo -and $Tipo -ne 'Domínio') { $m += ('[ESCOPO] a AD >9 meses só remove perfis de conta de DOMÍNIO (tipo: {0})' -f $Tipo) } }
        'SemBackupSelecao' { if ($SemPerfil) { $m += '[ESCOPO] conta sem perfil: a seleção sem backup só remove PERFIS' } }
    }
    switch ($Tipo) {
        'EntraID'       { $m += '[ENTRA] perfil de conta Microsoft Entra ID: sempre preservado (papéis do Entra não verificáveis localmente)' }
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
