# Manutenção Windows Unificada — módulo ManutencaoWindows
# 26b-Impressao-Acoes
# 7.3.6 — opção [16] Impressão do menu Técnico (continuação de 26-Impressao, que tem a coleta e as decisões puras):
# efeitos no serviço e na pasta da fila, as duas ações, os renderizadores PUROS e a tela do diagnóstico (o laço do
# submenu, Show-MenuImpressao, fica na 14e-Menus). Carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 26b — IMPRESSÃO: AÇÕES E TELAS (7.3.6)
#  Serviço ...... Stop-ServicoImpressao (Stop-Service -NoWait) e Start-ServicoImpressao (Start-Service num runspace com
#                 prazo), confirmados por Wait-EstadoServicoImpressao: Get-Service em SONDAGEM, por TENTATIVAS.
#  Pasta ........ Remove-ArquivosFilaSpool: revalida a pasta e cada arquivo; só *.SHD/*.SPL do 1º nível.
#  Ações ........ Invoke-RemocaoTrabalhosTravados e Invoke-ReinicioSpooler (regras de modo no comentário de cada uma).
#  Telas ........ Add-LinhasMenuImpressao, Add-LinhasEstadoImpressao e Add-LinhasPlanoImpressao (PURAS: modelo ->
#                 linhas de segmentos, cada linha <= Largura-1), escritas por Write-LinhasTela.
# =============================================================================

function Wait-EstadoServicoImpressao {
    <#
      EFEITO (leitura; 7.3.6): espera o serviço chegar a -Estado por SONDAGEM (Get-Service) — no máximo -Tentativas
      leituras, com Start-Sleep -IntervaloMs entre elas: conta TENTATIVAS, nunca o relógio de parede (o dublê do
      Start-Sleep dos testes não espera). Sem ServiceController.WaitForStatus. Devolve Atingido, Estado, Tentativas, Erro.
    #>
    param([Parameter(Mandatory = $true)][string]$Nome, [Parameter(Mandatory = $true)][string]$Estado, [int]$Tentativas = 60, [int]$IntervaloMs = 500)
    $n = [Math]::Max(1, $Tentativas); $ultimo = $null; $erro = $null
    for ($k = 1; $k -le $n; $k++) {
        try { $s = Get-Service -Name $Nome -ErrorAction Stop; $ultimo = "$($s.Status)"; $erro = $null } catch { $erro = Get-ErroDescricao $_ }
        if (-not $erro -and $ultimo -eq $Estado) { return [pscustomobject]@{ Atingido = $true; Estado = $ultimo; Tentativas = $k; Erro = $null } }
        if ($k -lt $n) { Start-Sleep -Milliseconds $IntervaloMs }
    }
    return [pscustomobject]@{ Atingido = $false; Estado = $ultimo; Tentativas = $n; Erro = $erro }
}

function Stop-ServicoImpressao {
    <#
      EFEITO (7.3.6; interna das ações): pede a parada SEM esperar (Stop-Service -NoWait — a espera do próprio cmdlet
      não tem prazo) e confirma por sondagem (Wait-EstadoServicoImpressao, -Tentativas x 500 ms). Devolve Ok, Pedido
      (o pedido foi aceito: o serviço pode estar parando e precisa ser religado), Estado e Erro.
    #>
    param([Parameter(Mandatory = $true)][string]$Nome, [int]$Tentativas = 60)
    try { Stop-Service -Name $Nome -NoWait -ErrorAction Stop -WarningAction SilentlyContinue }
    catch { return [pscustomobject]@{ Ok = $false; Pedido = $false; Estado = $null; Erro = (Get-ErroDescricao $_) } }
    $w = Wait-EstadoServicoImpressao -Nome $Nome -Estado 'Stopped' -Tentativas $Tentativas
    return [pscustomobject]@{ Ok = [bool]$w.Atingido; Pedido = $true; Estado = $w.Estado
                              Erro = $(if ($w.Atingido) { $null } elseif ($w.Erro) { $w.Erro } else { 'não parou no prazo ({0} leituras; estado {1})' -f $Tentativas, $w.Estado }) }
}

function Start-ServicoImpressao {
    <#
      EFEITO (7.3.6; interna das ações): Start-Service não tem -NoWait e espera SEM PRAZO enquanto o serviço está
      "iniciando": roda num runspace próprio com prazo (Invoke-ComTempoLimite, bloco autônomo) e o estado final é
      confirmado por sondagem (Wait-EstadoServicoImpressao). Devolve Ok, Estado e Erro.
    #>
    param([Parameter(Mandatory = $true)][string]$Nome, [int]$TimeoutSeg = 30, [int]$Tentativas = 10)
    $r = Invoke-ComTempoLimite -Bloco { param($N) Start-Service -Name $N -ErrorAction Stop -WarningAction SilentlyContinue } -Argumentos @($Nome) -TimeoutSeg $TimeoutSeg
    $w = Wait-EstadoServicoImpressao -Nome $Nome -Estado 'Running' -Tentativas $Tentativas
    $erro = if ($w.Atingido) { $null } elseif ($r -and $r.Erro) { "$($r.Erro)" } elseif ($w.Erro) { $w.Erro } else { 'não voltou a executar no prazo (estado {0})' -f $w.Estado }
    return [pscustomobject]@{ Ok = [bool]$w.Atingido; Estado = $w.Estado; Erro = $erro }
}

