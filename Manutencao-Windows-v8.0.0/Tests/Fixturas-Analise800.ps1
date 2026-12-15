#Requires -Version 5.1
<#
.SYNOPSIS
    Fixturas da 8.0.0 (opções 17, 18 e 19, índice de saúde e guia): leituras BRUTAS fictícias no formato que
    Invoke-LeiturasAnalise, Read-ProgramasInstalados e Read-ItensInicializacao devolvem. Nada do Windows real é lido.

.DESCRIPTION
    Cenários da análise (New-LeiturasAnaliseT -Cenario):
      Saudavel   tudo lido e nada a apontar;
      Problemas  um ou mais achados em cada área (desligamentos, tela azul, disco, travamentos, inicialização lenta,
                 memória, Defender, firewall, UAC, bateria, HDD, áudio, câmera e privacidade);
      SemLeitura cada fonte falha de um jeito: tempo esgotado, sem privilégio, erro e não executada.
    Os nomes de pessoas, máquinas e caminhos são FICTÍCIOS e marcados (SECRETO) para as suítes provarem que não vazam
    para telemetria e textos.
#>

$Script:AgoraAnaliseT = [datetime]::SpecifyKind([datetime]'2026-12-08T12:00:00', 'Utc')
$Script:UsuarioSecretoT = 'fulano.secreto'
$Script:CameraSecretaT = 'Camera-Do-Fulano-SECRETO'

function New-ResultadoFonteT {
    <# Um resultado de fonte como o Invoke-LeiturasAnalise devolve: {Saida, Erro}. #>
    param($Saida = $null, [string]$Erro = '')
    return [pscustomobject]@{ Saida = $Saida; Erro = $(if ($Erro) { $Erro } else { $null }) }
}

function New-EventosT {
    <# Saída bruta da fonte Eventos (Get-BlocoLeituraAnalise 'Eventos'). #>
    param([ValidateSet('Saudavel', 'Problemas')][string]$Cenario = 'Saudavel', [datetime]$AgoraUtc = $Script:AgoraAnaliseT)
    # datas como o bloco REAL devolve: texto ISO 8601 em UTC ("o"); o caso D da Analise800 cobre também [datetime]
    $h = { param([double]$Horas) return $AgoraUtc.AddHours(-$Horas).ToString('o', [Globalization.CultureInfo]::InvariantCulture) }
    if ($Cenario -eq 'Saudavel') {
        return [pscustomobject]@{ Dias = 30; DiasApps = 7
            Desligamentos = [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @([pscustomobject]@{ Id = 1074; DataUtc = (& $h 30); BugCheck = $null; Processo = 'C:\Windows\System32\svchost.exe' }) }
            TelasAzuis    = [pscustomobject]@{ Lido = $true; Itens = @() }
            Whea          = [pscustomobject]@{ Lido = $true; Itens = @() }
            Disco         = [pscustomobject]@{ Lido = $true; Itens = @() }
            Limitacao     = [pscustomobject]@{ Lido = $true; Itens = @() }
            Aplicativos   = [pscustomobject]@{ Lido = $true; Itens = @() }
            Inicializacao = [pscustomobject]@{ Lido = $true; Itens = @([pscustomobject]@{ Id = 100; DuracaoMs = 38000; DataUtc = (& $h 10); Item = '' }) }
        }
    }
    $desl = @(1..4 | ForEach-Object { [pscustomobject]@{ Id = 41; DataUtc = (& $h (20 * $_)); BugCheck = $(if ($_ -eq 1) { '0x0000009F' } else { $null }); Processo = $null } })
    $desl += [pscustomobject]@{ Id = 6008; DataUtc = (& $h 21); BugCheck = $null; Processo = $null }
    return [pscustomobject]@{ Dias = 30; DiasApps = 7
        Desligamentos = [pscustomobject]@{ Lido = $true; Erro = $null; Itens = $desl }
        TelasAzuis    = [pscustomobject]@{ Lido = $true; Itens = @([pscustomobject]@{ DataUtc = (& $h 20); Codigo = '0x0000009f' }, [pscustomobject]@{ DataUtc = (& $h 200); Codigo = '0x0000009F' }) }
        Whea          = [pscustomobject]@{ Lido = $true; Itens = @([pscustomobject]@{ Id = 19; Nivel = 3; DataUtc = (& $h 50) }, [pscustomobject]@{ Id = 18; Nivel = 2; DataUtc = (& $h 60) }) }
        Disco         = [pscustomobject]@{ Lido = $true; Itens = @(1..6 | ForEach-Object { [pscustomobject]@{ Provedor = 'disk'; Id = $(if ($_ % 2) { 7 } else { 153 }); DataUtc = (& $h (5 * $_)) } }) }
        Limitacao     = [pscustomobject]@{ Lido = $true; Itens = @(1..12 | ForEach-Object { [pscustomobject]@{ Id = 37; DataUtc = (& $h (3 * $_)) } }) }
        Aplicativos   = [pscustomobject]@{ Lido = $true; Itens = @(@(1..4 | ForEach-Object { [pscustomobject]@{ App = 'OUTLOOK.EXE'; Id = 1000; DataUtc = (& $h (6 * $_)) } }) + @([pscustomobject]@{ App = 'Teams.exe'; Id = 1002; DataUtc = (& $h 9) })) }
        Inicializacao = [pscustomobject]@{ Lido = $true; Itens = @([pscustomobject]@{ Id = 100; DuracaoMs = 185000; DataUtc = (& $h 8); Item = '' },
                                                              [pscustomobject]@{ Id = 101; DuracaoMs = 9000; DataUtc = (& $h 8); Item = 'AppLentoFicticio.exe' }) }
    }
}

