#Requires -Version 5.1
<#
  Manutenção Windows Unificada — módulo raiz (7.6.0).

  Carrega, NA ORDEM abaixo, os arquivos de Privado (um por seção do antigo
  script único) no escopo DESTE módulo: o estado $Script: (configuração,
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
    '03-Log-Relatorio.ps1',
    '04-Ambiente-Privilegios.ps1',
    '05-Seguranca-Caminhos.ps1',
    '06-Motor-Limpeza.ps1',
    '07-Fallback-Perfil.ps1',
    '08-Limpeza.ps1',
    '09-Identidade-Perfis.ps1',
    '10-Selecao-Backup-Exclusao.ps1',
    '10b-Politica-AD9Meses.ps1',
    '10c-Decisao-Unica.ps1',
    '11-Diagnostico.ps1',
    '12-Data-Hora.ps1',
    '13-Orquestracao.ps1',
    '14-Interfaces.ps1',
    '15-Corporativo.ps1',
    '16-Inicializacao.ps1',
    '17-PreVoo-Elevacao.ps1',
    '18-Coleta-Paralela.ps1',
    '19-Telemetria.ps1'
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