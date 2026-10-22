#Requires -Version 5.1
<#
  Manutenção Windows Unificada — módulo raiz (7.12.0).

  Carrega, NA ORDEM abaixo, os arquivos de Privado (um por seção do antigo
  script único; 7.9.1: as seções 2, 10, 14 e 20 divididas por responsabilidade,
  com sufixo de letra; 7.10.0: etapas e resultado do executor em 10g/10h e a
  tela de detalhes em 14g) no escopo DESTE módulo: o estado $Script: (configuração,
  ambiente, estado da execução) continua único e compartilhado entre as
  funções, como era no script. Os arquivos só DEFINEM funções e estado —
  Tools\Test-Pacote.ps1 verifica pelo parser que nada é executado ao carregar.

  Ponto de entrada: Invoke-ManutencaoWindows (chamado por Manutencao-Windows.ps1).
  API pública: a entrada e funções PURAS de decisão/avaliação (sem Windows,
  sem estado). Executores destrutivos NÃO são exportados.
  Tests\Harness.ps1 lê esta lista pelo parser e carrega os mesmos arquivos.
#>
$Script:ArquivosModulo = @(
    '01-Identidade-Estado.ps1',
    '02-Configuracao.ps1',
    '02b-Configuracao-Carga.ps1',
    '02c-Configuracao-Coerencia.ps1',
    '03-Log-Relatorio.ps1',
    '04-Ambiente-Privilegios.ps1',
    '05-Seguranca-Caminhos.ps1',
    '06-Motor-Limpeza.ps1',
    '07-Fallback-Perfil.ps1',
    '08-Limpeza.ps1',
    '09-Identidade-Perfis.ps1',
    '10-Selecao-Usuarios.ps1',
    '10b-Politica-AD9Meses.ps1',
    '10c-Decisao-Unica.ps1',
    '10d-Backup-Perfil.ps1',
    '10e-Executor-Exclusao.ps1',
    '10f-Atalhos-Perfis.ps1',
    '10g-Executor-Etapas.ps1',
    '10h-Resultado-Exclusao.ps1',
    '11-Diagnostico.ps1',
    '12-Data-Hora.ps1',
    '13-Orquestracao.ps1',
    '14-Tela-Primitivas.ps1',
    '14b-Tela-Modelos.ps1',
    '14c-Tela-Renderizadores.ps1',
    '14d-Tela-Console.ps1',
    '14e-Menus.ps1',
    '14f-Tela-Configuracoes.ps1',
    '14g-Tela-Detalhes.ps1',
    '15-Corporativo.ps1',
    '16-Inicializacao.ps1',
    '17-PreVoo-Elevacao.ps1',
    '18-Coleta-Paralela.ps1',
    '19-Telemetria.ps1',
    '20-Snapshot-Relatorio.ps1',
    '20b-Relatorio-Renderizadores.ps1',
    '21-Presenca-AD.ps1',
    '22-Inventario-Perfis.ps1',
    '23-Selecao-SemBackup.ps1'
)
foreach ($arquivoModulo in $Script:ArquivosModulo) { . (Join-Path (Join-Path $PSScriptRoot 'Privado') $arquivoModulo) }

Export-ModuleMember -Function @(
    'Invoke-ManutencaoWindows',
    'Get-DecisaoPoliticaPerfil',
    'Get-AutorizacaoRegra',
    'Get-AvaliacaoUsoLocal',
    'Get-LimiteInatividadeMesesUtc',
    'Get-AvaliacaoAtividadeAD',
    'Get-AvaliacaoPrivilegioAD',
    'Get-MapaCores',
    'Get-RazaoContraste'
)