function New-DesempenhoT {
    <# Saída bruta da fonte Desempenho. #>
    param([ValidateSet('Saudavel', 'Problemas')][string]$Cenario = 'Saudavel')
    if ($Cenario -eq 'Saudavel') {
        return [pscustomobject]@{ Amostras = @(1..3 | ForEach-Object { [pscustomobject]@{ Cpu = 12 + $_; DiscoPct = 4; FilaDisco = 0 } }); Erros = @()
            MemoriaTotalKB = 16777216; MemoriaLivreKB = 9437184
            TopCpu = @([pscustomobject]@{ Nome = 'explorer'; Pct = 2.5 }); TopMemoria = @([pscustomobject]@{ Nome = 'msedge'; Bytes = 524288000 }) }
    }
    return [pscustomobject]@{ Amostras = @([pscustomobject]@{ Cpu = 92; DiscoPct = 99; FilaDisco = 3 }, [pscustomobject]@{ Cpu = 95; DiscoPct = 98; FilaDisco = 4 }, [pscustomobject]@{ Cpu = 90; DiscoPct = 97; FilaDisco = 3 })
        Erros = @(); MemoriaTotalKB = 4194304; MemoriaLivreKB = 83886
        TopCpu = @([pscustomobject]@{ Nome = 'chrome'; Pct = 45.5 }, [pscustomobject]@{ Nome = 'MsMpEng'; Pct = 22.1 })
        TopMemoria = @([pscustomobject]@{ Nome = 'Teams'; Bytes = 943718400 }, [pscustomobject]@{ Nome = 'chrome'; Bytes = 838860800 }) }
}

function New-ProtecaoT {
    <# Saída bruta da fonte Protecao (productState: 0x061100 = ligado e atualizado; 0x060100 = desligado). #>
    param([ValidateSet('Saudavel', 'Problemas')][string]$Cenario = 'Saudavel')
    if ($Cenario -eq 'Saudavel') {
        return [pscustomobject]@{
            Antivirus = [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @([pscustomobject]@{ Nome = 'Microsoft Defender Antivirus'; Estado = 397568 }) }
            Defender  = [pscustomobject]@{ Disponivel = $true; Lido = $true; Erro = $null; Antivirus = $true; TempoReal = $true; Modo = 'Normal'; IdadeAssinaturaDias = 0 }
            Firewall  = [pscustomobject]@{ Lido = $true; Perfis = @('Domain', 'Private', 'Public' | ForEach-Object { [pscustomobject]@{ Nome = $_; Ativo = $true } }) }
            FirewallTerceiros = [pscustomobject]@{ Lido = $true; Itens = @() }
            Uac = [pscustomobject]@{ Lido = $true; EnableLUA = 1; ConsentPromptBehaviorAdmin = 5; PromptOnSecureDesktop = 1 }
        }
    }
    return [pscustomobject]@{
        Antivirus = [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @([pscustomobject]@{ Nome = 'Microsoft Defender Antivirus'; Estado = 393472 }) }
        Defender  = [pscustomobject]@{ Disponivel = $true; Lido = $true; Erro = $null; Antivirus = $true; TempoReal = $false; Modo = 'Normal'; IdadeAssinaturaDias = 9 }
        Firewall  = [pscustomobject]@{ Lido = $true; Perfis = @([pscustomobject]@{ Nome = 'Domain'; Ativo = $true }, [pscustomobject]@{ Nome = 'Private'; Ativo = $false }, [pscustomobject]@{ Nome = 'Public'; Ativo = $true }) }
        FirewallTerceiros = [pscustomobject]@{ Lido = $true; Itens = @() }
        Uac = [pscustomobject]@{ Lido = $true; EnableLUA = 1; ConsentPromptBehaviorAdmin = 0; PromptOnSecureDesktop = 0 }
    }
}

