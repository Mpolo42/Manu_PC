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
    Versão .....: 7.6.0 (arquitetura em MÓDULO: esta entrada + Modulo\ManutencaoWindows (manifesto .psd1, módulo raiz .psm1, Privado\*.ps1); comportamento da 7.5.0 preservado)
    Compat .....: Windows 10 1809+ / Windows 11 | PowerShell 5.1 e 7.x | x64/ARM64
    Encoding ...: UTF-8 com BOM (obrigatório)
    Dependências: nenhuma externa (o módulo Modulo\ManutencaoWindows faz parte do pacote)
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
#  ENTRADA (7.6.0) — toda a lógica está no módulo Modulo\ManutencaoWindows
#  (manifesto ManutencaoWindows.psd1). Esta entrada mantém o contrato da linha
#  de comando (parâmetros, validações e códigos de saída), importa o módulo e
#  devolve o código de saída de Invoke-ManutencaoWindows.
# =============================================================================

# Diagnóstico do launcher: responde SEM carregar o módulo (Tests\Test-Launcher.ps1).
if ($DiagnosticoLauncher) {
    foreach ($k in $PSBoundParameters.Keys) { Write-Output ('PARAM|{0}|{1}' -f $k, (@($PSBoundParameters[$k]) -join [char]0x00A7)) }
    # 7.4.0 — qual executável do PowerShell o launcher realmente iniciou.
    $hostExe = ''
    try { $hostExe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName } catch { }
    Write-Output ('PARAM|__Host|{0}' -f $hostExe)
    exit $DiagnosticoCodigoSaida
}

$manifestoModulo = Join-Path $PSScriptRoot 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'
try {
    Import-Module -Name $manifestoModulo -Force -ErrorAction Stop
} catch {
    Write-Host ''
    Write-Host ("  [ERRO FATAL] Módulo da ferramenta não carregado ({0}): {1}" -f $manifestoModulo, $_.Exception.Message) -ForegroundColor Red
    exit 1
}
$codigoSaida = ManutencaoWindows\Invoke-ManutencaoWindows -Modo $Modo -Interface $Interface -Tarefas $Tarefas -DiasInatividade $DiasInatividade `
    -ConfigPath $ConfigPath -LogPath $LogPath -Simular:$Simular -Silencioso:$Silencioso -NaoPausar:$NaoPausar -RelatorioJson:$RelatorioJson `
    -Elevado:$Elevado -CaminhoEntrada $PSCommandPath
exit ([int](@($codigoSaida)[-1]))