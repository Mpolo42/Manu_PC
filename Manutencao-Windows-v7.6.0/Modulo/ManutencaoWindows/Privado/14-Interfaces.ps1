# Manutenção Windows Unificada — módulo ManutencaoWindows (7.6.0)
# 14-Interfaces
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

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
        # 7.6 — opção [ADM] (modelo do menu) sem elevação: oferece o UAC. Recusou ou falhou => a opção é
        # CANCELADA (nada roda parcialmente). Elevou => a instância elevada já rodou; esta encerra.
        if (-not $Script:Ambiente.Administrador) {
            $modeloMenu = Get-ModeloMenuAtual
            if (Test-OpcaoExigeAdmin -Opcao $op -Modelo $modeloMenu) {
                $itemMenu = @(@($modeloMenu.Grupos) | ForEach-Object { @($_.Itens) } | Where-Object { "$($_.Numero)" -eq $op }) | Select-Object -First 1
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
