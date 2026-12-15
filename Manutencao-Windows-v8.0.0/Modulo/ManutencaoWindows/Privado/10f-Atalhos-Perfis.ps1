# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10f-Atalhos-Perfis
# 7.9.1 — parte de 10-Selecao-Backup-Exclusao da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 10f — ATALHOS LEGADOS DA GESTÃO DE PERFIS (pelo fluxo único Invoke-PoliticasPerfis)
# =============================================================================

function Confirm-PoliticaInativos365 {
    <# 7.5 — compatibilidade: confirmação única do plano ("EXCLUIR <n>"), a mesma de todas as regras. #>
    param([object[]]$Perfis = @(), [object[]]$Contas = @())
    return (Confirm-UserDeletion -Selecionados (@($Perfis) + @($Contas)))
}

function Invoke-PoliticaInativos365 {
    <#
      7.5 — atalho LEGADO da regra Local >365 dias (tarefa ExcluirInativos365 e
      levantamentos antigos), pelo FLUXO ÚNICO. SEM backup (regra), inclui
      contas locais comuns sem perfil só com LastLogon confiável. 7.3.4 — sem
      travas de configuração (PermitirPoliticaLocal365, PermitirRemoverContaLocal
      e ExcluirInativos365SemBackup são legadas e não autorizam nem bloqueiam).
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
        sem o switch      : exclusão no escopo Local >180 dias (7.3.4: SEM
                            backup), com consulta AD somente leitura
                            (privilégio e precedência da AD >9 meses).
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