function New-EnergiaT {
    <# Saída bruta da fonte Energia. #>
    param([ValidateSet('Saudavel', 'Problemas')][string]$Cenario = 'Saudavel')
    if ($Cenario -eq 'Saudavel') {
        return [pscustomobject]@{ Plano = [pscustomobject]@{ Lido = $true; Guid = '381b4222-f694-41f0-9685-ff5bb260df2e'; Nome = 'Equilibrado' }
            Bateria = [pscustomobject]@{ Lido = $true; Presente = $false; Descarregando = $false; CargaPct = $null }
            DiscoSistema = [pscustomobject]@{ Lido = $true; Midia = 'SSD'; Barramento = 'NVMe' } }
    }
    return [pscustomobject]@{ Plano = [pscustomobject]@{ Lido = $true; Guid = 'a1841308-3541-4fab-bc81-f71556f20b4a'; Nome = '' }
        Bateria = [pscustomobject]@{ Lido = $true; Presente = $true; Descarregando = $true; CargaPct = 12 }
        DiscoSistema = [pscustomobject]@{ Lido = $true; Midia = 'HDD'; Barramento = 'SATA' } }
}

function New-PerifericosT {
    <# Saída bruta da fonte Perifericos. #>
    param([ValidateSet('Saudavel', 'Problemas')][string]$Cenario = 'Saudavel')
    if ($Cenario -eq 'Saudavel') {
        return [pscustomobject]@{
            Servicos = [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @([pscustomobject]@{ Nome = 'Audiosrv'; Inicio = 'Automatic'; Status = 'Running' }, [pscustomobject]@{ Nome = 'AudioEndpointBuilder'; Inicio = 'Automatic'; Status = 'Running' }) }
            Dispositivos = [pscustomobject]@{ Lido = $true; Itens = @([pscustomobject]@{ Nome = 'Alto-falantes (Realtek)'; Classe = 'AudioEndpoint'; Codigo = 0 }, [pscustomobject]@{ Nome = 'Câmera integrada'; Classe = 'Camera'; Codigo = 0 }) }
            Privacidade = [pscustomobject]@{ Lido = $true; UsuarioDaSessao = $true; PoliticaCamera = $null; PoliticaMicrofone = $null; MaquinaCamera = 'Allow'; MaquinaMicrofone = 'Allow'
                UsuarioCamera = 'Allow'; UsuarioMicrofone = 'Allow'; CameraEmUso = @(); MicrofoneEmUso = @() }
        }
    }
    return [pscustomobject]@{
        Servicos = [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @([pscustomobject]@{ Nome = 'Audiosrv'; Inicio = 'Automatic'; Status = 'Stopped' }, [pscustomobject]@{ Nome = 'AudioEndpointBuilder'; Inicio = 'Automatic'; Status = 'Running' }) }
        Dispositivos = [pscustomobject]@{ Lido = $true; Itens = @([pscustomobject]@{ Nome = 'Alto-falantes (Realtek)'; Classe = 'AudioEndpoint'; Codigo = 0 }, [pscustomobject]@{ Nome = $Script:CameraSecretaT; Classe = 'Camera'; Codigo = 28 },
                                                             [pscustomobject]@{ Nome = 'Microfone USB desconectado'; Classe = 'MEDIA'; Codigo = 45 }) }
        Privacidade = [pscustomobject]@{ Lido = $true; UsuarioDaSessao = $true; PoliticaCamera = $null; PoliticaMicrofone = 2; MaquinaCamera = 'Allow'; MaquinaMicrofone = 'Allow'
            UsuarioCamera = 'Deny'; UsuarioMicrofone = 'Allow'; CameraEmUso = @('Teams.exe'); MicrofoneEmUso = @() }
    }
}