function Remove-ArquivosFilaSpool {
    <#
      EFEITO (7.3.6; interna de Invoke-ReinicioSpooler, com o Spooler PARADO): apaga SÓ os *.SHD e *.SPL do 1º nível da
      pasta da fila. Antes REVALIDA a pasta (existência, reparse point, Get-ValidacaoPastaSpool e a cadeia de ancestrais
      desde a raiz do Windows: Assert-NoUnsafeReparsePointChain -ConfirmarResolucao); cada arquivo é conferido de novo
      (arquivo comum, sem reparse, pai = a pasta, extensão .SHD/.SPL) e removido no PRÓPRIO try. Subpastas e outros
      arquivos ficam. Devolve Revalidada, Motivo, Apagados, Falhas, Bytes e Restantes (*.SHD/*.SPL relidos; -1 = não relidos).
    #>
    param([Parameter(Mandatory = $true)][string]$Pasta, [Parameter(Mandatory = $true)][string]$RaizSistema)
    $res = [ordered]@{ Revalidada = $false; Motivo = ''; Apagados = 0; Falhas = 0; Bytes = [double]0; Restantes = -1 }
    $ehFila = { param($F) ("$($F.Extension)" -ieq '.SHD') -or ("$($F.Extension)" -ieq '.SPL') }
    try {
        $existe = [bool](Test-Path -LiteralPath $Pasta -PathType Container); $rep = $false
        if ($existe) { $rep = Test-EhReparsePoint (Get-Item -LiteralPath $Pasta -Force -ErrorAction Stop) }
    } catch { $res.Motivo = 'pasta inacessível na revalidação: ' + (Get-ErroDescricao $_); return [pscustomobject]$res }
    $v = Get-ValidacaoPastaSpool -Caminho $Pasta -RaizSistema $RaizSistema -Existe $existe -Reparse $rep
    if (-not $v.Valida) { $res.Motivo = $v.Motivo; return [pscustomobject]$res }
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $v.Caminho -Ancora $RaizSistema -Rotulo 'Pasta da fila' -ConfirmarResolucao -Silenciosa)) {
        $res.Motivo = 'um ancestral da pasta é link/junção ou o caminho resolvido mudou'; return [pscustomobject]$res }
    $alvo = $v.Caminho
    try { $lista = @(Get-ChildItem -LiteralPath $alvo -File -Force -ErrorAction Stop | Where-Object { & $ehFila $_ }) }
    catch { $res.Motivo = 'pasta não listada: ' + (Get-ErroDescricao $_); return [pscustomobject]$res }
    $res.Revalidada = $true
    foreach ($f in $lista) {
        try {
            $i = Get-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
            if ($i.PSIsContainer -or (Test-EhReparsePoint $i) -or ("$($i.DirectoryName)".TrimEnd('\') -ine $alvo) -or -not (& $ehFila $i)) {
                $res.Falhas++; Write-Log ('Fila: arquivo recusado na conferência (não apagado): {0}' -f $i.FullName) 'INFO' -SemConsole; continue }
            $tam = [double]$i.Length
            Remove-Item -LiteralPath $i.FullName -Force -ErrorAction Stop
            $res.Apagados++; $res.Bytes += $tam
            Write-Log ('Fila: apagado {0}' -f $i.FullName) 'DETAL' -SemConsole
        } catch { $res.Falhas++; Write-Log ('Fila: NÃO apagado {0} ({1})' -f $f.FullName, (Get-ErroDescricao $_)) 'INFO' -SemConsole }
    }
    try { $res.Restantes = @(Get-ChildItem -LiteralPath $alvo -File -Force -ErrorAction Stop | Where-Object { & $ehFila $_ }).Count } catch { $res.Restantes = -1 }
    return [pscustomobject]$res
}

function Invoke-RemocaoTrabalhosTravados {
    <#
      AÇÃO (7.3.6; menu Técnico 16, item 2; módulo 'Impressão (trabalhos travados)'): remove os trabalhos TRAVADOS das
      impressoras LOCAIS (Get-TrabalhosTravados: com erro ou na fila há MinutosTrabalhoTravado minutos ou mais).
      Auditoria = NÃO APLICÁVEL; configuração degradada (DestrutivoBloqueado: o config.json local inválido trava toda
      operação destrutiva da sessão, README seção 7) = BLOQUEADO, também na Simulação, sem nenhuma leitura;
      MinutosTrabalhoTravado fora de 1–1440 = BLOQUEADO (fail-closed: 0 travaria TODOS);
      Simulação = SIMULADO (só o log '[SIMULAÇÃO] ...': nenhuma chamada com efeito, nem de leitura); sem operador
      ($Silencioso/$NaoPausar), sem administrador ou com outra instância de manutenção em execução
      (Enter-BloqueioManutencao) = BLOQUEADO; consulta que falha = FALHOU (nunca "nada a fazer"); nenhum travado =
      CONCLUÍDO/NadaAFazer. Mostra a lista por impressora (quantidade e idade do mais antigo) e exige "LIMPAR <n>" EXATO
      (errado, ENTER ou fim da entrada = IGNORADO). Remove-PrintJob por trabalho, cada um no PRÓPRIO try; depois RELÊ a
      fila — a exclusão é assíncrona: até 4 leituras, 500 ms entre elas (TENTATIVAS, nunca o relógio) — e
      Get-ResultadoRemocaoTrabalhos decide: CONCLUÍDO, PARCIAL (também com fila não lida antes) ou FALHOU, com o próximo
      passo. O Spooler não é reiniciado. Status e AVISO/ERRO só com contagens (nunca nome de impressora).
    #>
    param([string]$Origem = 'Menu')
    $nome = 'Impressão (trabalhos travados)'
    Register-Solicitacao -Modulos @($nome) -Origem $Origem
    Write-Titulo 'IMPRESSÃO — REMOVER TRABALHOS TRAVADOS'
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo 'auditoria' -Realizado $false; return }
    if ($Script:Estado.DestrutivoBloqueado) { Write-Log 'Operações destrutivas travadas nesta execução (configuração degradada): nada foi alterado.' 'SKIP'; Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'operações destrutivas travadas nesta execução' -Realizado $false; return }
    $lim = 0; try { $lim = [int]$Script:Config.MinutosTrabalhoTravado } catch { $lim = 0 }
    if ($lim -lt 1 -or $lim -gt 1440) { Write-Log 'MinutosTrabalhoTravado fora de 1–1440: nada foi removido.' 'ERRO'; Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'MinutosTrabalhoTravado fora de 1–1440' -Realizado $false; return }
    if ($Script:Estado.Simulacao) {
        Write-Log ('[SIMULAÇÃO] Seriam listados e removidos os trabalhos travados das impressoras locais (com erro ou na fila há {0} min ou mais), depois da confirmação LIMPAR <n>; a fila seria relida. Nada foi alterado.' -f $lim) 'SIM'
        Set-StatusModulo $nome 'SIMULADO' -Motivo 'simulação' -Realizado $false; return
    }
    if ($Silencioso -or $NaoPausar) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'exige operador presente' -Realizado $false; return }
    if (-not $Script:Ambiente.Administrador) { Write-Log 'Remover trabalhos de impressão exige administrador: nada foi alterado.' 'AVISO'; Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'exige administrador' -Realizado $false; return }
    if (-not (Assert-OperationAllowed -Operacao 'Servico')) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'operação não permitida neste contexto' -Realizado $false; return }
    if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'outra instância em execução' -Realizado $false; return }
    if (-not (Test-ComandoDisponivel -Nome 'Remove-PrintJob')) { Write-Log 'Remove-PrintJob indisponível (módulo PrintManagement): nada foi alterado.' 'ERRO'; Set-StatusModulo $nome 'FALHOU' -Motivo 'Remove-PrintJob indisponível' -Realizado $false; return }
    $m = ConvertTo-EstadoImpressao -Bruto (Read-EstadoImpressao) -AgoraUtc (Get-RelogioParedeUtc) -MinutosTravado $lim
    $c = $m.Contagens
    $evid0 = @(('impressoras locais: {0}' -f $c.Locais), ('trabalhos lidos: {0}' -f $c.Trabalhos), ('travados: {0}' -f $c.Travados), ('filas não lidas: {0}' -f $c.FilasNaoLidas), ('limite: {0} min' -f $lim))
    if (-not $m.Impressoras.Consultado) {
        Write-Log 'Impressoras não consultadas: nada foi removido (o item 1 mostra o motivo).' 'ERRO'
        Write-Log ('Detalhe da consulta das impressoras: {0}' -f $m.Impressoras.Erro) 'INFO' -SemConsole
        Set-StatusModulo $nome 'FALHOU' -Motivo 'consulta das impressoras falhou: nada foi removido' -Realizado $false -Resultado 'ConsultaFalhou' -Evidencias $evid0; return
    }
    $alvos = @($m.Travados)
    if ($alvos.Count -eq 0) {
        if ($c.FilasNaoLidas -gt 0) {
            Write-Log ('Fila não lida em {0} impressora(s): não dá para afirmar que nada está travado; nada foi removido.' -f $c.FilasNaoLidas) 'ERRO'
            foreach ($f in @($m.Trabalhos.Falhas)) { Write-Log ('Fila não lida: {0} ({1})' -f $f.Impressora, $f.Erro) 'INFO' -SemConsole }
            Set-StatusModulo $nome 'FALHOU' -Motivo ('fila não consultada em {0} impressora(s): nada foi removido' -f $c.FilasNaoLidas) -Realizado $false -Resultado 'ConsultaFalhou' -Evidencias $evid0; return
        }
        Write-Log ('Nenhum trabalho travado nas impressoras locais (limite {0} min): nada a remover.' -f $lim) 'OK'
        Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Efeito 'Nenhum' -Resultado 'NadaAFazer' -Evidencias $evid0; return
    }
    $l = New-Object System.Collections.ArrayList
    Add-LinhasPlanoImpressao -Destino $l -Modelo $m -Tipo 'Trabalhos' -Largura (Get-DimensoesConsole).Largura
    Write-LinhasTela -Linhas $l
    foreach ($t in $alvos) { Write-Log ('Travado ({0}): {1} — trabalho {2}, {3}, {4}' -f $t.Motivo, $t.Impressora, $t.Id, $t.Rotulo, $(if ($null -ne $t.IdadeMin) { 'há {0} min' -f $t.IdadeMin } else { 'hora de envio desconhecida' })) 'INFO' -SemConsole }
    $esperado = 'LIMPAR {0}' -f $alvos.Count
    $resp = Read-Host ("  Digite exatamente '{0}' para confirmar (ENTER cancela)" -f $esperado)
    if ("$resp".Trim() -cne $esperado) {
        Write-Log 'Remoção de trabalhos cancelada na confirmação: nada foi alterado.' 'OK'
        Set-StatusModulo $nome 'IGNORADO' -Motivo 'cancelado pelo operador' -Realizado $false -Evidencias $evid0; return
    }
    Write-Log ('Confirmação recebida: removendo {0} trabalho(s) travado(s).' -f $alvos.Count) 'INFO'
    $ini = Get-Date; $aceitas = 0
    foreach ($t in $alvos) {
        try { Remove-PrintJob -PrinterName $t.Impressora -ID $t.Id -ErrorAction Stop; $aceitas++; Write-Log ('Remove-PrintJob: {0} — trabalho {1}' -f $t.Impressora, $t.Id) 'INFO' -SemConsole }
        catch { Write-Log ('Remove-PrintJob falhou: {0} — trabalho {1} ({2})' -f $t.Impressora, $t.Id, (Get-ErroDescricao $_)) 'INFO' -SemConsole }
    }
    # a exclusão no Spooler é ASSÍNCRONA: relê até nenhum alvo sobrar (ou ficar sem confirmação), no máximo 4 leituras com
    # 500 ms entre elas — conta TENTATIVAS, nunca o relógio de parede
    $r = $null
    for ($k = 1; $k -le 4; $k++) {
        $depois = ConvertTo-EstadoImpressao -Bruto (Read-EstadoImpressao) -AgoraUtc (Get-RelogioParedeUtc) -MinutosTravado $lim
        $r = Get-ResultadoRemocaoTrabalhos -Alvos $alvos -Depois $depois -FilasNaoLidas $c.FilasNaoLidas
        if (($r.Restantes + $r.NaoConfirmados) -eq 0 -or $k -eq 4) { break }
        Start-Sleep -Milliseconds 500
    }
    $txt = '{0} de {1} trabalho(s) travado(s) removido(s), conferido(s) na fila relida; restantes: {2} (em exclusão: {3}); não confirmados: {4}' -f $r.Removidos, $r.Total, $r.Restantes, $r.EmExclusao, $r.NaoConfirmados
    if ($r.FilasNaoLidas) { $txt += ('; filas não lidas antes da remoção: {0}' -f $r.FilasNaoLidas) }
    if ($r.ProximoPasso) { $txt += (' — próximo passo: {0}' -f $r.ProximoPasso) }
    Write-Log ($txt + '.') $(switch ($r.Status) { 'CONCLUÍDO' { 'OK' } 'PARCIAL' { 'AVISO' } default { 'ERRO' } })
    $ef = switch ($r.Status) { 'CONCLUÍDO' { 'Confirmado' } 'PARCIAL' { 'Parcial' } default { 'Nenhum' } }
    Set-StatusModulo $nome $r.Status -Motivo $(if ($r.Status -eq 'CONCLUÍDO') { '' } else { $txt }) -Resultado $r.Resultado -Realizado ($r.Status -eq 'CONCLUÍDO') -Tentado $true -Efeito $ef `
        -EfeitosConfirmados $r.Removidos -EfeitosNaoRealizados ($r.Total - $r.Removidos) -ItensProcessados $r.Removidos -ItensIgnorados ($r.Total - $r.Removidos) -Inicio $ini -Fim (Get-Date) `
        -Evidencias @(('travados: {0}' -f $r.Total), ('chamadas aceitas: {0}' -f $aceitas), ('removidos (fila relida): {0}' -f $r.Removidos), ('restantes: {0}' -f $r.Restantes),
                      ('em exclusão: {0}' -f $r.EmExclusao), ('não confirmados: {0}' -f $r.NaoConfirmados), ('filas não lidas: {0}' -f $r.FilasNaoLidas), ('limite: {0} min' -f $lim))
}

function Invoke-ReinicioSpooler {
    <#
      AÇÃO (7.3.6; menu Técnico 16, item 3; módulo 'Impressão (Spooler)'): reinicia o Spooler LIMPANDO a pasta da fila.
      Regras de modo da remoção, na mesma ordem (Auditoria, configuração degradada, Simulação, operador, administrador,
      Assert-OperationAllowed -Operacao 'Servico' e a trava de instância); a faixa de MinutosTrabalhoTravado (1–1440)
      só a remoção confere.
      Recusa (BLOQUEADO), ANTES de tocar em qualquer serviço: Spooler desativado ou em transição; pasta da fila não lida,
      inválida (Get-ValidacaoPastaSpool) ou com um ancestral link/junção desde a raiz do Windows
      (Assert-NoUnsafeReparsePointChain). Mostra o plano (dependentes em execução, arquivos, "Os trabalhos de TODAS as
      impressoras deste computador são perdidos" e o aviso das compartilhadas) e exige "SPOOLER" EXATO. Passos: 1. para
      os dependentes em execução, na ordem do Windows (a de parada); 2. para o Spooler e espera Stopped (60 leituras x
      500 ms) — não parou: FALHOU, NADA é apagado e o que foi parado é religado; parado desde a leitura: o estado é
      conferido de novo antes de apagar (não está mais parado = FALHOU, nada apagado); 3. apaga só *.SHD/*.SPL do 1º nível da
      pasta revalidada (Remove-ArquivosFilaSpool); 4. inicia o Spooler (com prazo); 5. religa os dependentes na ordem
      INVERSA da parada (a de início); 6. relê o estado. Status (Get-ResultadoReinicioSpooler): CONCLUÍDO, PARCIAL ou
      FALHOU (Spooler parado no fim: próximo passo "inicie o serviço Spooler (services.msc)"). Nunca reinicia o
      computador. Status e AVISO/ERRO só com contagens.
    #>
    param([string]$Origem = 'Menu')
    $nome = 'Impressão (Spooler)'
    Register-Solicitacao -Modulos @($nome) -Origem $Origem
    Write-Titulo 'IMPRESSÃO — REINICIAR O SPOOLER E LIMPAR A FILA'
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo 'auditoria' -Realizado $false; return }
    if ($Script:Estado.DestrutivoBloqueado) { Write-Log 'Operações destrutivas travadas nesta execução (configuração degradada): nada foi alterado.' 'SKIP'; Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'operações destrutivas travadas nesta execução' -Realizado $false; return }
    if ($Script:Estado.Simulacao) {
        Write-Log '[SIMULAÇÃO] Seriam parados os serviços dependentes em execução e o Spooler; seriam apagados só os *.SHD e *.SPL do 1º nível da pasta da fila (validada); o Spooler e os dependentes seriam religados e o estado relido. Os trabalhos de TODAS as impressoras deste computador seriam perdidos. Nada foi alterado.' 'SIM'
        Set-StatusModulo $nome 'SIMULADO' -Motivo 'simulação' -Realizado $false; return
    }
    if ($Silencioso -or $NaoPausar) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'exige operador presente' -Realizado $false; return }
    if (-not $Script:Ambiente.Administrador) { Write-Log 'Reiniciar o Spooler exige administrador: nada foi alterado.' 'AVISO'; Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'exige administrador' -Realizado $false; return }
    if (-not (Assert-OperationAllowed -Operacao 'Servico')) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'operação não permitida neste contexto' -Realizado $false; return }
    if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'outra instância em execução' -Realizado $false; return }
    $lim = [int]$Script:Config.MinutosTrabalhoTravado
    $bruto = Read-EstadoImpressao
    $m = ConvertTo-EstadoImpressao -Bruto $bruto -AgoraUtc (Get-RelogioParedeUtc) -MinutosTravado $lim
    if (-not $m.Spooler.Consultado) {
        Write-Log 'Serviço Spooler não consultado: nada foi alterado.' 'ERRO'; Write-Log ('Detalhe: {0}' -f $m.Spooler.Erro) 'INFO' -SemConsole
        Set-StatusModulo $nome 'FALHOU' -Motivo 'consulta do serviço Spooler falhou: nada foi alterado' -Realizado $false -Resultado 'ConsultaFalhou'; return
    }
    $bloq = if ($m.Spooler.TipoInicio -eq 'Disabled') { 'serviço Spooler desativado (o tipo de início não é alterado aqui)' }
            elseif ($m.Spooler.Estado -ne 'Running' -and $m.Spooler.Estado -ne 'Stopped') { 'serviço Spooler em transição ({0}): tente de novo em instantes' -f $m.Spooler.EstadoRotulo }
            elseif (-not $m.Pasta.Consultada) { 'pasta da fila não lida' }
            elseif (-not $m.Pasta.Validacao.Valida) { 'pasta da fila recusada: {0}' -f $m.Pasta.Validacao.Motivo }
            elseif (-not (Assert-NoUnsafeReparsePointChain -Caminho $m.Pasta.Validacao.Caminho -Ancora "$($bruto.RaizSistema)" -Rotulo 'Pasta da fila' -ConfirmarResolucao -Silenciosa)) {
                'pasta da fila recusada: um ancestral é link/junção ou o caminho resolvido mudou' }
            else { $null }
    if ($bloq) {
        Write-Log ('Reinício do Spooler recusado — {0}. Nada foi alterado.' -f $bloq) 'AVISO'
        Write-Log ('Pasta da fila: {0} ({1})' -f $m.Pasta.Caminho, $(if ($m.Pasta.Erro) { $m.Pasta.Erro } else { $m.Pasta.Validacao.Motivo })) 'INFO' -SemConsole
        Set-StatusModulo $nome 'BLOQUEADO' -Motivo $bloq -Realizado $false; return
    }
    $l = New-Object System.Collections.ArrayList
    Add-LinhasPlanoImpressao -Destino $l -Modelo $m -Tipo 'Spooler' -Largura (Get-DimensoesConsole).Largura
    Write-LinhasTela -Linhas $l
    $resp = Read-Host "  Digite exatamente 'SPOOLER' para confirmar (ENTER cancela)"
    if ("$resp".Trim() -cne 'SPOOLER') { Write-Log 'Reinício do Spooler cancelado na confirmação: nada foi alterado.' 'OK'; Set-StatusModulo $nome 'IGNORADO' -Motivo 'cancelado pelo operador' -Realizado $false; return }
    Write-Log 'Confirmação recebida: reinício do Spooler com a limpeza da fila.' 'INFO'
    $ini = Get-Date; $parados = New-Object System.Collections.ArrayList; $falha = ''; $del = $null
    foreach ($d in @($m.Spooler.DependentesEmExecucao)) {
        Write-Log ('Parando o serviço dependente {0}.' -f $d) 'INFO'
        $r = Stop-ServicoImpressao -Nome $d
        if ($r.Pedido) { [void]$parados.Add($d) }
        if (-not $r.Ok) { $falha = 'um serviço dependente não parou'; Write-Log ('O serviço dependente {0} não parou: {1}' -f $d, $r.Erro) 'INFO'; break }
    }
    if (-not $falha -and $m.Spooler.Estado -eq 'Running') {
        Write-Log 'Parando o Spooler (prazo de 30 s).' 'INFO'
        $r = Stop-ServicoImpressao -Nome 'Spooler' -Tentativas 60
        if (-not $r.Ok) { $falha = $(if ($r.Pedido) { 'o Spooler não parou no prazo (30 s)' } else { 'o pedido de parada do Spooler falhou' }); Write-Log ('Spooler: {0}' -f $r.Erro) 'INFO' }
    }
    # 7.3.6 (revisão R3): parado na leitura = confere de novo ANTES de apagar (pode ter voltado enquanto o plano estava na tela)
    if (-not $falha -and $m.Spooler.Estado -ne 'Running') {
        $agora = Wait-EstadoServicoImpressao -Nome 'Spooler' -Estado 'Stopped' -Tentativas 1
        if (-not $agora.Atingido) { $falha = 'o Spooler não estava mais parado na hora da limpeza'; Write-Log ('Spooler na conferência antes da limpeza: {0}' -f $(if ($agora.Erro) { $agora.Erro } else { $agora.Estado })) 'INFO' }
    }
    if ($falha) {
        Write-Log ('{0}: NADA foi apagado; religando o que foi parado.' -f $falha) 'ERRO'
        # só religa o Spooler se ELE estava em execução (foi esta ação que o parou); parado desde antes, fica como estava
        $agora = Wait-EstadoServicoImpressao -Nome 'Spooler' -Estado 'Running' -Tentativas 1
        if ($m.Spooler.Estado -eq 'Running' -and -not $agora.Atingido -and $agora.Estado -eq 'Stopped') { Write-Log 'Iniciando o Spooler de novo.' 'INFO'; $null = Start-ServicoImpressao -Nome 'Spooler' }
    } else {
        $del = Remove-ArquivosFilaSpool -Pasta $m.Pasta.Validacao.Caminho -RaizSistema "$($bruto.RaizSistema)"
        if ($del.Revalidada) { Write-Log ('Pasta da fila: {0} arquivo(s) .SHD/.SPL apagado(s) ({1}); não apagados: {2}; restantes: {3}.' -f $del.Apagados, (Format-Bytes $del.Bytes), $del.Falhas, $del.Restantes) 'INFO' }
        else { Write-Log ('Pasta da fila recusada na revalidação ({0}): nada foi apagado.' -f $del.Motivo) 'AVISO' }
        Write-Log 'Iniciando o Spooler.' 'INFO'
        $st = Start-ServicoImpressao -Nome 'Spooler'
        if (-not $st.Ok) { Write-Log ('O Spooler não voltou a executar: {0}' -f $st.Erro) 'INFO' }
    }
    # religa na ordem INVERSA da parada (a lista do Windows vem na ordem de parada; a de início é a inversa)
    $religar = @(for ($i = $parados.Count - 1; $i -ge 0; $i--) { $parados[$i] })
    foreach ($d in $religar) {
        Write-Log ('Religando o serviço dependente {0}.' -f $d) 'INFO'
        $r = Start-ServicoImpressao -Nome $d
        if (-not $r.Ok) { Write-Log ('O serviço dependente {0} não voltou: {1}' -f $d, $r.Erro) 'INFO' }
    }
    $md = ConvertTo-EstadoImpressao -Bruto (Read-EstadoImpressao) -AgoraUtc (Get-RelogioParedeUtc) -MinutosTravado $lim
    $ok = [bool]($del -and $del.Revalidada)
    $res = Get-ResultadoReinicioSpooler -FalhaParada $falha -SpoolerConsultado ([bool]$md.Spooler.Consultado) -SpoolerEstado "$($md.Spooler.Estado)" -PastaRevalidada ([bool](-not $del -or $del.Revalidada)) `
        -FalhasApagar $(if ($ok) { [int]$del.Falhas } else { 0 }) -Restantes $(if ($ok) { [int]$del.Restantes } else { 0 }) -DependentesParados @($parados) -DependentesFinais @($md.Spooler.Dependentes)
    $apag = if ($ok) { [int]$del.Apagados } else { 0 }
    Write-Log ('Reinício do Spooler: {0}.' -f $res.Motivo) $(switch ($res.Status) { 'CONCLUÍDO' { 'OK' } 'PARCIAL' { 'AVISO' } default { 'ERRO' } })
    Set-StatusModulo $nome $res.Status -Motivo $res.Motivo -Resultado $res.Resultado -Realizado ($res.Status -eq 'CONCLUÍDO') -Tentado $true -Inicio $ini -Fim (Get-Date) `
        -Efeito $(if ($res.Status -eq 'CONCLUÍDO') { 'Confirmado' } elseif ($apag -gt 0) { 'Parcial' } else { 'Nenhum' }) -ItensProcessados $apag -ItensIgnorados $(if ($ok) { [int]$del.Falhas } else { 0 }) `
        -BytesLiberados $(if ($ok) { [double]$del.Bytes } else { 0 }) -Evidencias @(('spooler no fim: {0}' -f $(if ($md.Spooler.Consultado) { $md.Spooler.Estado } else { 'não consultado' })),
            ('dependentes parados: {0}' -f $parados.Count), ('dependentes que não voltaram: {0}' -f @($res.DependentesFaltando).Count), ('arquivos .SHD/.SPL apagados: {0}' -f $apag),
            ('não apagados: {0}' -f $(if ($ok) { $del.Falhas } else { 0 })), ('restantes: {0}' -f $(if ($ok) { "$($del.Restantes)" } else { 'n/d' })))
}

function Add-LinhasMenuImpressao {
    <#
      PURA (7.3.6): submenu da opção 16 (despacho em Show-MenuImpressao): 1 diagnóstico (somente leitura, todos os
      modos); 2 remover trabalhos travados ("LIMPAR <n>"); 3 reiniciar o Spooler e limpar a fila ("SPOOLER"; os
      trabalhos de TODAS as impressoras são perdidos); 0 voltar. Nas ações, o que vale no modo atual: [NÃO APLICÁVEL]
      (Auditoria), [BLOQUEADO] (configuração degradada), [SIMULADO], [ADM] (sem elevação) ou [CONFIRMAÇÃO]. Nota das
      impressoras vistas pela conta de execução.
      Toda linha cabe em -Largura - 1.
    #>
    param([System.Collections.ArrayList]$Destino, [int]$Largura = 80, [bool]$Administrador = $false, [bool]$Simulacao = $false, [bool]$Auditoria = $false,
          [int]$MinutosTravado = 30, [string]$Mensagem = '', [bool]$DestrutivoBloqueado = $false)
    $sp = New-SegmentoTela ' ' 'Padrao'
    $modo = if ($Auditoria) { 'Modo Auditoria' } elseif ($Simulacao) { 'Modo Simulação' } elseif (-not $Administrador) { 'Sem elevação' } else { 'Administrador' }
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Impressão' -Direita $modo -CorDireita $(if ($Auditoria -or $Simulacao -or -not $Administrador) { 'Yellow' } else { 'DarkGray' }) -Largura $Largura
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Impressoras vistas pela conta de execução: as conexões do usuário da sessão podem não aparecer.' -Cor 'DarkGray' -Largura $Largura -Recuo 1
    Add-LinhaTela -Destino $Destino -Segmentos @()
    $nota = if ($Auditoria) { @('[NÃO APLICÁVEL] modo Auditoria: só o diagnóstico', 'Padrao') }
            elseif ($DestrutivoBloqueado) { @('[BLOQUEADO] configuração degradada nesta execução: só o diagnóstico', (Get-CorNivel 'Atencao')) }
            elseif ($Simulacao) { @('[SIMULADO] só registra o que faria', 'Padrao') }
            elseif (-not $Administrador) { @('[ADM] requer administrador: esta sessão está sem elevação', (Get-CorNivel 'Atencao')) } else { $null }
    $ops = @(
        [pscustomobject]@{ N = '1'; T = 'Diagnóstico da impressão'; D = 'Spooler, impressoras, trabalhos e pasta da fila'; X = '[SOMENTE LEITURA] nada é alterado' },
        [pscustomobject]@{ N = '2'; T = 'Remover trabalhos travados'; D = ('Das impressoras locais: com erro ou na fila há {0} min ou mais' -f $MinutosTravado); X = '[CONFIRMAÇÃO] exige LIMPAR <n>' },
        [pscustomobject]@{ N = '3'; T = 'Reiniciar o Spooler e limpar a fila'; D = 'Para o Spooler e os dependentes, apaga os *.SHD/*.SPL e religa; os trabalhos de TODAS as impressoras são perdidos'; X = '[CONFIRMAÇÃO] exige SPOOLER' },
        [pscustomobject]@{ N = '0'; T = 'Voltar'; D = ''; X = '' })
    foreach ($o in $ops) {
        if ($o.N -eq '0') { Add-LinhaTela -Destino $Destino -Segmentos @() }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, $sp, (New-SegmentoTela (Format-NumeroOpcaoTela $o.N) 'Padrao'), $sp) -Texto $o.T -Cor 'Padrao' -Largura $Largura -Recuo 7
        if ($o.D) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '       ' 'Padrao') -Texto $o.D -Cor 'Padrao' -Largura $Largura -Recuo 7 }
        if ($o.X) {
            $acao = ($o.N -ne '1')
            $x = if ($acao -and $nota) { $nota[0] } else { $o.X }
            $cx = if ($acao -and $nota) { $nota[1] } elseif ($acao) { Get-CorNivel 'Atencao' } else { 'Padrao' }
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '       ' 'Padrao') -Texto $x -Cor $cx -Largura $Largura -Recuo 9
        }
    }
    if ($Mensagem) { Add-LinhaTela -Destino $Destino -Segmentos @(); Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
}

function Add-LinhasEstadoImpressao {
    <#
      PURA (7.3.6): tela do diagnóstico (item 1) a partir do modelo de ConvertTo-EstadoImpressao: o resumo (código do
      diagnóstico); "--- SPOOLER ---" (estado, tipo de início, dependentes); "--- IMPRESSORAS (n) ---" (uma por
      impressora: marcador do nível, nome e status; tipo, porta, driver, fila e COMPARTILHADA); "--- TRABALHOS NA FILA ---"
      (por impressora local: total, com erro, travados e o mais antigo; o limite à direita); "--- PASTA DA FILA ---"
      (caminho e origem, arquivos .SHD/.SPL, a validação para a limpeza); os avisos de ação e a nota "Impressoras vistas
      pela conta de execução: as conexões do usuário da sessão podem não aparecer.". Fonte não consultada = [SEM DADO]
      com o motivo (nunca "sem problemas"). Texto variável só depois do prefixo, quebrado: toda linha <= -Largura - 1.
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80)
    if (-not $Modelo) { return }
    $sp = New-SegmentoTela ' ' 'Padrao'; $alerta = @('Atencao', 'Pendente', 'Falha', 'SemDado')
    $item = { param($Nivel, [string]$Texto)
        $mk = "$($Script:PainelMarcadores["$Nivel"])"; if (-not $mk) { $mk = '[--]' }
        $ct = if ("$Nivel" -in $alerta) { Get-CorNivel $Nivel } else { 'Padrao' }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @((New-SegmentoTela '  ' 'Padrao'), (New-SegmentoTela $mk (Get-CorNivel $Nivel)), $sp) -Texto $Texto -Cor $ct -Largura $Largura -Recuo 4 }
    $det = { param([string]$Texto) Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '    ' 'Padrao') -Texto $Texto -Cor 'Padrao' -Largura $Largura -Recuo 4 }
    $titulo = { param([string]$T, [string]$D = '', [string]$Dm = '') Add-LinhaTela -Destino $Destino -Segmentos @(); Add-LinhaTituloSecao -Destino $Destino -Titulo $T -Direita $D -CorDireita 'DarkGray' -Largura $Largura -DireitaMedia $Dm }
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Diagnóstico da impressão' -Direita "$($Modelo.Codigo)" -CorDireita 'DarkGray' -Largura $Largura
    $tt = "$($Modelo.Titulo)"; if ($tt) { & $item $Modelo.Nivel ($tt.Substring(0, 1).ToUpperInvariant() + $tt.Substring(1) + '.') }
    $s = $Modelo.Spooler
    & $titulo 'Spooler'
    if (-not $s.Consultado) { & $item 'SemDado' ('Serviço não consultado: {0}' -f $s.Erro) }
    else {
        & $item $s.Nivel ('Serviço {0} · início {1}' -f $s.EstadoRotulo, $s.TipoInicioRotulo)
        $deps = @($s.Dependentes)
        & $det $(if ($deps.Count) { 'Dependentes: ' + ((@($deps | ForEach-Object { '{0} ({1})' -f $_.Nome, $_.EstadoRotulo })) -join ', ') } else { 'Dependentes: nenhum' })
    }
    $im = $Modelo.Impressoras; $itens = @($im.Itens | Where-Object { $_ })
    & $titulo $(if ($im.Consultado) { 'Impressoras ({0})' -f $itens.Count } else { 'Impressoras' })
    if (-not $im.Consultado) { & $item 'SemDado' ('Impressoras não consultadas: {0}' -f $im.Erro) }
    elseif ($itens.Count -eq 0) { & $item 'Info' 'Nenhuma impressora instalada.' }
    foreach ($p in $itens) {
        & $item $p.Nivel ('{0} — {1}' -f $p.Nome, $p.StatusRotulo)
        $partes = @($p.Tipo, ('porta {0}{1}' -f $p.TipoPorta, $(if ($p.Porta) { ' (' + $p.Porta + ')' } else { '' })))
        if ($p.Driver) { $partes += ('driver {0}' -f $p.Driver) }
        if ($p.Tipo -eq 'Local') { $partes += $(if ($p.TrabalhosLidos) { 'fila: {0}' -f $p.Trabalhos } else { 'fila não lida' }) } elseif ($null -ne $p.NaFila) { $partes += ('fila no servidor: {0}' -f $p.NaFila) }
        if ($p.Compartilhada) { $partes += 'COMPARTILHADA' }
        & $det ($partes -join ' · ')
    }
    & $titulo 'Trabalhos na fila' ('travado: com erro ou há {0} min ou mais' -f $Modelo.MinutosTravado) ('limite {0} min' -f $Modelo.MinutosTravado)
    $falhas = @($Modelo.Trabalhos.Falhas | Where-Object { $_ })
    if (-not $im.Consultado) { & $item 'SemDado' 'Não consultados: as impressoras não foram lidas.' }
    else {
        $com = @($itens | Where-Object { $_.Tipo -eq 'Local' -and $_.Trabalhos -gt 0 })
        foreach ($p in $com) {
            & $item $(if ($p.Travados) { 'Atencao' } else { 'Info' }) ('{0}: {1} trabalho(s), {2} com erro, {3} travado(s){4}' -f $p.Nome, $p.Trabalhos, $p.ComErro, $p.Travados,
                $(if ($null -ne $p.MaisAntigoMin) { '; o mais antigo ' + (Format-IdadeTexto ([double]$p.MaisAntigoMin * 60)) } else { '' }))
        }
        foreach ($f in $falhas) { & $item 'SemDado' ('{0}: fila não lida ({1})' -f $f.Impressora, $f.Erro) }
        if ($com.Count -eq 0 -and $falhas.Count -eq 0) { & $item 'Conforme' 'Nenhum trabalho na fila das impressoras locais.' }
    }
    $pa = $Modelo.Pasta
    & $titulo 'Pasta da fila'
    if ($pa.Caminho) { & $det ('{0} ({1})' -f $pa.Caminho, $(if ($pa.Origem -eq 'Registro') { 'definida no Registro' } else { 'padrão do Windows' })) }
    if (-not $pa.Consultada) { & $item 'SemDado' ('Não lida: {0}' -f $pa.Erro) }
    else {
        & $item $(if ($pa.Arquivos) { 'Info' } else { 'Conforme' }) ('{0} arquivo(s) .SHD/.SPL ({1})' -f $pa.Arquivos, (Format-Bytes $pa.Bytes))
        if ($pa.Validacao -and -not $pa.Validacao.Valida) { & $item 'Atencao' ('Recusada para a limpeza do item 3: {0}' -f $pa.Validacao.Motivo) }
    }
    $avs = @($Modelo.Avisos | Where-Object { $_ -and @('SPOOLER_DESATIVADO', 'SPOOLER_PARADO', 'TRABALHOS_TRAVADOS', 'COMPARTILHADA', 'CONEXOES') -contains "$($_.Codigo)" })
    if ($avs.Count) { & $titulo 'Avisos'; foreach ($a in $avs) { & $item $a.Nivel $a.Texto } }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Impressoras vistas pela conta de execução: as conexões do usuário da sessão podem não aparecer.' -Cor 'DarkGray' -Largura $Largura -Recuo 1
}

function Add-LinhasPlanoImpressao {
    <#
      PURA (7.3.6): plano mostrado ANTES da confirmação. -Tipo Trabalhos: os travados por impressora (quantidade, com
      erro e a idade do mais antigo), as filas que não puderam ser lidas (os trabalhos delas ficam de fora), o aviso das
      compartilhadas (os trabalhos podem ser de outras pessoas) e o que NÃO muda. -Tipo Spooler: os passos (dependentes
      em execução na ordem de parada, prazo de 30 s, os *.SHD/*.SPL do 1º nível da pasta com a quantidade e o tamanho,
      religamento na ordem inversa), "Os trabalhos de TODAS as impressoras deste computador são perdidos" (com quantos
      estão nas filas lidas: fila não lida nunca vira "0 na fila"), o aviso das compartilhadas ([SEM DADO] quando as
      impressoras não foram consultadas) e "O computador NÃO é reiniciado.". Toda linha cabe em -Largura - 1.
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [ValidateSet('Trabalhos', 'Spooler')][string]$Tipo = 'Trabalhos', [int]$Largura = 80)
    $txt = { param([string]$T, [string]$Cor = 'Padrao') Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '  ' 'Padrao') -Texto $T -Cor $Cor -Largura $Largura -Recuo 4 }
    $comp = @(@($Modelo.Impressoras.Itens) | Where-Object { $_ -and $_.Compartilhada })
    Add-LinhaTela -Destino $Destino -Segmentos @()
    if ($Tipo -eq 'Trabalhos') {
        $trav = @($Modelo.Travados | Where-Object { $_ })
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Trabalhos travados a remover' -Direita ('{0} no total' -f $trav.Count) -CorDireita 'Yellow' -Largura $Largura
        $porImp = [ordered]@{}
        foreach ($t in $trav) { if (-not $porImp.Contains($t.Impressora)) { $porImp[$t.Impressora] = New-Object System.Collections.ArrayList }; [void]$porImp[$t.Impressora].Add($t) }
        foreach ($k in @($porImp.Keys)) {
            $ls = @($porImp[$k]); $id = @($ls | Where-Object { $null -ne $_.IdadeMin } | ForEach-Object { [int]$_.IdadeMin })
            & $txt ('{0}: {1} trabalho(s), {2} com erro; o mais antigo {3}' -f $k, $ls.Count, @($ls | Where-Object { $_.ComErro }).Count,
                $(if ($id.Count) { Format-IdadeTexto ([double](($id | Measure-Object -Maximum).Maximum) * 60) } else { 'sem hora de envio' }))
        }
        $fnl = [int]$Modelo.Contagens.FilasNaoLidas
        if ($fnl -gt 0) { & $txt ('[SEM DADO] {0} fila(s) não puderam ser lidas: os trabalhos delas ficam fora desta remoção (o item 1 mostra o motivo).' -f $fnl) (Get-CorNivel 'SemDado') }
        $afet = @($comp | Where-Object { $porImp.Contains($_.Nome) })
        if ($afet.Count) { & $txt ('[AVISO] Compartilhada(s) por este computador: {0} dessas impressoras. Os trabalhos removidos podem ser de outras pessoas da rede.' -f $afet.Count) (Get-CorNivel 'Atencao') }
        & $txt ('Só esses trabalhos são removidos (com erro ou na fila há {0} min ou mais); os demais continuam na fila. O Spooler não é reiniciado.' -f $Modelo.MinutosTravado)
        return
    }
    $pa = $Modelo.Pasta; $deps = @($Modelo.Spooler.DependentesEmExecucao | Where-Object { $_ })
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Reinício do Spooler e limpeza da fila' -Largura $Largura
    & $txt ('1. Para os serviços dependentes em execução, nesta ordem: {0}.' -f $(if ($deps.Count) { $deps -join ', ' } else { 'nenhum' }))
    & $txt $(if ($Modelo.Spooler.Estado -eq 'Running') { '2. Para o Spooler e espera até 30 s; se ele não parar, NADA é apagado e o que foi parado é religado.' } else { '2. O Spooler já está parado.' })
    & $txt ('3. Apaga só os *.SHD e *.SPL do 1º nível de {0}: {1} arquivo(s) ({2}); outros arquivos e subpastas ficam.' -f $pa.Validacao.Caminho, $pa.Arquivos, (Format-Bytes $pa.Bytes))
    $inv = @(for ($i = $deps.Count - 1; $i -ge 0; $i--) { $deps[$i] })
    & $txt ('4. Inicia o Spooler e religa os dependentes{0}; depois relê o estado.' -f $(if ($inv.Count) { ' na ordem inversa (' + ($inv -join ', ') + ')' } else { '' }))
    # 7.3.6 (revisão R2): fila não lida nunca vira "0 na fila"; impressoras não consultadas = compartilhadas DESCONHECIDAS
    $naFila = if ($Modelo.Trabalhos.Consultado) { '{0} na fila das impressoras locais' -f $Modelo.Contagens.Trabalhos }
              elseif ($Modelo.Impressoras.Consultado) { '{0} na fila das impressoras locais lidas; {1} fila(s) não lida(s)' -f $Modelo.Contagens.Trabalhos, $Modelo.Contagens.FilasNaoLidas }
              else { 'as filas não foram lidas; a pasta da fila tem {0} arquivo(s) .SHD/.SPL' -f $pa.Arquivos }
    & $txt ('Os trabalhos de TODAS as impressoras deste computador são perdidos ({0}).' -f $naFila) (Get-CorNivel 'Falha')
    if (-not $Modelo.Impressoras.Consultado) { & $txt '[SEM DADO] Impressoras não consultadas: não dá para saber se alguma é compartilhada por este computador (se for, outras pessoas da rede também perdem os trabalhos e ficam sem imprimir durante o reinício).' (Get-CorNivel 'SemDado') }
    if ($comp.Count) { & $txt ('[AVISO] {0} impressora(s) compartilhada(s) por este computador: outras pessoas da rede perdem os trabalhos e ficam sem imprimir durante o reinício.' -f $comp.Count) (Get-CorNivel 'Atencao') }
    & $txt 'O computador NÃO é reiniciado.'
}

function Show-EstadoImpressao {
    <#
      EFEITO (leitura, tela e log; 7.3.6) — menu Técnico 16, item 1 (módulo 'Impressão (diagnóstico)'): lê o estado
      (Read-EstadoImpressao, SOMENTE LEITURA: roda em todos os modos, também Auditoria e Simulação), mostra a tela
      (Add-LinhasEstadoImpressao) e grava no log LOCAL uma linha por fonte e por impressora (INFO, sem console: a tela
      já mostra). Status: CONCLUÍDO com o código do diagnóstico no Resultado e evidências GENÉRICAS (contagens; nunca
      nome de impressora); fonte que falha = PARCIAL; todas = FALHOU (falha de consulta nunca vira "sem problemas").
      Devolve o modelo.
    #>
    param([string]$Origem = 'Menu')
    $nome = 'Impressão (diagnóstico)'
    Register-Solicitacao -Modulos @($nome) -Origem $Origem
    Write-Titulo 'IMPRESSÃO — DIAGNÓSTICO'
    $m = ConvertTo-EstadoImpressao -Bruto (Read-EstadoImpressao) -AgoraUtc (Get-RelogioParedeUtc) -MinutosTravado ([int]$Script:Config.MinutosTrabalhoTravado)
    if (-not $Silencioso) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasEstadoImpressao -Destino $l -Modelo $m -Largura (Get-DimensoesConsole).Largura
        Write-LinhasTela -Linhas $l
    }
    $s = $m.Spooler; $c = $m.Contagens; $pa = $m.Pasta
    Write-Log ('Impressão: {0} ({1}).' -f $m.Titulo, $m.Codigo) 'INFO' -SemConsole
    Write-Log $(if ($s.Consultado) { 'Spooler: {0}, início {1}; dependentes: {2}' -f $s.EstadoRotulo, $s.TipoInicioRotulo, $(if (@($s.Dependentes).Count) { (@($s.Dependentes | ForEach-Object { '{0} ({1})' -f $_.Nome, $_.EstadoRotulo })) -join ', ' } else { 'nenhum' }) } else { 'Spooler não consultado: {0}' -f $s.Erro }) 'INFO' -SemConsole
    if ($m.Impressoras.Consultado) {
        foreach ($p in @($m.Impressoras.Itens)) { Write-Log ('Impressora: {0} | {1} | porta {2} ({3}) | {4} | fila {5} | travados {6}{7}' -f $p.Nome, $p.Tipo, $p.TipoPorta, $p.Porta, $p.StatusRotulo, $(if ($p.TrabalhosLidos) { $p.Trabalhos } else { 'não lida' }), $p.Travados, $(if ($p.Compartilhada) { ' | compartilhada' } else { '' })) 'INFO' -SemConsole }
    } else { Write-Log ('Impressoras não consultadas: {0}' -f $m.Impressoras.Erro) 'INFO' -SemConsole }
    foreach ($f in @($m.Trabalhos.Falhas)) { Write-Log ('Fila não lida: {0} ({1})' -f $f.Impressora, $f.Erro) 'INFO' -SemConsole }
    Write-Log ('Pasta da fila: {0} ({1}) | {2}' -f $pa.Caminho, $pa.Origem, $(if ($pa.Consultada) { '{0} arquivo(s) .SHD/.SPL, {1}; {2}' -f $pa.Arquivos, (Format-Bytes $pa.Bytes), $pa.Validacao.Motivo } else { 'não lida: ' + $pa.Erro })) 'INFO' -SemConsole
    $fontes = [ordered]@{ 'serviço Spooler' = [bool]$s.Consultado; 'impressoras' = [bool]$m.Impressoras.Consultado; 'trabalhos' = [bool]$m.Trabalhos.Consultado; 'pasta da fila' = [bool]$pa.Consultada }
    $nao = @($fontes.Keys | Where-Object { -not $fontes[$_] })
    $st = if ($nao.Count -eq 0) { 'CONCLUÍDO' } elseif ($nao.Count -eq $fontes.Count) { 'FALHOU' } else { 'PARCIAL' }
    $evid = @(('spooler: {0}' -f $(if ($s.Consultado) { '{0}, início {1}' -f $s.Estado, $s.TipoInicio } else { 'não consultado' })),
              ('impressoras: {0} ({1} locais, {2} conexões, {3} compartilhadas, {4} com problema)' -f $c.Impressoras, $c.Locais, $c.Conexoes, $c.Compartilhadas, $c.ComProblema),
              ('trabalhos: {0} ({1} com erro, {2} travados; limite {3} min; filas não lidas: {4})' -f $c.Trabalhos, $c.ComErro, $c.Travados, $m.MinutosTravado, $c.FilasNaoLidas),
              ('pasta da fila: {0}' -f $(if ($pa.Consultada) { '{0} arquivo(s) .SHD/.SPL; {1}' -f $pa.Arquivos, $(if ($pa.Validacao.Valida) { 'válida para a limpeza' } else { 'recusada (' + $pa.Validacao.Codigo + ')' }) } else { 'não lida' })))
    Set-StatusModulo $nome $st -Resultado $m.Codigo -Evidencias $evid -Realizado ($st -eq 'CONCLUÍDO') -Motivo $(if ($nao.Count) { 'não consultado: ' + ($nao -join ', ') } else { '' })
    return $m
}
