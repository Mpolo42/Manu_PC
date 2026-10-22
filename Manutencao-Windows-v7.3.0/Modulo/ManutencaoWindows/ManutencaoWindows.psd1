@{
    # Manutenção Windows Unificada — manifesto do módulo (7.3.0, derivada da 7.12.0).
    # A versão aqui é a mesma de $Script:Versao (Tools\Test-Pacote.ps1 confere).
    RootModule           = 'ManutencaoWindows.psm1'
    ModuleVersion        = '7.3.0'
    GUID                 = 'db95cc31-a8fd-468b-962b-742d6f921d63'
    Author               = 'Célio Neto'
    CompanyName          = 'Manutenção Windows Unificada'
    Description          = 'Manutenção de endpoints Windows: limpeza, diagnóstico (TPM, Secure Boot, UEFI), horário, servicing e políticas de perfis inativos (decisão única, fail-closed). Ponto de entrada: Invoke-ManutencaoWindows, chamado por Manutencao-Windows.ps1.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    RequiredModules      = @()
    FunctionsToExport    = @(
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
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    FileList             = @(
        'ManutencaoWindows.psd1',
        'ManutencaoWindows.psm1',
        'Privado\01-Identidade-Estado.ps1',
        'Privado\02-Configuracao.ps1',
        'Privado\02b-Configuracao-Carga.ps1',
        'Privado\02c-Configuracao-Coerencia.ps1',
        'Privado\03-Log-Relatorio.ps1',
        'Privado\04-Ambiente-Privilegios.ps1',
        'Privado\05-Seguranca-Caminhos.ps1',
        'Privado\06-Motor-Limpeza.ps1',
        'Privado\07-Fallback-Perfil.ps1',
        'Privado\08-Limpeza.ps1',
        'Privado\09-Identidade-Perfis.ps1',
        'Privado\10-Selecao-Usuarios.ps1',
        'Privado\10b-Politica-AD9Meses.ps1',
        'Privado\10c-Decisao-Unica.ps1',
        'Privado\10d-Backup-Perfil.ps1',
        'Privado\10e-Executor-Exclusao.ps1',
        'Privado\10f-Atalhos-Perfis.ps1',
        'Privado\10g-Executor-Etapas.ps1',
        'Privado\10h-Resultado-Exclusao.ps1',
        'Privado\11-Diagnostico.ps1',
        'Privado\12-Data-Hora.ps1',
        'Privado\13-Orquestracao.ps1',
        'Privado\14-Tela-Primitivas.ps1',
        'Privado\14b-Tela-Modelos.ps1',
        'Privado\14c-Tela-Renderizadores.ps1',
        'Privado\14d-Tela-Console.ps1',
        'Privado\14e-Menus.ps1',
        'Privado\14f-Tela-Configuracoes.ps1',
        'Privado\14g-Tela-Detalhes.ps1',
        'Privado\15-Corporativo.ps1',
        'Privado\16-Inicializacao.ps1',
        'Privado\17-PreVoo-Elevacao.ps1',
        'Privado\18-Coleta-Paralela.ps1',
        'Privado\19-Telemetria.ps1',
        'Privado\20-Snapshot-Relatorio.ps1',
        'Privado\20b-Relatorio-Renderizadores.ps1',
        'Privado\21-Presenca-AD.ps1',
        'Privado\22-Inventario-Perfis.ps1',
        'Privado\23-Selecao-SemBackup.ps1'
    )
    PrivateData          = @{
        PSData = @{
            Tags         = @('Windows', 'Manutencao', 'Perfis', 'ActiveDirectory', 'UEFI')
            ReleaseIdentity = '7.3.0-refatoracao-7.12.0'
            ReleaseNotes = 'Ver CHANGELOG-v7.3.0.md e Tools/linhagem-release.json: derivada da 7.12.0; distinta da 7.3.0 historica.'
        }
    }
}
