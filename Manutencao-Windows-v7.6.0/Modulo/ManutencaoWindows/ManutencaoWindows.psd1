@{
    # Manutenção Windows Unificada — manifesto do módulo (7.6.0).
    # A versão aqui é a mesma de $Script:Versao (Tools\Test-Pacote.ps1 confere).
    RootModule           = 'ManutencaoWindows.psm1'
    ModuleVersion        = '7.6.0'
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
        'Privado\03-Log-Relatorio.ps1',
        'Privado\04-Ambiente-Privilegios.ps1',
        'Privado\05-Seguranca-Caminhos.ps1',
        'Privado\06-Motor-Limpeza.ps1',
        'Privado\07-Fallback-Perfil.ps1',
        'Privado\08-Limpeza.ps1',
        'Privado\09-Identidade-Perfis.ps1',
        'Privado\10-Selecao-Backup-Exclusao.ps1',
        'Privado\10b-Politica-AD9Meses.ps1',
        'Privado\10c-Decisao-Unica.ps1',
        'Privado\11-Diagnostico.ps1',
        'Privado\12-Data-Hora.ps1',
        'Privado\13-Orquestracao.ps1',
        'Privado\14-Interfaces.ps1',
        'Privado\15-Corporativo.ps1',
        'Privado\16-Inicializacao.ps1',
        'Privado\17-PreVoo-Elevacao.ps1',
        'Privado\18-Coleta-Paralela.ps1',
        'Privado\19-Telemetria.ps1'
    )
    PrivateData          = @{
        PSData = @{
            Tags         = @('Windows', 'Manutencao', 'Perfis', 'ActiveDirectory', 'UEFI')
            ReleaseNotes = 'Ver CHANGELOG-v7.6.0.md na raiz do pacote.'
        }
    }
}