function New-LeiturasAnaliseT {
    <# As leituras da opção 17 como o Invoke-LeiturasAnalise devolve: {Modo, Resultados (dicionário ordenado)}. #>
    param([ValidateSet('Saudavel', 'Problemas', 'SemLeitura')][string]$Cenario = 'Saudavel', [string]$Modo = 'Paralelo', [datetime]$AgoraUtc = $Script:AgoraAnaliseT)
    $r = [ordered]@{}
    if ($Cenario -eq 'SemLeitura') {
        $r['Eventos'] = New-ResultadoFonteT -Erro 'A consulta excedeu o tempo limite de 25 s.'
        $r['Desempenho'] = New-ResultadoFonteT -Erro 'Acesso negado (0x80070005).'
        $r['Protecao'] = New-ResultadoFonteT -Erro 'Classe inválida (0x80041010).'
        $r['Energia'] = New-ResultadoFonteT -Erro 'Access denied'
        # Perifericos ausente: "não executada"
        return [pscustomobject]@{ Modo = $Modo; Resultados = $r }
    }
    $r['Eventos'] = New-ResultadoFonteT -Saida (New-EventosT -Cenario $Cenario -AgoraUtc $AgoraUtc)
    $r['Desempenho'] = New-ResultadoFonteT -Saida (New-DesempenhoT -Cenario $Cenario)
    $r['Protecao'] = New-ResultadoFonteT -Saida (New-ProtecaoT -Cenario $Cenario)
    $r['Energia'] = New-ResultadoFonteT -Saida (New-EnergiaT -Cenario $Cenario)
    $r['Perifericos'] = New-ResultadoFonteT -Saida (New-PerifericosT -Cenario $Cenario)
    return [pscustomobject]@{ Modo = $Modo; Resultados = $r }
}

function New-ProgramasT {
    <# Saída de Read-ProgramasInstalados (fictícia). -Falha = leitura que não deu certo. #>
    param([switch]$Falha)
    if ($Falha) { return [pscustomobject]@{ Lido = $false; Erros = @('Máquina 64 bits: acesso negado'); Itens = @(); UsuariosLidos = 0 } }
    $p = { param($n, $v, $e, $d, $kb, $esc) [pscustomobject]@{ Nome = $n; Versao = $v; Editor = $e; InstaladoEm = $d; TamanhoKB = $kb; Escopo = $esc } }
    return [pscustomobject]@{ Lido = $true; Erros = @(); UsuariosLidos = 1
        Itens = @((& $p '7-Zip 24.08 (x64)' '24.08' 'Igor Pavlov' '20261120' 5900 'Máquina 64 bits'),
                  (& $p 'Google Chrome' '131.0.6778.86' 'Google LLC' '20261201' 450000 'Máquina 64 bits'),
                  (& $p 'Microsoft 365 Apps para Grandes Empresas' '16.0.18129' 'Microsoft Corporation' '20261015' 3200000 'Máquina 64 bits'),
                  (& $p 'Adobe Acrobat Reader' '24.004' 'Adobe' '' $null 'Máquina 32 bits'),
                  (& $p 'Spotify' '1.2.50' 'Spotify AB' '20261205' 380000 'Usuário'),
                  (& $p 'Programa "Com Aspas", e vírgula' '1.0' 'Editor; Fictício' '20260101' 10 'Usuário')) }
}

function New-InicializacaoT {
    <# Saída de Read-ItensInicializacao (fictícia). -Falha = leitura que não deu certo. #>
    param([switch]$Falha)
    if ($Falha) { return [pscustomobject]@{ Lido = $false; Erros = @('Run (máquina): acesso negado'); Itens = @(); UsuarioDaSessao = $false } }
    $i = { param($n, $p, $o, $esc, $est) [pscustomobject]@{ Nome = $n; Programa = $p; Origem = $o; Escopo = $esc; Estado = $est } }
    return [pscustomobject]@{ Lido = $true; Erros = @(); UsuarioDaSessao = $true
        Itens = @((& $i 'SecurityHealth' 'SecurityHealthSystray.exe' 'Run (máquina)' 'Máquina' 'Ativado'),
                  (& $i 'RtkAudUService' 'RtkAudUService64.exe' 'Run (máquina)' 'Máquina' 'Ativado'),
                  (& $i 'OneDrive' 'OneDrive.exe' 'Run (usuário)' 'Usuário' 'Ativado'),
                  (& $i 'Spotify' 'Spotify.exe' 'Run (usuário)' 'Usuário' 'Ativado'),
                  (& $i 'Discord' 'Update.exe' 'Run (usuário)' 'Usuário' 'Desativado'),
                  (& $i 'AgenteDesconhecido' 'agente.exe' 'Pasta Inicializar (usuário)' 'Usuário' 'Ativado')) }
}
