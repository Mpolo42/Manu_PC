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

    Perfis SEM BACKUP pelo MENU (7.9): só pela SELEÇÃO (opção 13 = item 3 da
    opção 5): uso local há 364 dias ou mais, OU há 270 dias ou mais com a
    conta comprovadamente FORA do AD. Administradores, contas de serviço e
    perfis de sistema são omitidos (e contados); só os elegíveis vêm
    pré-selecionados; plano final e confirmação exata "EXCLUIR <quantidade>";
    cada alvo é revalidado sem cache imediatamente antes; remove só o PERFIL
    (nenhuma conta local ou do AD, nenhum processo encerrado). Consentimento
    próprio, desligado por padrão: PermitirSelecaoSemBackup=true e
    VersaoRegraSelecaoSemBackup=1. A seleção não tem tarefa de CLI (ver -Tarefas).
    7.10 — "fora do AD" exige que TODAS as réplicas graváveis respondam sem o
    objeto (RODC não conta; falha, divergência ou prova antiga = indeterminado,
    perfil preservado); a revalidação de cada alvo relê o inventário (provedor,
    ProfileList com .bak, pastas) e aborta se ele não confirmar o alvo. Cada alvo
    executado registra revalidação, backup, efeito e pós-condição; um removido e
    um abortado aparecem como efeito PARCIAL no console, no JSON e no HTML.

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
    7.9 — essas duas regras sem backup (AD >9 meses e Local >365 dias) existem
    só por CLI/RMM, com a semântica da 7.5; no menu, a remoção sem backup é a
    seleção 364/270 dias, que NÃO tem tarefa de CLI (nenhuma automação muda em
    silêncio).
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

.PARAMETER RelatorioJson
    Gera o relatório JSON no encerramento, na pasta do log (o modo Corporativo
    sempre gera). Equivale a GerarRelatorioJson=true no config.json; no menu, a
    opção 10 (item 19) liga/desliga só na sessão. Padrão: desligado.

.PARAMETER RelatorioHtml
    Gera o relatório HTML LOCAL (autocontido, sem recursos externos) no
    encerramento, ao lado do log, do mesmo snapshot do JSON. Equivale a
    GerarRelatorioHtml=true; opção 10 (item 19) na sessão. O navegador nunca é
    aberto; uma falha do HTML não muda o código de saída. Padrão: desligado.

.NOTES
    Versão .....: 8.0.0 (MÓDULO: fonte em Privado\*.ps1, seções divididas por responsabilidade; o pacote entregue leva o módulo EMPACOTADO num único .psm1; seleção de perfis SEM BACKUP: 364 dias ou mais, ou 270 dias ou mais fora do AD comprovado em TODAS as réplicas graváveis; revalidação com a integridade do inventário atual; resultado tipado por alvo e etapa; relatório final JSON/HTML configurável na opção 10; 7.10.1: correção de quatro defeitos da revisão da 7.10.0 — entrada com dígitos não ASCII, ações de erro no relatório, etapa da conta sem perfil e replanejamento da seleção; 7.11.0: QA da 7.10.1 — ProfileList lido em parte, fotografia atual do perfil, tipo de réplica do AD, "já ausente" não é remoção, preservação só com prova, última consulta AD no cabeçalho, argumentos do benchmark, fim da entrada (EOF) e alias do log; 7.11.1: revalidação da 7.11.0 — perfil sem LastUseTime nas duas leituras não é "perfil alterado", perfil que já não existia termina "já ausente", rótulos da tabela de resultado, texto do módulo da seleção e retenção do relatório HTML; 7.12.0: QA da 7.11.1 — erro de leitura nunca é ausência confirmada, chave ProfileList .bak na prova de ausência, efeito não confirmado dito no módulo, atenção como filtro independente no HTML; manifesto de backup verificável sem a origem e publicação conferida pelo SHA-256; 7.3.1: telas no estilo do painel de referência do usuário — moldura, seções "--- TÍTULO ---" e opções "[ n]" — e QA das opções que não permitem alteração: somente leitura com o nome da chave, opção 12 bloqueada sem UAC inútil, destino de backup com as regras do config.json, simulação mantida na elevação e confirmada ao desligar; 7.3.2: Configurações na largura da janela — valores e detalhes quebrados por palavra, sem o console partir palavras — e tema Azul opcional (TemaCores=Azul): fundo azul do console só com o contraste comprovado na paleta efetiva, cores originais devolvidas ao sair; 7.3.3: tela principal enxuta igual à imagem de referência, fundo azul-marinho padrão; 7.3.4: exclusão de perfis sem travas de configuração e sem backup (Entra ID sempre preservado) e cabeçalho completo de volta; 7.3.5: cabeçalho no estilo da proposta visual — título e versão na mesma linha, sistema, conta e domínio em cinza, separadores finos e o bloco "Segurança do sistema" com cinco itens; 7.3.6: opção 15 Rede — configuração, teste de conectividade e limpeza do cache de DNS — e opção 16 Impressão — diagnóstico, remoção de trabalhos travados e reinício do Spooler com a limpeza da fila; 7.3.7: diagnósticos só de leitura na opção 7 e no relatório — estado do Windows, saúde dos discos, dispositivos com erro, ficha do equipamento, rede local, Entra ID e Intune, Windows Update e espaço do sistema — e as quatro chaves da rede e da impressão na opção 10; 8.0.0: versão para o analista de suporte — opções 17 Análise de problemas, 18 Programas e inicialização e 19 Atendimento (somente leitura), índice de saúde com cobertura, guia das opções na tecla ?, relatório HTML em painel e o módulo dividido em partes de até 600 linhas)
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

    # 7.8 — relatório HTML LOCAL (autocontido, offline) ao lado do log, gerado do mesmo snapshot do JSON
    [switch]$RelatorioHtml,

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
#  ENTRADA (desde a 7.6.0) — toda a lógica está no módulo Modulo\ManutencaoWindows
#  (manifesto ManutencaoWindows.psd1). Esta entrada mantém o contrato da linha
#  de comando (parâmetros, validações e códigos de saída), importa o módulo e
#  devolve o código de saída de Invoke-ManutencaoWindows.
# =============================================================================

# Diagnóstico do launcher: responde SEM carregar o módulo (Tests\Test-Launcher.ps1).
if ($DiagnosticoLauncher) {
    foreach ($k in $PSBoundParameters.Keys) { Write-Output ('PARAM|{0}|{1}' -f $k, (@($PSBoundParameters[$k]) -join [char]0x00A7)) }
    # 7.4.0 — qual executável do PowerShell o launcher realmente iniciou.
    $hostExe = ''
    try { $hostExe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName } catch { <# processo sem módulo principal legível: o launcher recebe o campo vazio #> }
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
    -RelatorioHtml:$RelatorioHtml -Elevado:$Elevado -CaminhoEntrada $PSCommandPath
exit ([int](@($codigoSaida)[-1]))