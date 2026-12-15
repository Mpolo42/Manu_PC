#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.10.0: correções do QA da 7.9.0 (F1–F6), refatoração incremental,
    painel principal, relatório final e a matriz A01–A20.

.DESCRIPTION
    Grupos:
      F1  revalidação reaplica o CONTRATO de integridade do inventário com dados
          atuais (.bak, SID/caminho duplicados, fonte parcial ou indisponível);
      F2  presença no AD: prova positiva × negativa, réplicas graváveis, RODC,
          divergência, limite, multidomínio, SIDHistory, prova antiga; o
          privilégio nunca é dispensado com ausência não comprovada;
      F3  resultado TIPADO por alvo e etapa; efeito parcial; exceção antes e
          depois da revalidação; executor sem resultado tipado;
      F4  parser único da seleção (TryParse, limites, mensagem, seleção mantida);
      F5  benchmark: travas antes de cronometrar, defeitos da 7.9.0 recusados,
          medições publicadas do código entregue;
      F6  identidades (conta da sessão, conta de execução, autoridade da sessão,
          domínio da máquina) e "avaliação disponível; remoção bloqueada";
      P   painel principal (cabeçalho, rodapé do relatório, 80x25, ASCII,
          configurações, redesenho sem coleta, largura);
      R   relatório final (esquema 4, identidades, etapas, envelope de
          publicações, falha do HTML, sem JavaScript, escape, sem duplicação);
      C   refatoração de Import-AppConfig EQUIVALENTE à 7.9.0 num corpus;
      V   paridade com a 7.9.0 (alterações, novas, constantes e estrutura declaradas);
      A   release 7.10.0 (versão, contrato, inventário, documentação, gate).
    Dependências SIMULADAS (AD, perfis, contas, processos, Registro, relógio);
    arquivos só na pasta temporária da suíte. Nenhum DC real é consultado,
    nenhum perfil ou conta real é tocado, nenhuma telemetria é enviada.

.EXAMPLE
    .\Invoke-TestesRevisao7100.ps1
    .\Invoke-TestesRevisao7100.ps1 -ScriptPath <7.9.0>\Manutencao-Windows.ps1 -Grupos F1,F2,F3,F4,F6   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'P', 'R', 'C', 'V', 'A'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')   # tela verificada SOBRE OBJETOS (regra da 7.7)
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Script:H.Suite = 'Revisao7100'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'P', 'R', 'C', 'V', 'A') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw7100'
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
function Get-LogJ { return (@($Script:Log) -join "`n") }
$Script:Tem79 = (Test-FuncaoExiste 'Get-DecisaoSelecaoSemBackup') -and (Test-FuncaoExiste 'Get-AvaliacaoPresencaAD') -and (Test-FuncaoExiste 'New-ModeloSelecao')
# 7.3.4 — contrato POR RELEASE (decisão do usuário: exclusão de perfis sem travas de configuração e sem backup): até a
# 7.3.3 vale o contrato antigo dos casos marcados "7.3.4+"; a partir da 7.3.4-sem-travas, o novo (Test-ReleaseAtualDesde)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
# 7.3.6 — idem para os casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico): até a 7.3.5 vale o contrato antigo
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+" (opções 17, 18 e 19: três linhas a mais na coluna única do menu em
# 80 colunas e o título "--- ATENDIMENTO ---"; alturas MEDIDAS na rodada da 8.0.0); até a 7.3.7 vale o contrato acima
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$Script:RaizPacoteT = Split-Path -Parent $ScriptPath
$Script:Psd1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'
$Script:Psm1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'
function Get-ManifestoT { if (-not [IO.File]::Exists($Script:Psd1T)) { return $null }; try { return (Import-PowerShellDataFile -LiteralPath $Script:Psd1T) } catch { return $null } }
function Get-Sha256BytesT { param([byte[]]$B) $s = [Security.Cryptography.SHA256]::Create(); try { return (($s.ComputeHash($B) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $s.Dispose() } }
function Get-HashTextoT { param([string]$Texto) Get-Sha256BytesT ([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))) }
function Test-ParamT { param([string]$Funcao, [string]$Param) $c = Get-Command -Name $Funcao -ErrorAction SilentlyContinue; return [bool]($c -and $c.Parameters -and $c.Parameters.ContainsKey($Param)) }

# ---- insumos da 7.9.0 (dados conferidos, não instruções) ---------------------------
# código da 7.9.0 medido como "antes" (Get-HashCodigo da entrada + manifesto + módulo da 7.9.0)
$Script:CodigoV790T = '55BD4A64FFA6D99F6CF969B8D9DB14FA08876CF32142DC26053D6DFF3E0AC429'
# chaves de primeiro nível do JSON da 7.9.0 (ConvertTo-ObjetoRelatorioJson), na ordem; "Selecao" só quando houve seleção
$Script:ChavesJson790T = @('RunId', 'Esquema', 'Versao', 'ScriptHash', 'ConfigHash', 'Computador', 'SistemaOperacional', 'Geracao', 'TipoIngresso', 'Modo', 'Interface', 'Simulacao',
    'ContextoElevado', 'ConfigOrigem', 'ConfigDegradada', 'Tarefas', 'SimulacaoNaSessao', 'Inicio', 'Termino', 'StartTime', 'EndTime', 'Duration', 'DuracaoSegundos', 'Status', 'ExitCode',
    'Modulos', 'ModulosDetalhe', 'Metricas', 'MetricasSimuladas', 'MetricasSessao', 'Resultado', 'Tempo', 'Operacoes', 'HistoricoPoliticas', 'Backups', 'Privacidade', 'Assinatura',
    'Navegadores', 'PoliticaInativosAD', 'PoliticasPerfis', 'ConfigVersao', 'PreVoo', 'ReferenciaTemporal', 'PastaLogControlada', 'Erros', 'Avisos', 'Log', 'Artefatos')
# texto da Import-AppConfig da 7.9.0 (LF), para a equivalência da refatoração (SHA-256 do texto LF conferido abaixo)
$Script:ImportV790Sha = 'B756DD0F4662DA50851CA8A1158943E3FF55D36C2C3F89CDED2E80EF4DD24CF5'
$Script:ImportV790B64 = 'ZnVuY3Rpb24gSW1wb3J0LUFwcENvbmZpZyB7CiAgICA8IwogICAgICBDYXJyZWdhbWVudG8gRkFJTC1DTE9TRUQuIFJldG9ybmE6CiAgICAgICAgQ29uZmlnICAgIC0gY29uZmlndXJhw6fDo28gZWZldGl2YSAob3UgcGFkcsO1ZXMsIHNlIGRlZ3JhZGFkYSkKICAgICAgICBFcnJvcyAgICAgLSBsaXN0YSBkZSBwcm9ibGVtYXMgYmxvcXVlYW50ZXMKICAgICAgICBBdmlzb3MgICAgLSBsaXN0YSBkZSBvYnNlcnZhw6fDtWVzIG7Do28gYmxvcXVlYW50ZXMKICAgICAgICBPcmlnZW0gICAgLSBkZSBvbmRlIHZlaW8KICAgICAgICBFeHBsaWNpdG8gLSBvIHVzdcOhcmlvIHBhc3NvdSAtQ29uZmlnUGF0aAogICAgICBOZW5odW1hIGNvZXLDp8OjbyBpbXBsw61jaXRhOiAiZmFsc2UiIChzdHJpbmcpIMOpIEVSUk8sIG7Do28gJHRydWUuCiAgICAjPgogICAgcGFyYW0oW3N0cmluZ10kQ2FtaW5obykKCiAgICAkY2ZnICAgID0gR2V0LURlZmF1bHRDb25maWcKICAgICRlcnJvcyAgPSBAKCkKICAgICRhdmlzb3MgPSBAKCkKICAgICRleHBsaWNpdG8gPSBbYm9vbF0kQ2FtaW5obwogICAgJGFycXVpdm8gPSBpZiAoJENhbWluaG8pIHsgJENhbWluaG8gfSBlbHNlIHsgSm9pbi1QYXRoICRTY3JpcHQ6UmFpekFwcCAnQ29uZmlnXGNvbmZpZy5qc29uJyB9CgogICAgaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGFycXVpdm8pKSB7CiAgICAgICAgaWYgKCRleHBsaWNpdG8pIHsgJGVycm9zICs9ICJBcnF1aXZvIGRlIGNvbmZpZ3VyYcOnw6NvIGluZm9ybWFkbyBlbSAtQ29uZmlnUGF0aCBuw6NvIGV4aXN0ZTogJGFycXVpdm8iIH0KICAgICAgICByZXR1cm4gW3BzY3VzdG9tb2JqZWN0XUB7IENvbmZpZyA9ICRjZmc7IEVycm9zID0gJGVycm9zOyBBdmlzb3MgPSAkYXZpc29zCiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICBPcmlnZW0gPSAnKHBhZHLDtWVzIGludGVybm9zIOKAlCBjb25maWcuanNvbiBhdXNlbnRlKSc7IEV4cGxpY2l0byA9ICRleHBsaWNpdG8gfQogICAgfQoKICAgICRqc29uID0gJG51bGwKICAgIHRyeSB7CiAgICAgICAgJHRleHRvID0gR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoICRhcnF1aXZvIC1SYXcgLUVuY29kaW5nIFVURjggLUVycm9yQWN0aW9uIFN0b3AKICAgICAgICBpZiAoW3N0cmluZ106OklzTnVsbE9yV2hpdGVTcGFjZSgkdGV4dG8pKSB7IHRocm93ICdhcnF1aXZvIHZhemlvJyB9CiAgICAgICAgJGpzb24gPSAkdGV4dG8gfCBDb252ZXJ0RnJvbS1Kc29uIC1FcnJvckFjdGlvbiBTdG9wCiAgICB9IGNhdGNoIHsKICAgICAgICAkZXJyb3MgKz0gIkpTT04gaW52w6FsaWRvIG91IGlsZWfDrXZlbCBlbSAnJGFycXVpdm8nOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIKICAgICAgICByZXR1cm4gW3BzY3VzdG9tb2JqZWN0XUB7IENvbmZpZyA9ICRjZmc7IEVycm9zID0gJGVycm9zOyBBdmlzb3MgPSAkYXZpc29zCiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICBPcmlnZW0gPSAkYXJxdWl2bzsgRXhwbGljaXRvID0gJGV4cGxpY2l0byB9CiAgICB9CgogICAgJHZpc3RvcyA9IEB7fQogICAgJGJydXRvcyA9IEB7fSAgICAgICMgdmFsb3JlcyBicnV0b3MgcG9yIGNoYXZlLCBwYXJhIHJlZ3JhcyBjcnV6YWRhcyAoYWxpYXMpCiAgICBmb3JlYWNoICgkcCBpbiAkanNvbi5QU09iamVjdC5Qcm9wZXJ0aWVzKSB7CiAgICAgICAgJG5vbWUgPSAkcC5OYW1lCiAgICAgICAgaWYgKCRub21lLlN0YXJ0c1dpdGgoJ18nKSkgeyBjb250aW51ZSB9ICAgICAgICAgICAgICAgICAgICAgIyBjb21lbnTDoXJpb3MKCiAgICAgICAgaWYgKC1ub3QgJFNjcmlwdDpTY2hlbWEuQ29udGFpbnMoJG5vbWUpKSB7CiAgICAgICAgICAgICMgUG9sw610aWNhOiBlbSBDb3Jwb3JhdGl2byB1bSBlcnJvIGRlIGRpZ2l0YcOnw6NvIE5VTkNBIHBhc3NhIHNpbGVuY2lvc28KICAgICAgICAgICAgIyAoZmFpbC1jbG9zZWQpLiBOb3MgZGVtYWlzIG1vZG9zIHZpcmEgYXZpc28gZSBvIHBhZHLDo28gc2VndXJvIHZhbGUuCiAgICAgICAgICAgICRtc2cgPSAiUHJvcHJpZWRhZGUgZGVzY29uaGVjaWRhIGVtIGNvbmZpZy5qc29uOiAnJG5vbWUnLiBWZXJpZmlxdWUgc2UgbsOjbyDDqSBlcnJvIGRlIGRpZ2l0YcOnw6NvLiIKICAgICAgICAgICAgaWYgKCRTY3JpcHQ6RXN0YWRvLk1vZG9FZmV0aXZvIC1lcSAnQ29ycG9yYXRpdm8nKSB7ICRlcnJvcyArPSAkbXNnIH0KICAgICAgICAgICAgZWxzZSB7ICRhdmlzb3MgKz0gKCRtc2cgKyAnIElnbm9yYWRhOyBvIHBhZHLDo28gaW50ZXJubyBzZWd1cm8gc2Vyw6EgdXNhZG8uJykgfQogICAgICAgICAgICBjb250aW51ZQogICAgICAgIH0KCiAgICAgICAgJGRlZiA9ICRTY3JpcHQ6U2NoZW1hWyRub21lXQogICAgICAgICR2ICAgPSAkcC5WYWx1ZQogICAgICAgICR0aXBvUmVjZWJpZG8gPSBpZiAoJG51bGwgLWVxICR2KSB7ICdudWxsJyB9IGVsc2UgeyAkdi5HZXRUeXBlKCkuTmFtZSB9CiAgICAgICAgJGRlc3Rpbm8gPSBpZiAoJGRlZi5Db250YWlucygnQWxpYXMnKSkgeyAkZGVmLkFsaWFzIH0gZWxzZSB7ICRub21lIH0KICAgICAgICAkdmlzdG9zWyRub21lXSA9ICR0cnVlCiAgICAgICAgJGJydXRvc1skbm9tZV0gPSAkdgoKICAgICAgICBpZiAoJG51bGwgLWVxICR2KSB7CiAgICAgICAgICAgICRlcnJvcyArPSAiJyRub21lJyBlc3TDoSBudWxsLiBJbmZvcm1lIHVtIHZhbG9yIGRvIHRpcG8gJyQoJGRlZi5UaXBvKScgb3UgcmVtb3ZhIGEgY2hhdmUgcGFyYSB1c2FyIG8gcGFkcsOjby4iCiAgICAgICAgICAgIGNvbnRpbnVlCiAgICAgICAgfQogICAgICAgICRlaEFycmF5ID0gKCR2IC1pcyBbYXJyYXldKSAtb3IgKCgkdiAtaXMgW1N5c3RlbS5Db2xsZWN0aW9ucy5JRW51bWVyYWJsZV0pIC1hbmQgKCR2IC1pc25vdCBbc3RyaW5nXSkpCiAgICAgICAgaWYgKCRlaEFycmF5IC1hbmQgKCRkZWYuVGlwbyAtbm90bGlrZSAnYXJyYXk8KicpKSB7CiAgICAgICAgICAgICRlcnJvcyArPSAiJyRub21lJyByZWNlYmV1IHVtYSBsaXN0YTsgbyB0aXBvIGVzcGVyYWRvIMOpICckKCRkZWYuVGlwbyknLiIKICAgICAgICAgICAgY29udGludWUKICAgICAgICB9CiAgICAgICAgaWYgKC1ub3QgJGVoQXJyYXkgLWFuZCAoJGRlZi5UaXBvIC1saWtlICdhcnJheTwqJykpIHsKICAgICAgICAgICAgIyA3LjMuMCAtIGEgdmVyc2FvIGFudGVyaW9yIHVzYXZhIGJhcnJhK2FzcGFzIGRlbnRybyBkZSBzdHJpbmcgUG93ZXJTaGVsbCwKICAgICAgICAgICAgIyBvIHF1ZSBlIGludmFsaWRvIChiYXJyYSBpbnZlcnRpZGEgbmFvIGVzY2FwYSBhc3BhcyBlbSBQb3dlclNoZWxsKSBlCiAgICAgICAgICAgICMgaW1wZWRpYSBvIHNjcmlwdCBpbnRlaXJvIGRlIGNhcnJlZ2FyLiBGb3JtYXRhY2FvIGNvbSAtZiBlIGFzcGFzIHNpbXBsZXMuCiAgICAgICAgICAgICRlcnJvcyArPSAoJycnezB9JycgZGV2ZSBzZXIgdW1hIGxpc3RhIEpTT04gKGV4LjogWyJBIiwiQiJdKS4gUmVjZWJpZG86IHsxfS4nIC1mICRub21lLCAkdGlwb1JlY2ViaWRvKQogICAgICAgICAgICBjb250aW51ZQogICAgICAgIH0KICAgICAgICBpZiAoJHYgLWlzIFtTeXN0ZW0uTWFuYWdlbWVudC5BdXRvbWF0aW9uLlBTQ3VzdG9tT2JqZWN0XSkgewogICAgICAgICAgICAkZXJyb3MgKz0gIickbm9tZScgcmVjZWJldSB1bSBvYmpldG8gSlNPTjsgbyB0aXBvIGVzcGVyYWRvIMOpICckKCRkZWYuVGlwbyknLiIKICAgICAgICAgICAgY29udGludWUKICAgICAgICB9CgogICAgICAgIHN3aXRjaCAoJGRlZi5UaXBvKSB7CiAgICAgICAgICAgICdib29sJyB7CiAgICAgICAgICAgICAgICBpZiAoJHYgLWlzIFtib29sXSkgeyAkY2ZnWyRkZXN0aW5vXSA9ICR2IH0KICAgICAgICAgICAgICAgIGVsc2UgeyAkZXJyb3MgKz0gIickbm9tZScgZGV2ZSBzZXIgYm9vbGVhbm8gSlNPTiAodHJ1ZS9mYWxzZSwgc2VtIGFzcGFzKS4gUmVjZWJpZG86ICckdicgKCR0aXBvUmVjZWJpZG8pLiIgfQogICAgICAgICAgICB9CiAgICAgICAgICAgICdpbnQnIHsKICAgICAgICAgICAgICAgIGlmICgoJHYgLWlzIFtpbnRdKSAtb3IgKCR2IC1pcyBbbG9uZ10pIC1vciAoJHYgLWlzIFtpbnQxNl0pIC1vciAoJHYgLWlzIFtieXRlXSkpIHsKICAgICAgICAgICAgICAgICAgICAjIHJjNSDigJQgZmFpeGEgY29uZmVyaWRhIGNvbW8gW2xvbmddIEFOVEVTIGRvIGNhc3Q6IHVtIFtpbnRdCiAgICAgICAgICAgICAgICAgICAgIyBkaXJldG8gZGUgOTk5OTk5OTk5OTkgKEludDY0IG5vIFBvd2VyU2hlbGwgNykgbGFuw6dhdmEKICAgICAgICAgICAgICAgICAgICAjIGV4Y2XDp8OjbyBlIGEgZXhlY3XDp8OjbyBtb3JyaWEgY29tIGVycm8gZ2VyYWwgKDEpIGVtIHZleiBkZQogICAgICAgICAgICAgICAgICAgICMgZXJybyBkZSBjb25maWd1cmHDp8OjbyBmYWlsLWNsb3NlZCAoNykuCiAgICAgICAgICAgICAgICAgICAgJG4gPSBbbG9uZ10kdgogICAgICAgICAgICAgICAgICAgIGlmICgkbiAtbHQgJGRlZi5NaW4gLW9yICRuIC1ndCAkZGVmLk1heCkgeyAkZXJyb3MgKz0gIickbm9tZScgZGV2ZSBlc3RhciBlbnRyZSAkKCRkZWYuTWluKSBlICQoJGRlZi5NYXgpLiBSZWNlYmlkbzogJG4uIiB9CiAgICAgICAgICAgICAgICAgICAgZWxzZSB7ICRjZmdbJGRlc3Rpbm9dID0gW2ludF0kbiB9CiAgICAgICAgICAgICAgICB9IGVsc2VpZiAoKCR2LkdldFR5cGUoKS5GdWxsTmFtZSAtZXEgJ1N5c3RlbS5OdW1lcmljcy5CaWdJbnRlZ2VyJykgLW9yCiAgICAgICAgICAgICAgICAgICAgICAgICAgKCgkdiAtaXMgW2RvdWJsZV0gLW9yICR2IC1pcyBbZGVjaW1hbF0pIC1hbmQgW01hdGhdOjpBYnMoW2RvdWJsZV0kdikgLWd0IFtkb3VibGVdW2xvbmddOjpNYXhWYWx1ZSkpIHsKICAgICAgICAgICAgICAgICAgICAjIEludGVpcm8gSlNPTiBhbMOpbSBkZSBJbnQ2NDogQmlnSW50ZWdlciBubyBQb3dlclNoZWxsIDcsCiAgICAgICAgICAgICAgICAgICAgIyBkZWNpbWFsL2RvdWJsZSBubyA1LjEg4oCUIGZvcmEgZGEgZmFpeGEsIG7Do28gImZyYWNpb27DoXJpbyIuCiAgICAgICAgICAgICAgICAgICAgJGVycm9zICs9ICInJG5vbWUnIGRldmUgZXN0YXIgZW50cmUgJCgkZGVmLk1pbikgZSAkKCRkZWYuTWF4KS4gUmVjZWJpZG86ICR2LiIKICAgICAgICAgICAgICAgIH0gZWxzZWlmICgkdiAtaXMgW2RvdWJsZV0gLW9yICR2IC1pcyBbZGVjaW1hbF0pIHsKICAgICAgICAgICAgICAgICAgICAkZXJyb3MgKz0gIickbm9tZScgZGV2ZSBzZXIgaW50ZWlybywgbsOjbyBmcmFjaW9uw6FyaW8uIFJlY2ViaWRvOiAkdi4iCiAgICAgICAgICAgICAgICB9IGVsc2UgeyAkZXJyb3MgKz0gIickbm9tZScgZGV2ZSBzZXIgdW0gbsO6bWVybyBpbnRlaXJvIEpTT04gKHNlbSBhc3BhcykuIFJlY2ViaWRvOiAnJHYnICgkdGlwb1JlY2ViaWRvKS4iIH0KICAgICAgICAgICAgfQogICAgICAgICAgICAncGF0aCcgewogICAgICAgICAgICAgICAgaWYgKCR2IC1pc25vdCBbc3RyaW5nXSkgeyAkZXJyb3MgKz0gIickbm9tZScgZGV2ZSBzZXIgdW1hIHN0cmluZyBkZSBjYW1pbmhvLiBSZWNlYmlkbzogJHRpcG9SZWNlYmlkby4iIH0KICAgICAgICAgICAgICAgIGVsc2VpZiAoLW5vdCAoVGVzdC1DYW1pbmhvU2ludGF4ZVZhbGlkYSAkdikpIHsgJGVycm9zICs9ICInJG5vbWUnIG7Do28gw6kgdW0gY2FtaW5obyB2w6FsaWRvOiAnJHYnLiIgfQogICAgICAgICAgICAgICAgZWxzZSB7ICRjZmdbJGRlc3Rpbm9dID0gJHYuVHJpbSgpIH0KICAgICAgICAgICAgfQogICAgICAgICAgICAnbnRwJyB7CiAgICAgICAgICAgICAgICBpZiAoJHYgLWlzbm90IFtzdHJpbmddKSB7ICRlcnJvcyArPSAiJyRub21lJyBkZXZlIHNlciB1bWEgc3RyaW5nLiBSZWNlYmlkbzogJHRpcG9SZWNlYmlkby4iIH0KICAgICAgICAgICAgICAgIGVsc2VpZiAoLW5vdCAoVGVzdC1MaXN0YU5UUFZhbGlkYSAkdikpIHsgJGVycm9zICs9ICInJG5vbWUnIGludsOhbGlkby4gRm9ybWF0byBlc3BlcmFkbzogJ2hvc3QsMHg4IGhvc3QyLDB4OCcuIFJlY2ViaWRvOiAnJHYnLiIgfQogICAgICAgICAgICAgICAgZWxzZSB7ICRjZmdbJGRlc3Rpbm9dID0gJHYuVHJpbSgpIH0KICAgICAgICAgICAgfQogICAgICAgICAgICAnYXJyYXk8c3RyaW5nPicgewogICAgICAgICAgICAgICAgJGl0ZW5zID0gQCgkdikKICAgICAgICAgICAgICAgICRsaW1wb3MgPSBAKCkKICAgICAgICAgICAgICAgIGZvcmVhY2ggKCRpIGluICRpdGVucykgewogICAgICAgICAgICAgICAgICAgIGlmICgkaSAtaXNub3QgW3N0cmluZ10pIHsgJGVycm9zICs9ICInJG5vbWUnOiB0b2RvcyBvcyBpdGVucyBkZXZlbSBzZXIgc3RyaW5ncy4gSXRlbSBpbnbDoWxpZG86ICckaScuIjsgY29udGludWUgfQogICAgICAgICAgICAgICAgICAgICR0ID0gJGkuVHJpbSgpCiAgICAgICAgICAgICAgICAgICAgaWYgKC1ub3QgJHQpIHsgJGVycm9zICs9ICInJG5vbWUnOiBpdGVtIHZhemlvIG7Do28gw6kgcGVybWl0aWRvLiI7IGNvbnRpbnVlIH0KICAgICAgICAgICAgICAgICAgICBpZiAoJGxpbXBvcyAtY29udGFpbnMgJHQpIHsgJGVycm9zICs9ICInJG5vbWUnOiBpdGVtIGR1cGxpY2FkbyAnJHQnLiI7IGNvbnRpbnVlIH0KICAgICAgICAgICAgICAgICAgICAkbGltcG9zICs9ICR0CiAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICBpZiAoJGVycm9zLkNvdW50IC1lcSAwIC1vciAtbm90ICgkZXJyb3MgLW1hdGNoIFtyZWdleF06OkVzY2FwZSgiJyRub21lJyIpKSkgeyAkY2ZnWyRkZXN0aW5vXSA9IEAoJGxpbXBvcykgfQogICAgICAgICAgICB9CiAgICAgICAgICAgICdhcnJheTxvYmpldG8+JyB7CiAgICAgICAgICAgICAgICAkaXRlbnMgPSBAKCR2KQogICAgICAgICAgICAgICAgJGxpbXBvcyA9IEAoKTsgJHZpc3Rvc1JhaXogPSBAKCkKICAgICAgICAgICAgICAgIGZvcmVhY2ggKCRpIGluICRpdGVucykgewogICAgICAgICAgICAgICAgICAgIGlmICgkbnVsbCAtZXEgJGkpIHsgJGVycm9zICs9ICInJG5vbWUnOiBpdGVtIG51bG8uIjsgY29udGludWUgfQogICAgICAgICAgICAgICAgICAgICMgMTYg4oCUIHPDsyBhcyBwcm9wcmllZGFkZXMgZG9jdW1lbnRhZGFzIHPDo28gYWNlaXRhcwogICAgICAgICAgICAgICAgICAgICRwcm9wcyA9IEAoJGkuUFNPYmplY3QuUHJvcGVydGllcy5OYW1lKQogICAgICAgICAgICAgICAgICAgICRkZXNjb25oZWNpZGFzID0gQCgkcHJvcHMgfCBXaGVyZS1PYmplY3QgeyAkXyAtbm90aW4gQCgnTmF2ZWdhZG9yJywgJ1JhaXonKSB9KQogICAgICAgICAgICAgICAgICAgIGlmICgkZGVzY29uaGVjaWRhcy5Db3VudCAtZ3QgMCkgewogICAgICAgICAgICAgICAgICAgICAgICAkbXNnID0gIickbm9tZSc6IHByb3ByaWVkYWRlIGRlc2NvbmhlY2lkYSBlbSB1bSBpdGVtOiAkKCRkZXNjb25oZWNpZGFzIC1qb2luICcsICcpLiBBY2VpdGFzOiBOYXZlZ2Fkb3IsIFJhaXouIgogICAgICAgICAgICAgICAgICAgICAgICBpZiAoJFNjcmlwdDpFc3RhZG8uTW9kb0VmZXRpdm8gLWVxICdDb3Jwb3JhdGl2bycpIHsgJGVycm9zICs9ICRtc2c7IGNvbnRpbnVlIH0KICAgICAgICAgICAgICAgICAgICAgICAgZWxzZSB7ICRhdmlzb3MgKz0gKCRtc2cgKyAnIEl0ZW0gaWdub3JhZG8uJyk7IGNvbnRpbnVlIH0KICAgICAgICAgICAgICAgICAgICB9CgogICAgICAgICAgICAgICAgICAgICRuYXYgPSAkbnVsbDsgJHJhaXogPSAkbnVsbAogICAgICAgICAgICAgICAgICAgIHRyeSB7ICRuYXYgPSAiJCgkaS5OYXZlZ2Fkb3IpIjsgJHJhaXogPSAiJCgkaS5SYWl6KSIgfSBjYXRjaCB7IH0KICAgICAgICAgICAgICAgICAgICBpZiAoLW5vdCAkbmF2IC1vciAtbm90ICRyYWl6KSB7ICRlcnJvcyArPSAiJyRub21lJzogY2FkYSBpdGVtIHByZWNpc2EgdGVyICdOYXZlZ2Fkb3InIGUgJ1JhaXonLiI7IGNvbnRpbnVlIH0KCiAgICAgICAgICAgICAgICAgICAgIyAxNSDigJQgbyBub21lIHByZWNpc2EgZXhpc3RpciBubyBjYXTDoWxvZ28gKFRvckJyb3dlciA9PiBlcnJvKQogICAgICAgICAgICAgICAgICAgICRjaGF2ZXNDYXQgPSBAKEdldC1DYXRhbG9nb05hdmVnYWRvcmVzIHwgRm9yRWFjaC1PYmplY3QgeyAkXy5DaGF2ZSB9KQogICAgICAgICAgICAgICAgICAgICRjaGF2ZU9rID0gJGNoYXZlc0NhdCB8IFdoZXJlLU9iamVjdCB7ICRfIC1pZXEgJG5hdi5UcmltKCkgfSB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDEKICAgICAgICAgICAgICAgICAgICBpZiAoLW5vdCAkY2hhdmVPaykgewogICAgICAgICAgICAgICAgICAgICAgICAkbXNnID0gIickbm9tZSc6IG5hdmVnYWRvciAnJG5hdicgbsOjbyBleGlzdGUgbm8gY2F0w6Fsb2dvLiBWYWxvcmVzIGFjZWl0b3M6ICQoJGNoYXZlc0NhdCAtam9pbiAnLCAnKS4iCiAgICAgICAgICAgICAgICAgICAgICAgIGlmICgkU2NyaXB0OkVzdGFkby5Nb2RvRWZldGl2byAtZXEgJ0NvcnBvcmF0aXZvJykgeyAkZXJyb3MgKz0gJG1zZzsgY29udGludWUgfQogICAgICAgICAgICAgICAgICAgICAgICBlbHNlIHsgJGF2aXNvcyArPSAoJG1zZyArICcgSXRlbSBpZ25vcmFkby4nKTsgY29udGludWUgfQogICAgICAgICAgICAgICAgICAgIH0KCiAgICAgICAgICAgICAgICAgICAgaWYgKC1ub3QgKFRlc3QtQ2FtaW5ob1NpbnRheGVWYWxpZGEgJHJhaXopKSB7ICRlcnJvcyArPSAiJyRub21lJzogcmFpeiBpbnbDoWxpZGEgJyRyYWl6Jy4iOyBjb250aW51ZSB9CiAgICAgICAgICAgICAgICAgICAgaWYgKC1ub3QgKFRlc3QtQ2FtaW5ob1RvdGFsbWVudGVRdWFsaWZpY2FkbyAkcmFpeikpIHsgJGVycm9zICs9ICInJG5vbWUnOiBhIHJhaXogJyRyYWl6JyBwcmVjaXNhIHNlciB0b3RhbG1lbnRlIHF1YWxpZmljYWRhIChleC46IEQ6XEFwcHNcLi4uIG91IFxcc2Vydmlkb3Jcc2hhcmVcLi4uKS4iOyBjb250aW51ZSB9CgogICAgICAgICAgICAgICAgICAgICMgMTcg4oCUIGRlZHVwbGljYXIgREVQT0lTIGRlIG5vcm1hbGl6YXI6ICdEOlxBXFRvcicsICdEOlxBXFRvclwnCiAgICAgICAgICAgICAgICAgICAgIyBlICdEOlxBXFhcLi5cVG9yJyBzw6NvIGEgbWVzbWEgcmFpei4KICAgICAgICAgICAgICAgICAgICAkcmFpek5vcm0gPSBHZXQtQ2FtaW5ob05vcm1hbGl6YWRvICRyYWl6CiAgICAgICAgICAgICAgICAgICAgaWYgKC1ub3QgJHJhaXpOb3JtKSB7ICRlcnJvcyArPSAiJyRub21lJzogcmFpeiBuw6NvIG5vcm1hbGl6w6F2ZWwgJyRyYWl6Jy4iOyBjb250aW51ZSB9CiAgICAgICAgICAgICAgICAgICAgaWYgKCR2aXN0b3NSYWl6IC1jb250YWlucyAkcmFpek5vcm0pIHsKICAgICAgICAgICAgICAgICAgICAgICAgJG1zZyA9ICInJG5vbWUnOiByYWl6IGR1cGxpY2FkYSBhcMOzcyBub3JtYWxpemHDp8OjbyAoJyRyYWl6JyByZXNvbHZlIHBhcmEgJyRyYWl6Tm9ybScpLiIKICAgICAgICAgICAgICAgICAgICAgICAgaWYgKCRTY3JpcHQ6RXN0YWRvLk1vZG9FZmV0aXZvIC1lcSAnQ29ycG9yYXRpdm8nKSB7ICRlcnJvcyArPSAkbXNnIH0gZWxzZSB7ICRhdmlzb3MgKz0gKCRtc2cgKyAnIER1cGxpY2F0YSBpZ25vcmFkYS4nKSB9CiAgICAgICAgICAgICAgICAgICAgICAgIGNvbnRpbnVlCiAgICAgICAgICAgICAgICAgICAgfQogICAgICAgICAgICAgICAgICAgICR2aXN0b3NSYWl6ICs9ICRyYWl6Tm9ybQogICAgICAgICAgICAgICAgICAgICRsaW1wb3MgKz0gW3BzY3VzdG9tb2JqZWN0XUB7IE5hdmVnYWRvciA9ICRjaGF2ZU9rOyBSYWl6ID0gJHJhaXpOb3JtIH0KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgIGlmICgtbm90ICgkZXJyb3MgLW1hdGNoIFtyZWdleF06OkVzY2FwZSgiJyRub21lJyIpKSkgeyAkY2ZnWyRkZXN0aW5vXSA9IEAoJGxpbXBvcykgfQogICAgICAgICAgICB9CiAgICAgICAgICAgICd1cmwnIHsKICAgICAgICAgICAgICAgICMgNy42IOKAlCBVUkwgZG8gY29sZXRvciBkZSB0ZWxlbWV0cmlhOiB2YXppbyA9IG5lbmh1bTsgc2Vuw6NvIGh0dHBzIChodHRwIHPDsyBwYXJhIG8gcHLDs3ByaW8gY29tcHV0YWRvcikKICAgICAgICAgICAgICAgIGlmICgkdiAtaXNub3QgW3N0cmluZ10pIHsgJGVycm9zICs9ICInJG5vbWUnIGRldmUgc2VyIHVtIHRleHRvIChVUkwpLiBSZWNlYmlkbzogJHRpcG9SZWNlYmlkby4iIH0KICAgICAgICAgICAgICAgIGVsc2VpZiAoLW5vdCAkdi5UcmltKCkpIHsgJGNmZ1skZGVzdGlub10gPSAnJyB9CiAgICAgICAgICAgICAgICBlbHNlIHsgJHZ1ID0gVGVzdC1VcmxUZWxlbWV0cmlhIC1VcmwgJHYuVHJpbSgpOyBpZiAoJHZ1LlZhbGlkYSkgeyAkY2ZnWyRkZXN0aW5vXSA9ICR2LlRyaW0oKSB9IGVsc2UgeyAkZXJyb3MgKz0gKCInezB9JyBpbnbDoWxpZGE6IHsxfS4iIC1mICRub21lLCAkdnUuTW90aXZvKSB9IH0KICAgICAgICAgICAgfQogICAgICAgICAgICAnaWRlbnRpZmljYWRvcicgewogICAgICAgICAgICAgICAgIyA3LjYg4oCUIG5vbWUgKGRlIHZhcmnDoXZlbCBkZSBhbWJpZW50ZSk6IGxldHJhcywgZMOtZ2l0b3MgZSBfLCBzZW0gY29tZcOnYXIgcG9yIGTDrWdpdG8KICAgICAgICAgICAgICAgIGlmICgkdiAtaXNub3QgW3N0cmluZ10gLW9yICR2IC1ub3RtYXRjaCAnXltBLVphLXpfXVtBLVphLXowLTlfXXswLDYzfSQnKSB7ICRlcnJvcyArPSAoIid7MH0nIGRldmUgc2VyIHVtIG5vbWUgZGUgdmFyacOhdmVsIChsZXRyYXMsIGTDrWdpdG9zIGUgXykuIFJlY2ViaWRvOiAnezF9Jy4iIC1mICRub21lLCAkdikgfQogICAgICAgICAgICAgICAgZWxzZSB7ICRjZmdbJGRlc3Rpbm9dID0gJHYgfQogICAgICAgICAgICB9CiAgICAgICAgICAgICdlbnVtJyB7CiAgICAgICAgICAgICAgICAjIDcuNSDigJQgdGV4dG8gZGUgdW0gY29uanVudG8gZmVjaGFkbyAoY2FpeGEgaWdub3JhZGE7IGdyYXZhIGEgZm9ybWEgY2Fuw7RuaWNhKQogICAgICAgICAgICAgICAgaWYgKCR2IC1pc25vdCBbc3RyaW5nXSkgeyAkZXJyb3MgKz0gKCInezB9JyBkZXZlIHNlciB1bSB0ZXh0byBlbnRyZTogezF9LiBSZWNlYmlkbzogezJ9LiIgLWYgJG5vbWUsICgkZGVmLlZhbG9yZXMgLWpvaW4gJywgJyksICR0aXBvUmVjZWJpZG8pIH0KICAgICAgICAgICAgICAgIGVsc2UgewogICAgICAgICAgICAgICAgICAgICRjYW5vbiA9IEAoJGRlZi5WYWxvcmVzIHwgV2hlcmUtT2JqZWN0IHsgJF8gLWllcSAkdi5UcmltKCkgfSkgfCBTZWxlY3QtT2JqZWN0IC1GaXJzdCAxCiAgICAgICAgICAgICAgICAgICAgaWYgKC1ub3QgJGNhbm9uKSB7ICRlcnJvcyArPSAoIid7MH0nIGludsOhbGlkbzogJ3sxfScuIFZhbG9yZXMgYWNlaXRvczogezJ9LiIgLWYgJG5vbWUsICR2LCAoJGRlZi5WYWxvcmVzIC1qb2luICcsICcpKSB9CiAgICAgICAgICAgICAgICAgICAgZWxzZSB7ICRjZmdbJGRlc3Rpbm9dID0gJGNhbm9uIH0KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgfQogICAgICAgICAgICAnYXJyYXk8c2lkPicgewogICAgICAgICAgICAgICAgIyA3LjUg4oCUIGxpc3RhIGRlIFNJRHMgKGNvbnRhcyBvdSBncnVwb3MpIHByb3RlZ2lkb3MgYWRpY2lvbmFsbWVudGUKICAgICAgICAgICAgICAgICRsaW1wb3MgPSBAKCkKICAgICAgICAgICAgICAgIGZvcmVhY2ggKCRpIGluIEAoJHYpKSB7CiAgICAgICAgICAgICAgICAgICAgaWYgKCRpIC1pc25vdCBbc3RyaW5nXSkgeyAkZXJyb3MgKz0gIickbm9tZSc6IHRvZG9zIG9zIGl0ZW5zIGRldmVtIHNlciBTSURzIGVtIHRleHRvLiI7IGNvbnRpbnVlIH0KICAgICAgICAgICAgICAgICAgICAkdCA9ICRpLlRyaW0oKS5Ub1VwcGVySW52YXJpYW50KCkKICAgICAgICAgICAgICAgICAgICBpZiAoJHQgLW5vdG1hdGNoICdeUy0xLVxkKygtXGQrKSskJykgeyAkZXJyb3MgKz0gIickbm9tZSc6IFNJRCBpbnbDoWxpZG8gJyRpJy4iOyBjb250aW51ZSB9CiAgICAgICAgICAgICAgICAgICAgaWYgKCRsaW1wb3MgLWNvbnRhaW5zICR0KSB7ICRlcnJvcyArPSAiJyRub21lJzogU0lEIGR1cGxpY2FkbyAnJHQnLiI7IGNvbnRpbnVlIH0KICAgICAgICAgICAgICAgICAgICAkbGltcG9zICs9ICR0CiAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICBpZiAoLW5vdCAoJGVycm9zIC1tYXRjaCBbcmVnZXhdOjpFc2NhcGUoIickbm9tZSciKSkpIHsgJGNmZ1skZGVzdGlub10gPSBAKCRsaW1wb3MpIH0KICAgICAgICAgICAgfQogICAgICAgICAgICAnYXJyYXk8cGF0aD4nIHsKICAgICAgICAgICAgICAgICRpdGVucyA9IEAoJHYpCiAgICAgICAgICAgICAgICAkbGltcG9zID0gQCgpCiAgICAgICAgICAgICAgICBmb3JlYWNoICgkaSBpbiAkaXRlbnMpIHsKICAgICAgICAgICAgICAgICAgICBpZiAoJGkgLWlzbm90IFtzdHJpbmddKSB7ICRlcnJvcyArPSAiJyRub21lJzogdG9kb3Mgb3MgaXRlbnMgZGV2ZW0gc2VyIGNhbWluaG9zIGVtIHN0cmluZy4iOyBjb250aW51ZSB9CiAgICAgICAgICAgICAgICAgICAgJHQgPSAkaS5UcmltKCkKICAgICAgICAgICAgICAgICAgICBpZiAoLW5vdCAkdCkgeyAkZXJyb3MgKz0gIickbm9tZSc6IGNhbWluaG8gdmF6aW8gbsOjbyDDqSBwZXJtaXRpZG8uIjsgY29udGludWUgfQogICAgICAgICAgICAgICAgICAgIGlmICgtbm90IChUZXN0LUNhbWluaG9TaW50YXhlVmFsaWRhICR0KSkgeyAkZXJyb3MgKz0gIickbm9tZSc6IGNhbWluaG8gaW52w6FsaWRvICckdCcuIjsgY29udGludWUgfQogICAgICAgICAgICAgICAgICAgIGlmICgtbm90IChUZXN0LUNhbWluaG9Ub3RhbG1lbnRlUXVhbGlmaWNhZG8gJHQpKSB7ICRlcnJvcyArPSAiJyRub21lJzogbyBjYW1pbmhvICckdCcgcHJlY2lzYSBzZXIgdG90YWxtZW50ZSBxdWFsaWZpY2FkbyAoZXguOiBEOlxBcHBzXC4uLiBvdSBcXHNlcnZpZG9yXHNoYXJlXC4uLikuIjsgY29udGludWUgfQogICAgICAgICAgICAgICAgICAgIGlmICgkbGltcG9zIC1jb250YWlucyAkdCkgeyAkZXJyb3MgKz0gIickbm9tZSc6IGNhbWluaG8gZHVwbGljYWRvICckdCcuIjsgY29udGludWUgfQogICAgICAgICAgICAgICAgICAgICRsaW1wb3MgKz0gJHQKICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgIGlmICgtbm90ICgkZXJyb3MgLW1hdGNoIFtyZWdleF06OkVzY2FwZSgiJyRub21lJyIpKSkgeyAkY2ZnWyRkZXN0aW5vXSA9IEAoJGxpbXBvcykgfQogICAgICAgICAgICB9CiAgICAgICAgICAgIGRlZmF1bHQgeyAkZXJyb3MgKz0gIickbm9tZScgcG9zc3VpIHRpcG8gZGUgZXNxdWVtYSBuw6NvIHJlY29uaGVjaWRvICgnJCgkZGVmLlRpcG8pJykuIiB9CiAgICAgICAgfQogICAgfQoKICAgICMgLS0tLSBBbGlhcyBsZWdhZG8gJ1RhbWFuaG9NYXhpbW9Mb2dNQicgLT4gJ0xpbWl0ZURldGFsaGFtZW50b0xvZ01CJyAtLS0tCiAgICAjIFJlc29sdmlkbyBwZWxvcyBWQUxPUkVTIEJSVVRPUyBsaWRvcyBkbyBKU09OLCBudW5jYSBwZWxhIG9yZGVtIGVtIHF1ZSBhcwogICAgIyBwcm9wcmllZGFkZXMgYXBhcmVjZW0gbm8gYXJxdWl2by4KICAgICR0ZW1BbGlhcyAgICA9ICR2aXN0b3MuQ29udGFpbnMoJ1RhbWFuaG9NYXhpbW9Mb2dNQicpCiAgICAkdGVtQ2Fub25pY28gPSAkdmlzdG9zLkNvbnRhaW5zKCdMaW1pdGVEZXRhbGhhbWVudG9Mb2dNQicpCgogICAgaWYgKCR0ZW1BbGlhcyAtYW5kICR0ZW1DYW5vbmljbykgewogICAgICAgICR2QWxpYXMgICAgPSAkYnJ1dG9zWydUYW1hbmhvTWF4aW1vTG9nTUInXQogICAgICAgICR2Q2Fub25pY28gPSAkYnJ1dG9zWydMaW1pdGVEZXRhbGhhbWVudG9Mb2dNQiddCiAgICAgICAgaWYgKCR2QWxpYXMgLW5lICR2Q2Fub25pY28pIHsKICAgICAgICAgICAgJG1zZyA9ICInVGFtYW5ob01heGltb0xvZ01CJyAoJHZBbGlhcykgZSAnTGltaXRlRGV0YWxoYW1lbnRvTG9nTUInICgkdkNhbm9uaWNvKSBmb3JhbSBpbmZvcm1hZG9zIGNvbSB2YWxvcmVzIGRpZmVyZW50ZXMuIgogICAgICAgICAgICBpZiAoJFNjcmlwdDpFc3RhZG8uTW9kb0VmZXRpdm8gLWVxICdDb3Jwb3JhdGl2bycpIHsKICAgICAgICAgICAgICAgICRlcnJvcyArPSAoJG1zZyArICcgRW0gbW9kbyBDb3Jwb3JhdGl2byBpc3NvIMOpIGFtYsOtZ3VvIGRlbWFpcyBwYXJhIHByb3NzZWd1aXIuJykKICAgICAgICAgICAgfSBlbHNlIHsKICAgICAgICAgICAgICAgICRhdmlzb3MgKz0gKCRtc2cgKyAiIEEgY2hhdmUgY2Fuw7RuaWNhICdMaW1pdGVEZXRhbGhhbWVudG9Mb2dNQicgcHJldmFsZWNlICh2YWxvciBhcGxpY2FkbzogJHZDYW5vbmljbyBNQikuIikKICAgICAgICAgICAgICAgICRjZmdbJ0xpbWl0ZURldGFsaGFtZW50b0xvZ01CJ10gPSAkdkNhbm9uaWNvCiAgICAgICAgICAgIH0KICAgICAgICB9CiAgICB9IGVsc2VpZiAoJHRlbUFsaWFzKSB7CiAgICAgICAgJGNmZ1snTGltaXRlRGV0YWxoYW1lbnRvTG9nTUInXSA9ICRicnV0b3NbJ1RhbWFuaG9NYXhpbW9Mb2dNQiddCiAgICAgICAgJGF2aXNvcyArPSAiJ1RhbWFuaG9NYXhpbW9Mb2dNQicgw6kgYWxpYXMgbGVnYWRvIGRlICdMaW1pdGVEZXRhbGhhbWVudG9Mb2dNQicgKHZhbG9yIGFwbGljYWRvOiAkKCRjZmdbJ0xpbWl0ZURldGFsaGFtZW50b0xvZ01CJ10pIE1CKS4gTyBsaW1pdGUgZGVzbGlnYSBvIGRldGFsaGFtZW50byBpdGVtIGEgaXRlbTsgbsOjbyB0cnVuY2EgbmVtIHJvdGFjaW9uYSBvIGxvZy4iCiAgICB9CiAgICAjIEEgY2hhdmUgbGVnYWRhIHNlbXByZSByZWZsZXRlIG8gdmFsb3IgZWZldGl2bywgcGFyYSB0cmFuc3BhcsOqbmNpYSBubyBsb2cuCiAgICAkY2ZnWydUYW1hbmhvTWF4aW1vTG9nTUInXSA9ICRjZmdbJ0xpbWl0ZURldGFsaGFtZW50b0xvZ01CJ10KCiAgICAjIC0tLS0gNy41OiB2ZXJzw6NvIGRvIGZvcm1hdG8gZSBjaGF2ZXMgbGVnYWRhcyAtLS0tCiAgICAjIEFycXVpdm8gU0VNIFZlcnNhb0NvbmZpZyA9IGZvcm1hdG8gYW50ZXJpb3Igw6AgNy41ICh2ZXJzw6NvIDEpLiBOYWRhIMOpCiAgICAjIGNvbnZlcnRpZG8gZW0gc2lsw6puY2lvOiBhcyBjaGF2ZXMgYW50aWdhcyBuw6NvIHZpcmFtIGFzIG5vdmFzIGF1dG9yaXphw6fDtWVzLgogICAgaWYgKC1ub3QgJHZpc3Rvcy5Db250YWlucygnVmVyc2FvQ29uZmlnJykpIHsKICAgICAgICAkY2ZnWydWZXJzYW9Db25maWcnXSA9IDEKICAgICAgICAkYXZpc29zICs9ICdjb25maWcuanNvbiBzZW0gVmVyc2FvQ29uZmlnIChmb3JtYXRvIGFudGVyaW9yIMOgIDcuNSk6IGRpYWduw7NzdGljbywgbGltcGV6YSBlIGF2YWxpYcOnw6NvIGZ1bmNpb25hbSwgbWFzIGFzIHBvbMOtdGljYXMgZGUgZXhjbHVzw6NvIGRlIHBlcmZpcyBmaWNhbSBCTE9RVUVBREFTIFtNSUdSQUNBT10g4oCUIGNvbmZpZ3VyYcOnw6NvIGFudGlnYSBuw6NvIMOpIGNvbnNlbnRpbWVudG8gcGFyYSBhcyByZWdyYXMgZGEgNy41LiBQYXJhIG1pZ3JhcjogIlZlcnNhb0NvbmZpZyI6IDIgZSBhcyBjaGF2ZXMgUGVybWl0aXJQb2xpdGljYUxvY2FsMTgwIC8gUGVybWl0aXJQb2xpdGljYUFEOU1lc2VzIC8gUGVybWl0aXJQb2xpdGljYUxvY2FsMzY1IChSRUFETUUsIHNlw6fDo28gMCkuJwogICAgfQogICAgJGxlZ2FkYXNQYWRyYW8gPSBAKCkKICAgIGZvcmVhY2ggKCRrIGluIEAoJHZpc3Rvcy5LZXlzKSkgewogICAgICAgICRkID0gJFNjcmlwdDpTY2hlbWFbJGtdCiAgICAgICAgaWYgKC1ub3QgJGQgLW9yIC1ub3QgJGQuQ29udGFpbnMoJ0xlZ2FkYScpKSB7IGNvbnRpbnVlIH0KICAgICAgICAkdmFsb3IgPSAkY2ZnWyRrXQogICAgICAgICRpZ3VhbCA9IGlmICgkdmFsb3IgLWlzIFtib29sXSAtb3IgJGQuUGFkcmFvIC1pcyBbYm9vbF0pIHsgW2Jvb2xdJHZhbG9yIC1lcSBbYm9vbF0kZC5QYWRyYW8gfSBlbHNlIHsgIiR2YWxvciIgLWVxICIkKCRkLlBhZHJhbykiIH0KICAgICAgICBpZiAoJGlndWFsKSB7ICRsZWdhZGFzUGFkcmFvICs9ICRrIH0KICAgICAgICBlbHNlIHsgJGF2aXNvcyArPSAoIkNoYXZlIExFR0FEQSAnezB9JyA9IHsxfTogezJ9LiIgLWYgJGssICR2YWxvciwgJGQuTGVnYWRhKSB9CiAgICB9CiAgICBpZiAoJGxlZ2FkYXNQYWRyYW8uQ291bnQpIHsgJGF2aXNvcyArPSAoJ0NoYXZlcyBsZWdhZGFzIHNlbSBlZmVpdG8gKHZhbG9yIHBhZHLDo28pLCBwb2RlbSBzZXIgcmVtb3ZpZGFzOiB7MH0uJyAtZiAoJGxlZ2FkYXNQYWRyYW8gLWpvaW4gJywgJykpIH0KCiAgICByZXR1cm4gW3BzY3VzdG9tb2JqZWN0XUB7IENvbmZpZyA9ICRjZmc7IEVycm9zID0gJGVycm9zOyBBdmlzb3MgPSAkYXZpc29zCiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgIE9yaWdlbSA9ICRhcnF1aXZvOyBFeHBsaWNpdG8gPSAkZXhwbGljaXRvIH0KfQ=='

# ---- fixturas da seleção (copiadas da Revisao790: mesma base fictícia, espiões e operador) ----
# ---- base fictícia ---------------------------------------------------------------
$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$T0 = [datetime]::SpecifyKind([datetime]'2026-10-03T12:00:00', [DateTimeKind]::Utc)
$DOM = 'S-1-5-21-7-7-7'; $SID_A = "$DOM-1101"; $SID_B = "$DOM-1102"; $SID_C = "$DOM-1103"; $SID_D = "$DOM-1104"
$MAQ = 'S-1-5-21-1-1-1'; $SID_L = "$MAQ-1005"; $SID_L2 = "$MAQ-1006"
$DCS = @('dc1.empresa.exemplo', 'dc2.empresa.exemplo')
$ADM_OK = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
$OKA = [pscustomobject]@{ Autorizado = $true; Motivos = @() }
$NEGA = [pscustomobject]@{ Autorizado = $false; Motivos = @('[TRAVA] seleção sem backup desligada (PermitirSelecaoSemBackup=false)') }
$REF = [pscustomobject]@{ Vigente = $true; AgoraUtc = $T0; Motivo = '' }
function New-TopoT { param([string[]]$Dcs = $DCS, [bool]$Completo = $true, [int]$Dominios = 1, [string]$DomSid = $DOM)
    [pscustomobject]@{ Encontrado = $true; DominioSid = $DomSid; DominioDns = 'empresa.exemplo'; Pdc = $Dcs[0]; DCs = @($Dcs | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = $false } })
                       Completo = $Completo; Origem = 'floresta'; Erros = @(); RaizFlorestaSid = $DomSid; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = $Dominios } }
function New-ObjT { param([string]$Sid, [string]$Uac = '512', [string[]]$Historico = @(), [string]$SidObjeto = $null)
    [pscustomobject]@{ Dn = "CN=$Sid,DC=empresa"; Sam = 'conta'; Guid = "g-$Sid"; SidObjeto = $(if ($SidObjeto) { $SidObjeto } else { $Sid }); SidHistorico = @($Historico); Uac = $Uac; LastLogonTimestamp = $null; Classes = @('user'); AdminCount = $null; PrimaryGroupId = '513' } }
function New-BuscaT { param([object[]]$Objetos = @(), [bool]$Ok = $true, [string]$Servidor = $DCS[0]) [pscustomobject]@{ Servidor = $Servidor; Sucesso = $Ok; Objetos = @($Objetos); Erro = $(if ($Ok) { $null } else { 'falha (teste)' }) } }
# presença por estado (Get-AvaliacaoPresencaAD PURA): prova recente (10 s), floresta de domínio único
function New-PresT { param([string]$Estado, [string]$Sid = $SID_A)
    $b = @{ Sid = $Sid; Tipo = 'Domínio'; Consultado = $true; Topologia = (New-TopoT); ConsultadoEmSeg = 100; AgoraSeg = 110 }
    switch ($Estado) {
        'AusenteComprovado' { $b.Buscas = @($DCS | ForEach-Object { New-BuscaT -Servidor $_ }) }   # 7.10 (F2) — a prova de ausência exige TODAS as réplicas graváveis (uma busca vazia por réplica)
        'Presente'          { $b.Busca = New-BuscaT -Objetos @(New-ObjT -Sid $Sid) }
        'Desabilitada'      { $b.Busca = New-BuscaT -Objetos @(New-ObjT -Sid $Sid -Uac '514') }
        'LocalConfirmada'   { return (Get-AvaliacaoPresencaAD -Sid $SID_L -Tipo 'Local' -MachineSid $MAQ -OrigemContaLocal 'Local') }
        'NaoConsultado'     { $b.Consultado = $false }
        'Timeout'           { $b.Interrupcao = 'tempo máximo da avaliação esgotado' }
        'Erro'              { $b.ErroAdaptador = 'servidor indisponível (teste)' }
    }
    return (Get-AvaliacaoPresencaAD @b) }
function New-LocT { param([double]$Dias = 0, [string]$Estado = 'Valido', $Utc = $null)
    $u = if ($null -ne $Utc) { [datetime]$Utc } else { $T0.AddDays(-$Dias) }
    [pscustomobject]@{ Estado = $Estado; UltimoUsoUtc = $(if ($Estado -eq 'SemFonte') { $null } else { $u }); Fonte = 'Win32_UserProfile.LastUseTime'; Confiabilidade = 'Confiavel'; AuxiliarMaisRecente = $false; Motivo = 'teste' } }
function New-EvT { param([double]$Dias = 0, $Pres = $null, [string]$Tipo = 'Domínio', [object[]]$Prot = @(), $Loc = $null)
    [pscustomobject]@{ Tipo = $Tipo; SemPerfil = $false; Local = $(if ($Loc) { $Loc } else { New-LocT -Dias $Dias }); PresencaAD = $Pres; Protecoes = @($Prot) } }
function Get-DecT { param($Ev, $Aut = $OKA, $Ref = $REF)
    Get-DecisaoPoliticaPerfil -Evidencia $Ev -Referencia $Ref -Permissoes ([pscustomobject]@{ SemBackupSelecao = $Aut }) -Contexto 'SemBackupSelecao' }
function Get-CodT { param($Dec) @(@($Dec.Motivos) | ForEach-Object { if ("$_" -match '^\[([A-Z0-9_]+)\]') { $Matches[1] } }) }

$Script:RotasCim = @{}
function Set-RotaCim { param([string]$Chave, [scriptblock]$Corpo) $Script:RotasCim[$Chave] = $Corpo }
$Script:MockCim = {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    $chave = if ($Query) { 'QUERY' } else { $ClassName }
    if ($Script:RotasCim.ContainsKey($chave)) { return (& $Script:RotasCim[$chave] $Filter $Namespace $Query) }
    Register-Violacao 'Get-CimInstance' "classe não roteada: $chave"; throw "Get-CimInstance não roteado no teste: $chave"
}
$Script:StatsIniciais = @{}; foreach ($k in @($Script:Stats.Keys)) { $Script:StatsIniciais[$k] = $Script:Stats[$k] }
$Script:EstadoChavesIniciais = @($Script:Estado.Keys)
function New-DepsT { param([hashtable]$PorSid = @{}, [bool]$Completo = $true)
    [pscustomobject]@{ PorSid = $PorSid; NaoResolvidos = @(); Completo = $Completo; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $(if ($Completo) { $null } else { 'falha (teste)' }) }
                         Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } } }
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    foreach ($k in @($Script:StatsIniciais.Keys)) { $Script:Stats[$k] = $Script:StatsIniciais[$k] }
    foreach ($k in @($Script:Stats.Keys | Where-Object { $Script:StatsIniciais.Keys -notcontains $_ })) { $Script:Stats[$k] = 0 }
    if (Get-Variable -Name StatsSimulados -Scope Script -ErrorAction SilentlyContinue) { foreach ($k in @($Script:StatsSimulados.Keys)) { $Script:StatsSimulados[$k] = 0 } }
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Estado.RunId = 'TESTE0007100'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.Cancelado = $false; $Script:Estado.PoliticaAtiva = 'Manual'
    $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @(); $Script:Estado.JsonFile = $null; $Script:Estado.LogFile = $null
    foreach ($k in 'PoliticaInativosAD', 'PoliticasPerfis', 'TemaCores', 'JsonObrigatorioFalhou', 'PreVooCodigo', 'TarefasInvalidas', 'Termino', 'StatusFinal', 'ExitCodeFinal', 'SelecaoSemBackup') { if ($Script:Estado.Contains($k)) { $Script:Estado[$k] = $null } }
    foreach ($k in @($Script:Estado.Keys | Where-Object { $Script:EstadoChavesIniciais -notcontains $_ })) { $Script:Estado[$k] = $null }
    if ($Script:Estado.Contains('HistoricoPlanos')) { $Script:Estado.HistoricoPlanos = New-Object System.Collections.ArrayList }
    if ($Script:Estado.Contains('SelecoesSemBackup')) { $Script:Estado.SelecoesSemBackup = New-Object System.Collections.ArrayList }
    if (Test-FuncaoExiste 'Reset-RegistroOperacoes') { Reset-RegistroOperacoes }
    $Script:Mensagens.Erros = @(); $Script:Mensagens.Avisos = @()
    $Script:ContasLocaisCompleto = $true; $Script:PrazoAvaliacaoADSeg = $null
    $Script:RelogioFixoUtc = $T0; Set-EvidenciaTemporalTeste -Utc $T0
    $Script:Estado.Inicio = Get-Date
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-TESTE'; Usuario = 'operador'; Administrador = $true; UsuarioSID = "$MAQ-9001"; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'; Workgroup = $null
                                          IngressoVerificado = $true; Sessoes = @(); SessoesCompleto = $true; SessoesResumo = 'nenhuma'; SO = 'Windows 11 Pro'; Build = 26100; Geracao = 'Windows 11'; TipoIngresso = 'AD' }
    $Script:NaoPausar = $true; $Script:Silencioso = $true; $NaoPausar = $true; $Silencioso = $true
    $Script:TelaT = New-Object System.Collections.ArrayList
}
function Set-AutorizadoSel { param([int]$Versao = 1)
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirSelecaoSemBackup = $true; $Script:Config.VersaoRegraSelecaoSemBackup = $Versao
    $Script:Config.PermitirRemoverPerfilDominio = $true; $Script:Config.VersaoConfig = 2 }
function New-PerfilT { param([string]$Pasta, [string]$Sid, [double]$DiasUso, [switch]$Carregado)
    $dir = Join-Path $Script:RaizPerfis $Pasta
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $uso = $T0.AddDays(-$DiasUso); [IO.Directory]::SetLastWriteTimeUtc($dir, $uso)
    [pscustomobject]@{ SID = $Sid; LocalPath = $dir; Special = $false; Loaded = [bool]$Carregado; LastUseTime = $uso } }
function Clear-PerfisT { foreach ($d in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPerfis -Force -ErrorAction SilentlyContinue)) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $d.FullName -Recurse -Force } }
# AD da rodada: $AD[SID] = 'Presente' | 'Ausente' | 'Falha'; espiões contam cada chamada
function Set-AdT { param([hashtable]$AD = @{}, [scriptblock]$NaBusca = $null)
    $Script:ADPres = $AD; $Script:NaBuscaT = $NaBusca
    if (-not (Get-Variable -Name MonoT -Scope Script -ErrorAction SilentlyContinue) -or $null -eq $Script:MonoT) { $Script:MonoT = 1000.0 }
    $Script:CancelT = $false
    Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT }
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    Set-Mock 'Test-CancelamentoSolicitado' { [bool]$Script:CancelT }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada ("AD:Topologia:{0}" -f $TimeoutSeg); New-TopoT }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada ("AD:Objeto:{0}" -f $Sid); if ($Script:NaBuscaT) { & $Script:NaBuscaT }
        $e = if ($Script:ADPres.ContainsKey($Sid)) { $Script:ADPres[$Sid] } else { 'Presente' }
        switch ($e) { 'Ausente' { New-BuscaT } 'Falha' { New-BuscaT -Ok $false } default { New-BuscaT -Objetos @(New-ObjT -Sid $Sid) } } }
    Set-Mock 'Read-GruposTokenAD' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada 'AD:Grupos'; [pscustomobject]@{ Sucesso = $true; Sids = @("$DOM-513"); Erro = $null } }
    $Script:Config.TimeoutConsultaADSegundos = 5 }
function Get-ChamadasADT { param([string]$Padrao = 'AD:*') @($Script:Chamadas | Where-Object { $_ -like $Padrao }) }
# cenário completo da seleção: perfis (Win32_UserProfile), ProfileList, contas, processos, dependências
function Set-CenarioSel { param([object[]]$Perfis = @(), [hashtable]$Contas = @{}, $Admins = $ADM_OK, $Deps = $null, [hashtable]$Processos = @{}, [bool]$ProcConfiavel = $true, [object[]]$ProfileListExtra = @(), $ProfileList = $null)
    $Script:PerfisT = New-Object System.Collections.ArrayList; foreach ($p in @($Perfis)) { [void]$Script:PerfisT.Add($p) }
    $Script:ContasT = $Contas; $Script:AdminsT = $Admins; $Script:DepsT = $(if ($Deps) { $Deps } else { New-DepsT }); $Script:ProcMapT = $Processos; $Script:ProcConfT = $ProcConfiavel
    $Script:PLExtraT = @($ProfileListExtra); $Script:PLFixoT = $ProfileList; $Script:ContasRemovidasT = @()
    Set-RotaCim 'Win32_UserProfile' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; @($Script:PerfisT | Where-Object { $_.SID -eq $s }) } else { @($Script:PerfisT) } }
    Set-RotaCim 'Win32_UserAccount' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; if ($Script:ContasT.ContainsKey($s) -and $Script:ContasRemovidasT -notcontains $s) { return @([pscustomobject]@{ SID = $s; Name = $Script:ContasT[$s].Nome }) } }; @() }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { $true }
    Set-Mock 'Get-SidsAdministradores' { $Script:AdminsT }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; $m = @{}; foreach ($k in $Script:ContasT.Keys) { if ($Script:ContasRemovidasT -notcontains $k) { $m[$k] = $Script:ContasT[$k] } }; $m }
    Set-Mock 'Get-MachineSid' { $MAQ }
    Set-Mock 'Get-DependenciasDeContas' { $Script:DepsT }
    Set-Mock 'Get-MapaProcessosPorSid' { Add-Chamada 'Processos:Mapa'; [pscustomobject]@{ Confiavel = $Script:ProcConfT; Mapa = $Script:ProcMapT; Erro = $(if ($Script:ProcConfT) { $null } else { 'falha (teste)' }) } }
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) Add-Chamada "Processos:$Sid"; $l = @(if ($Script:ProcMapT.ContainsKey($Sid)) { @($Script:ProcMapT[$Sid]) }); [pscustomobject]@{ Confiavel = $Script:ProcConfT; Processos = $l; Erro = $(if ($Script:ProcConfT) { $null } else { 'falha (teste)' }) } }
    Set-Mock 'Read-ProfileListRegistro' { Add-Chamada 'ProfileList:Leitura'
        if ($Script:PLFixoT) { return $Script:PLFixoT }
        [pscustomobject]@{ Completo = $true; Erro = $null; Entradas = @(@($Script:PerfisT | ForEach-Object { [pscustomobject]@{ Chave = $_.SID; Sid = $_.SID; Bak = $false; Caminho = $_.LocalPath } }) + @($Script:PLExtraT)) } }
    Set-Mock 'Update-SessoesAmbiente' { $Script:Ambiente.SessoesCompleto = $true; [pscustomobject]@{ Sessoes = @($Script:Ambiente.Sessoes); Completo = $true; Falhas = @() } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) Set-EvidenciaTemporalTeste -Utc $T0; $true }
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada "AD:Privilegio:$Sid"; [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'tokenGroups sem grupo protegido (teste)' } }
    Set-Mock 'Assert-CaminhoPerfil' { param($Caminho, $SidEsperado) $true }
    # ESPIÕES de mutação
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) Add-Chamada "MUT:Remove-CimInstance:$($InputObject.SID)"
        foreach ($x in @($Script:PerfisT | Where-Object { $_.SID -eq $InputObject.SID })) { [void]$Script:PerfisT.Remove($x); if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $x.LocalPath) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $x.LocalPath -Recurse -Force } } }
    Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) Add-Chamada "MUT:Remove-LocalUser:$SID"; $Script:ContasRemovidasT += "$SID" }
    Set-Mock 'Stop-Process' { [CmdletBinding()] param($Id, [switch]$Force) Add-Chamada 'MUT:Stop-Process' }
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "MUT:Nativo:$Arquivo"; [pscustomobject]@{ Codigo = 0; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    Set-Mock 'Backup-UserProfile' { param($Usuario, $Regra) Add-Chamada "MUT:Backup:$($Usuario.SID)"; $true }
    Set-Mock 'Remove-UserProfileFallbackSafely' { param($CaminhoPerfil, $SidEsperado, [switch]$VinculoPreValidado, $Tipo) Add-Chamada 'MUT:Fallback'; [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0; Completo = $false } }
    Set-Mock 'Remove-OrphanProfileRegistry' { param($Usuario) Add-Chamada "ProfileList:Remover:$($Usuario.SID)"; $true }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match '^(?i)(HK|Registry)') { return $false }; Microsoft.PowerShell.Management\Test-Path -LiteralPath $c }
    Set-Mock 'Get-DimensoesConsole' { ConvertTo-DimensoesConsole -LarguraJanela 100 -LarguraBuffer 100 -AlturaJanela 40 }
    # a tela desenhada fica como OBJETOS (linhas de segmentos) em $Script:TelaT
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($l in @($Linhas)) { [void]$Script:TelaT.Add($l) } }
    Set-Mock 'Show-LinhasPaginadas' { param($Linhas, $Titulo) Add-Chamada ('Paginas:' + $Titulo); foreach ($l in @($Linhas)) { [void]$Script:TelaT.Add($l) } }
    Set-AdT
}
function Get-Mut { return (Get-Chamadas 'MUT:*') }
function Set-RespostasT { param([string[]]$R = @())
    $Script:FilaT = New-Object System.Collections.Queue; foreach ($x in $R) { $Script:FilaT.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt); if ($Script:FilaT.Count) { $Script:FilaT.Dequeue() } else { '0' } } }   # fila vazia => '0' (sai de qualquer tela; nunca confirma)
function Set-OperadorT { $Script:NaoPausar = $false; $Script:Silencioso = $false; Set-Variable -Name NaoPausar -Value $false -Scope Script; Set-Variable -Name Silencioso -Value $false -Scope Script }
function Show-DiagT { param([bool]$Ok) if (-not $Ok) {
        Write-Host ("      chamadas: {0}" -f (($Script:Chamadas | Group-Object | ForEach-Object { '{0}x{1}' -f $_.Name, $_.Count }) -join '; ')) -ForegroundColor Yellow
        foreach ($x in @($Script:Log | Where-Object { $_ -match 'ABORTADO|ERRO|BLOQUEADO|REPLANEJAR' } | Select-Object -First 6)) { Write-Host "      log: $x" -ForegroundColor Yellow } }
    return $Ok }
function Get-PlanoSelT { param([switch]$SemAD) & { Get-AvaliacaoSelecaoSemBackup -ConsultarAD:(-not $SemAD) -Origem 'Teste' } 6> $null }
function Get-ItemT { param($Plano, [string]$Sid) @($Plano.Itens | Where-Object { $_.SID -eq $Sid }) | Select-Object -First 1 }
function New-LogPastaT { $d = Join-Path $Script:H.TmpBase ('log-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null
    $Script:Estado.LogFile = Join-Path $d ('Manutencao_{0}.log' -f $Script:Estado.RunId); [IO.File]::WriteAllText($Script:Estado.LogFile, ''); return $d }

function New-CenarioExecT {
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    $Script:PerfilL = New-PerfilT 'antigo' $SID_L 280
    $Script:PerfilC = New-PerfilT 'recente.EMPRESA' $SID_C 10
    Set-CenarioSel -Perfis @($Script:PerfilA, $Script:PerfilL, $Script:PerfilC) -Contas @{ $SID_L = [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-280); Origem = 'Local' } }
}
function Invoke-SelecaoT { param([string[]]$Respostas = @())
    Set-RespostasT $Respostas; Set-OperadorT
    try { & { Invoke-SelecaoSemBackup -Origem 'Menu' } *> $null; return $null }
    catch { Write-Host ("      exceção: {0}" -f $_.Exception.Message) -ForegroundColor Yellow; return $_.Exception.Message }
    finally { $Script:NaoPausar = $true; $Script:Silencioso = $true } }
function Get-UsuarioT { param($Item) [pscustomobject]@{ Nome = $Item.Nome; SID = $Item.SID; Perfil = $Item.Caminho; Tipo = $Item.Tipo; ContaLocal = $false; Ramo = $Item.Ramo } }

# ---- auxiliares próprios da 7.10 ------------------------------------------------------
# um alvo de domínio com 400 dias (ramo 364), avaliado e AUTORIZADO pela seleção
function New-AlvoF1T {
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    Set-CenarioSel -Perfis @($Script:PerfilA)
    $p = Get-PlanoSelT; return (Get-ItemT $p $SID_A) }
# chama o executor como a seleção chama; -Resultado só se o executor em teste o aceitar (controle negativo com a 7.9.0)
function Invoke-ExecutorT { param($Alvo)
    $res = @{}; $a = @{ Usuario = (Get-UsuarioT $Alvo); Dias = 0; Politica = 'SemBackupSelecao'; Decisao = $Alvo.Decisao }
    if (Test-ParamT 'Remove-UserProfileControlled' 'Resultado') { $a.Resultado = $res }
    $ok = $null; $erro = $null
    try { $ok = & { Remove-UserProfileControlled @a } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Ok = $ok; Res = $res; Erro = $erro; Mut = (Get-Chamadas "MUT:Remove-CimInstance:$($Alvo.SID)") } }
# aborto pela integridade do inventário: nenhuma remoção, revalidação REPROVADA com o motivo, efeito não iniciado
function Test-AbortoInventarioT { param($R, [string]$Codigo = '[INVENTARIO')
    $tem = $R.Res.Contains('Etapas')
    $motRev = if ($tem) { @($R.Res.Etapas.Revalidacao.Motivos) -join ' | ' } else { '' }
    $ok = ($R.Ok -ne $true) -and ($R.Mut -eq 0) -and ((Get-Mut) -eq 0) -and $tem -and ("$($R.Res.Etapas.Revalidacao.Estado)" -eq 'Reprovada') -and
          ("$($R.Res.Etapas.Efeito.Estado)" -eq 'NaoIniciada') -and ($motRev.Contains($Codigo)) -and ((Get-LogJ) -match 'ABORTADO \[INVENTARIO\]')
    if (-not $ok) { Write-Host ('      ok={0} mut={1} etapas={2} motivos={3} erro={4}' -f $R.Ok, $R.Mut, $tem, $motRev, $R.Erro) -ForegroundColor Yellow }
    return $ok }
function New-PerfilExtraT { param([string]$Sid, [string]$Caminho, [double]$Dias = 400)
    [pscustomobject]@{ SID = $Sid; LocalPath = $Caminho; Special = $false; Loaded = $false; LastUseTime = $T0.AddDays(-$Dias) } }
# presença PURA com uma busca por réplica (7.10: -Buscas e -MaxDCsProva; na 7.9.0 não existem => o caso reprova)
function Get-PresBuscasT { param([object[]]$Buscas, $Topo = $null, [int]$Max = 16, [double]$Agora = 110)
    if (-not $Topo) { $Topo = New-TopoT }
    Get-AvaliacaoPresencaAD -Sid $SID_A -Tipo 'Domínio' -Consultado $true -Topologia $Topo -Buscas $Buscas -ConsultadoEmSeg 100 -AgoraSeg $Agora -MaxDCsProva $Max }
function New-TopoRodcT { param([string[]]$Gravaveis = @('dc1.empresa.exemplo'), [string[]]$Rodcs = @('rodc1.empresa.exemplo'))
    $dcs = @(@($Gravaveis | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = $false } }) + @($Rodcs | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Filial'; RODC = $true } }))
    [pscustomobject]@{ Encontrado = $true; DominioSid = $DOM; DominioDns = 'empresa.exemplo'; Pdc = $Gravaveis[0]; DCs = $dcs; Completo = $true; Origem = 'floresta'; Erros = @()
                       RaizFlorestaSid = $DOM; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = 1 } }
# AD por RÉPLICA: $Script:ADServT[servidor] = 'Presente' | 'Ausente' | 'Falha' (a 790 só distinguia por SID)
function Set-AdPorServidorT { param([hashtable]$PorServidor)
    $Script:ADServT = $PorServidor
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada ("AD:Objeto:{0}" -f $Sid); Add-Chamada ("AD:Replica:{0}:{1}" -f $Servidor, $Sid)
        $e = "$($Script:ADServT[$Servidor])"
        if ($e -eq 'Presente') { New-BuscaT -Servidor $Servidor -Objetos @(New-ObjT -Sid $Sid) } elseif ($e -eq 'Falha') { New-BuscaT -Servidor $Servidor -Ok $false } else { New-BuscaT -Servidor $Servidor } } }
function Get-ItemExecT { param([string]$Sid) if (-not $Script:Estado.SelecaoSemBackup -or -not $Script:Estado.SelecaoSemBackup.Plano) { return $null }; Get-ItemT $Script:Estado.SelecaoSemBackup.Plano $Sid }
function Get-EtapaT { param($Item, [string]$Etapa) if ($Item -and $Item.PSObject.Properties['ResultadoExecucao'] -and $Item.ResultadoExecucao -and $Item.ResultadoExecucao.Etapas) { "$($Item.ResultadoExecucao.Etapas.$Etapa.Estado)" } else { '' } }

# =============================================================================
if (Test-Grupo 'F1') {
Write-Host ''; Write-Host '=== F1 — REVALIDAÇÃO REAPLICA A INTEGRIDADE DO INVENTÁRIO (DADOS ATUAIS) ===' -ForegroundColor Cyan
Test-Caso -Id 'F1.1' -Tipo Positivo 'Controle: inventário íntegro na avaliação E na revalidação => revalidação aprovada e UMA remoção (espião)' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; $r = Invoke-ExecutorT $alvo
    Show-DiagT (($alvo.Estado -eq 'Autorizado') -and ($r.Ok -eq $true) -and ($r.Mut -eq 1)) }
Test-Caso -Id 'F1.2' -Tipo Reproducao 'Chave ProfileList ".bak" do MESMO SID surge depois da avaliação => revalidação ABORTA [INVENTARIO], zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    $Script:PLExtraT = @([pscustomobject]@{ Chave = "$SID_A.bak"; Sid = $SID_A; Bak = $true; Caminho = $Script:PerfilA.LocalPath })
    Test-AbortoInventarioT (Invoke-ExecutorT $alvo) }
Test-Caso -Id 'F1.3' -Tipo Reproducao 'OUTRO SID passa a apontar para o MESMO caminho (provedor e ProfileList) depois da avaliação => aborta, zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    [void]$Script:PerfisT.Add((New-PerfilExtraT -Sid $SID_D -Caminho $Script:PerfilA.LocalPath))
    Test-AbortoInventarioT (Invoke-ExecutorT $alvo) }
Test-Caso -Id 'F1.4' -Tipo Reproducao 'O MESMO SID ganha um SEGUNDO perfil no provedor depois da avaliação => aborta [INVENTARIO_AMBIGUO], zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    $outro = Join-Path $Script:RaizPerfis 'maria.EMPRESA.000'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $outro -Force | Out-Null
    [void]$Script:PerfisT.Add((New-PerfilExtraT -Sid $SID_A -Caminho $outro))
    $r = Invoke-ExecutorT $alvo
    # a revalidação pode recusar antes (o provedor devolve dois perfis para o SID: "caminho mudou"); o que importa é o ABORTO sem
    # remoção — e o contrato de integridade, aplicado às fontes ATUAIS, também recusa o alvo por [INVENTARIO_AMBIGUO]
    $tem = $r.Res.Contains('Etapas'); $integ = if (Test-FuncaoExiste 'Get-IntegridadeAlvoAtual') { Get-IntegridadeAlvoAtual -Sid $SID_A -Caminho $Script:PerfilA.LocalPath -Raiz $Script:RaizPerfis } else { $null }
    $ok = ($r.Ok -ne $true) -and ($r.Mut -eq 0) -and ((Get-Mut) -eq 0) -and $tem -and ("$($r.Res.Etapas.Revalidacao.Estado)" -eq 'Reprovada') -and ("$($r.Res.Etapas.Efeito.Estado)" -eq 'NaoIniciada') -and
          $integ -and (-not $integ.Integro) -and ((@($integ.Motivos) -join ' ') -match 'INVENTARIO_AMBIGUO')
    if (-not $ok) { Write-Host ('      ok={0} mut={1} rev={2} integro={3} motivos={4}' -f $r.Ok, $r.Mut, $(if ($tem) { $r.Res.Etapas.Revalidacao.Estado }), $integ.Integro, (@($integ.Motivos) -join ' | ')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'F1.5' -Tipo Reproducao 'ProfileList lido só em PARTE no instante da remoção => fonte parcial BLOQUEIA (aborta), zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    $Script:PLFixoT = [pscustomobject]@{ Completo = $false; Erro = 'leitura parcial (teste)'; Entradas = @([pscustomobject]@{ Chave = $SID_A; Sid = $SID_A; Bak = $false; Caminho = $Script:PerfilA.LocalPath }) }
    Test-AbortoInventarioT (Invoke-ExecutorT $alvo) }
Test-Caso -Id 'F1.6' -Tipo Reproducao 'Provedor de perfis (Win32_UserProfile completo) indisponível no instante da remoção => aborta, zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    Set-RotaCim 'Win32_UserProfile' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; @($Script:PerfisT | Where-Object { $_.SID -eq $s }) } else { throw 'RPC indisponível (teste)' } }
    Test-AbortoInventarioT (Invoke-ExecutorT $alvo) }
Test-Caso -Id 'F1.7' -Tipo Contrato 'CONTRATO COMUM: o veredito por alvo (Get-IntegridadeAlvoInventario) é o do inventário INTEIRO (Merge-InventarioPerfis) em 300 inventários sorteados' {
    if (-not (Test-FuncaoExiste 'Get-IntegridadeAlvoInventario')) { return $false }
    $rnd = New-Object System.Random(7100); $div = @(); $raiz = 'C:\Users'
    for ($k = 0; $k -lt 300; $k++) {
        $cim = New-Object System.Collections.ArrayList; $pl = New-Object System.Collections.ArrayList; $pa = New-Object System.Collections.ArrayList
        for ($j = 1; $j -le 4; $j++) {
            $sid = '{0}-{1}' -f $DOM, (2000 + $rnd.Next(1, 5)); $cam = 'C:\Users\u{0}' -f $rnd.Next(1, 5)
            if ($rnd.Next(5)) { [void]$cim.Add([pscustomobject]@{ SID = $sid; LocalPath = $cam; Special = $false; Loaded = $false }) }
            if ($rnd.Next(5)) { [void]$pl.Add([pscustomobject]@{ Chave = $sid; Sid = $sid; Bak = $false; Caminho = $cam }) }
            if ($rnd.Next(7) -eq 0) { [void]$pl.Add([pscustomobject]@{ Chave = "$sid.bak"; Sid = $sid; Bak = $true; Caminho = $cam }) }
            if ($rnd.Next(5)) { [void]$pa.Add([pscustomobject]@{ Nome = (Split-Path $cam -Leaf); Caminho = $cam; Reparse = $false }) }
        }
        $plO = [pscustomobject]@{ Completo = [bool]$rnd.Next(6); Erro = $null; Entradas = @($pl) }; $paO = [pscustomobject]@{ Completo = [bool]$rnd.Next(6); Erro = $null; Raiz = $raiz; Pastas = @($pa) }
        $inv = Merge-InventarioPerfis -Cim @($cim) -ProfileList $plO -Pastas $paO -Raiz $raiz
        foreach ($c in @($cim | Select-Object -First 2)) {
            $chave = '{0}|{1}' -f $c.SID, (ConvertTo-CaminhoCanonicoPerfil $c.LocalPath)
            $it = @($inv.Itens | Where-Object { $_.Chave -eq $chave }) | Select-Object -First 1
            $esp = [bool]($it -and $it.Estado -eq 'Registrado' -and $inv.Completo)
            $obt = (Get-IntegridadeAlvoInventario -Sid $c.SID -Caminho $c.LocalPath -Cim @($cim) -ProfileList $plO -Pastas $paO -Raiz $raiz).Integro
            if ($esp -ne $obt) { $div += ('#{0} {1}: inventário={2} alvo={3}' -f $k, $chave, $esp, $obt) }
        }
    }
    if ($div.Count) { Write-Host ('      ' + (($div | Select-Object -First 3) -join ' | ')) -ForegroundColor Yellow }
    $div.Count -eq 0 }
Test-Caso -Id 'F1.8' -Tipo Contrato 'Janela declarada sem atomicidade falsa: a revalidação diz que as três fontes não têm leitura atômica e que a janela é mínima, não zero' {
    $f = (Get-AstCodigo -Caminho $ScriptPath).Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Get-IntegridadeAlvoAtual' }, $true)
    [bool]$f -and ($f.Extent.Text -match 'não há leitura\s+atômica') -and ($f.Extent.Text -match 'não zero') }
}

# =============================================================================
if (Test-Grupo 'F2') {
Write-Host ''; Write-Host '=== F2 — PRESENÇA NO AD: PROVA POSITIVA × NEGATIVA E COBERTURA DAS RÉPLICAS ===' -ForegroundColor Cyan
Test-Caso -Id 'F2.1' -Tipo Reproducao 'PDC vazio e OUTRA réplica gravável com o objeto => PRESENTE (nunca "ausência comprovada")' {
    $p = Get-PresBuscasT -Buscas @((New-BuscaT -Servidor 'dc1.empresa.exemplo'), (New-BuscaT -Servidor 'dc2.empresa.exemplo' -Objetos @(New-ObjT -Sid $SID_A)))
    ($p.Estado -eq 'Presente') -and (-not $p.ForaAD) -and ($p.Codigo -eq 'AD_PRESENTE') }
Test-Caso -Id 'F2.2' -Tipo Reproducao 'PDC sem resposta (tempo-limite) e só um RODC vazio => INDETERMINADO (RODC não prova ausência)' {
    $p = Get-PresBuscasT -Topo (New-TopoRodcT) -Buscas @((New-BuscaT -Servidor 'dc1.empresa.exemplo' -Ok $false), (New-BuscaT -Servidor 'rodc1.empresa.exemplo'))
    ($p.Estado -eq 'Indeterminado') -and (-not $p.ForaAD) -and (@($p.Esperados) -join ',') -eq 'dc1.empresa.exemplo' }
Test-Caso -Id 'F2.3' -Tipo Positivo 'TODAS as réplicas graváveis responderam vazio => AUSÊNCIA COMPROVADA, com esperados = respondentes e a justificativa' {
    $p = Get-PresBuscasT -Buscas @($DCS | ForEach-Object { New-BuscaT -Servidor $_ })
    ($p.Estado -eq 'AusenteComprovado') -and $p.ForaAD -and (@($p.Esperados).Count -eq 2) -and (@($p.Respondentes).Count -eq 2) -and (@($p.Falhas).Count -eq 0) -and [bool]"$($p.Justificativa)" }
Test-Caso -Id 'F2.4' -Tipo Reproducao 'Uma réplica gravável vazia e a outra FALHOU => INDETERMINADO, a falha registrada com o servidor' {
    $p = Get-PresBuscasT -Buscas @((New-BuscaT -Servidor 'dc1.empresa.exemplo'), (New-BuscaT -Servidor 'dc2.empresa.exemplo' -Ok $false))
    ($p.Estado -eq 'Indeterminado') -and (-not $p.ForaAD) -and ((@($p.Falhas) -join ' ') -match 'dc2\.empresa\.exemplo') }
Test-Caso -Id 'F2.5' -Tipo Regressao 'Mais réplicas graváveis que o teto de consulta => INDETERMINADO [PRESENCA_COBERTURA_LIMITE] (nunca prova parcial)' {
    $topo = New-TopoT -Dcs @('dc1.empresa.exemplo', 'dc2.empresa.exemplo', 'dc3.empresa.exemplo')
    $p = Get-PresBuscasT -Topo $topo -Max 2 -Buscas @((New-BuscaT -Servidor 'dc1.empresa.exemplo'), (New-BuscaT -Servidor 'dc2.empresa.exemplo'))
    ($p.Estado -eq 'Indeterminado') -and (-not $p.ForaAD) -and ($p.Codigo -eq 'PRESENCA_COBERTURA_LIMITE') }
Test-Caso -Id 'F2.6' -Tipo Regressao 'Floresta com mais de um domínio e SID achado em sIDHistory => nunca "fora do AD" (bloqueados)' {
    $m = Get-PresBuscasT -Topo (New-TopoT -Dominios 2) -Buscas @($DCS | ForEach-Object { New-BuscaT -Servidor $_ })
    $h = Get-PresBuscasT -Buscas @((New-BuscaT -Servidor 'dc1.empresa.exemplo' -Objetos @(New-ObjT -Sid $SID_A -SidObjeto "$DOM-9999" -Historico @($SID_A))))
    (-not $m.ForaAD) -and ($m.Codigo -eq 'PRESENCA_FLORESTA_MULTIDOMINIO') -and (-not $h.ForaAD) -and ($h.Codigo -eq 'AD_SIDHISTORY') }
Test-Caso -Id 'F2.7' -Tipo Regressao 'Prova de ausência mais antiga que a idade máxima => INDETERMINADO [PRESENCA_PROVA_ANTIGA]' {
    $p = Get-PresBuscasT -Agora (100 + [double]$Script:IdadeMaximaPresencaADSeg + 1) -Buscas @($DCS | ForEach-Object { New-BuscaT -Servidor $_ })
    ($p.Estado -eq 'Indeterminado') -and (-not $p.ForaAD) -and ($p.Codigo -eq 'PRESENCA_PROVA_ANTIGA') }
Test-Caso -Id 'F2.8' -Tipo Reproducao 'FLUXO (efeito de rede simulado): PDC vazio + dc2 com o objeto => 300 dias PRESERVADO (sem ramo 270) e, com 400 dias, o privilégio é consultado (não dispensado)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $pa = New-PerfilT 'maria.EMPRESA' $SID_A 400; $pb = New-PerfilT 'joao.EMPRESA' $SID_B 300
    Set-CenarioSel -Perfis @($pa, $pb); Set-AdPorServidorT @{ 'dc1.empresa.exemplo' = 'Ausente'; 'dc2.empresa.exemplo' = 'Presente' }
    $p = Get-PlanoSelT; $ia = Get-ItemT $p $SID_A; $ib = Get-ItemT $p $SID_B
    $res = [ordered]@{
        b300 = ($ib.Estado -ne 'Autorizado') -and (-not $ib.Elegivel) -and ("$($ib.PresencaAD.Estado)" -eq 'Presente')
        a400 = ($ia.Estado -eq 'Autorizado') -and ("$($ia.Ramo)" -eq 'Local364') -and ((Get-Chamadas "AD:Privilegio:$SID_A") -ge 1)
        replicas = ((Get-Chamadas "AD:Replica:dc2.empresa.exemplo:$SID_B") -ge 1)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0} | b={1}/{2} a={3}/{4}' -f ($f -join ', '), $ib.Estado, $ib.PresencaAD.Estado, $ia.Estado, $ia.Ramo) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'F2.9' -Tipo Positivo 'Revalidação SEM cache: no instante da remoção (ramo 270) as DUAS réplicas graváveis são consultadas de novo' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $pb = New-PerfilT 'joao.EMPRESA' $SID_B 300; Set-CenarioSel -Perfis @($pb); Set-AdPorServidorT @{ 'dc1.empresa.exemplo' = 'Ausente'; 'dc2.empresa.exemplo' = 'Ausente' }
    $alvo = Get-ItemT (Get-PlanoSelT) $SID_B
    $antes = @{ 1 = (Get-Chamadas "AD:Replica:dc1.empresa.exemplo:$SID_B"); 2 = (Get-Chamadas "AD:Replica:dc2.empresa.exemplo:$SID_B") }
    $r = Invoke-ExecutorT $alvo
    ($alvo.Estado -eq 'Autorizado') -and ($r.Ok -eq $true) -and ((Get-Chamadas "AD:Replica:dc1.empresa.exemplo:$SID_B") -gt $antes[1]) -and ((Get-Chamadas "AD:Replica:dc2.empresa.exemplo:$SID_B") -gt $antes[2]) }
Test-Caso -Id 'F2.10' -Tipo Contrato 'Regra confirmada com tempo EXATO (UTC): 363,999 dias não é 364; 364 é ramo 364 com AD desconhecido; 269,999 dias nunca é 270; 270 só com ausência comprovada' {
    if (-not $Script:Tem79) { return $false }
    $erro = New-PresT 'Erro'; $aus = New-PresT 'AusenteComprovado'
    $d = [ordered]@{
        d363 = (Get-DecT (New-EvT -Dias 363.999 -Pres $erro)); d364 = (Get-DecT (New-EvT -Dias 364 -Pres $erro))
        d269 = (Get-DecT (New-EvT -Dias 269.999 -Pres $aus)); d270a = (Get-DecT (New-EvT -Dias 270 -Pres $aus)); d270e = (Get-DecT (New-EvT -Dias 270 -Pres $erro))
    }
    ($d.d363.Estado -ne 'Autorizado') -and ($d.d364.Estado -eq 'Autorizado') -and ("$($d.d364.Ramo)" -eq 'Local364') -and ($d.d269.Estado -ne 'Autorizado') -and
    ($d.d270a.Estado -eq 'Autorizado') -and ("$($d.d270a.Ramo)" -eq 'Local270ForaAD') -and ($d.d270e.Estado -ne 'Autorizado') }
}

# =============================================================================
if (Test-Grupo 'F3') {
Write-Host ''; Write-Host '=== F3 — RESULTADO TIPADO POR ALVO E ETAPA; EFEITO PARCIAL ===' -ForegroundColor Cyan
Test-Caso -Id 'F3.1' -Tipo Reproducao 'Um REMOVIDO + um ABORTADO na revalidação => módulo PARCIAL com efeito PARCIAL e quantidades exatas (1/1) no módulo, no console e no HTML' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    # o processo surge só depois da avaliação (Get-MapaProcessosPorSid, da avaliação, continua sem processos)
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) Add-Chamada "Processos:$Sid"; $l = @(if ($Sid -eq $SID_L) { [pscustomobject]@{ Nome = 'agente.exe'; ProcessId = 999 } }); [pscustomobject]@{ Confiavel = $true; Processos = $l; Erro = $null } }
    $null = Invoke-SelecaoT @('C', 'EXCLUIR 2')
    $ia = Get-ItemExecT $SID_A; $il = Get-ItemExecT $SID_L
    $m = $Script:ModulosDetalhe[$Script:NomeModuloSelecaoSemBackup]
    $txt = (@(Get-LinhasRelatorioFinal -Snapshot (New-SnapshotExecucao)) | ForEach-Object { $_.Texto }) -join "`n"
    $html = ConvertTo-RelatorioHtml -Snapshot (New-SnapshotExecucao)
    $esp = 'PARCIAL: 1 efeito(s) confirmado(s), 1 não realizado(s)'
    $res = [ordered]@{
        alvos = ("$($ia.Acao)" -eq 'Removido') -and ("$($il.Acao)" -eq 'Abortado na revalidação')
        modulo = $m -and ("$($m.Status)" -eq 'PARCIAL') -and ("$($m.Efeito)" -eq 'Parcial') -and ([int]$m.EfeitosConfirmados -eq 1) -and ([int]$m.EfeitosNaoRealizados -eq 1)
        console = $txt.Contains($esp); html = $html.Contains((ConvertTo-TextoHtml $esp))
        mut = ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_L") -eq 0)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0} | A={1} L={2} mod={3}/{4}' -f ($f -join ', '), $ia.Acao, $il.Acao, $m.Status, $m.Efeito) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'F3.2' -Tipo Reproducao 'Exceção ANTES da revalidação => revalidação NÃO registrada como aprovada (NaoIniciada) e o erro na etapa exata (Preparacao); zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $null = New-AlvoF1T
    Set-Mock 'Write-Titulo' { param([string]$Texto) if ("$Texto" -like 'EXCLUSÃO:*') { throw 'falha simulada antes da revalidação (teste)' } }
    $null = Invoke-SelecaoT @('C', 'EXCLUIR 1')
    $i = Get-ItemExecT $SID_A
    $ok = $i -and ("$($i.Acao)" -eq 'Erro (etapa Preparacao)') -and ("$($i.Revalidacao)" -eq 'NaoIniciada') -and ((Get-EtapaT $i 'Efeito') -eq 'NaoIniciada') -and ((Get-Mut) -eq 0)
    if (-not $ok) { Write-Host ('      acao={0} rev={1}' -f $i.Acao, $i.Revalidacao) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'F3.3' -Tipo Reproducao 'Exceção DENTRO da revalidação => etapa Revalidacao = Erro (nunca Aprovada); efeito não iniciado; zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $null = New-AlvoF1T
    Set-Mock 'Invoke-RevalidacaoImediata' { throw 'falha simulada na revalidação (teste)' }
    $null = Invoke-SelecaoT @('C', 'EXCLUIR 1')
    $i = Get-ItemExecT $SID_A
    $ok = $i -and ("$($i.Acao)" -eq 'Erro (etapa Revalidacao)') -and ("$($i.Revalidacao)" -eq 'Erro') -and ((Get-EtapaT $i 'Efeito') -eq 'NaoIniciada') -and ((Get-Mut) -eq 0)
    if (-not $ok) { Write-Host ('      acao={0} rev={1}' -f $i.Acao, $i.Revalidacao) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'F3.4' -Tipo Positivo 'Exceção DEPOIS da revalidação aprovada (mecanismo e fallback falham) => Revalidacao continua APROVADA; Efeito = Erro; ação "Erro (etapa Efeito)"' {
    if (-not $Script:Tem79) { return $false }
    $null = New-AlvoF1T
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) throw 'mecanismo oficial falhou (teste)' }
    Set-Mock 'Remove-UserProfileFallbackSafely' { param($CaminhoPerfil, $SidEsperado, [switch]$VinculoPreValidado, $Tipo) throw 'fallback interrompido (teste)' }
    $null = Invoke-SelecaoT @('C', 'EXCLUIR 1')
    $i = Get-ItemExecT $SID_A
    $ok = $i -and ("$($i.Acao)" -eq 'Erro (etapa Efeito)') -and ("$($i.Revalidacao)" -eq 'Aprovada') -and ((Get-EtapaT $i 'Efeito') -eq 'Erro') -and ((Get-EtapaT $i 'PosCondicao') -eq 'NaoIniciada')
    if (-not $ok) { Write-Host ('      acao={0} rev={1} efeito={2}' -f $i.Acao, $i.Revalidacao, (Get-EtapaT $i 'Efeito')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'F3.5' -Tipo Contrato 'Executor SEM resultado tipado (assinatura antiga): nada é inferido de contadores — revalidação "NaoRegistrada" e, sem pós-condição, "Falha (pós-condição não confirmada)"' {
    if (-not $Script:Tem79 -or -not (Test-FuncaoExiste 'Get-DesfechoAlvoExclusao')) { return $false }
    $null = New-AlvoF1T
    Set-Mock 'Remove-UserProfileControlled' { param($Usuario, $Dias, $Politica, $Decisao) Add-Chamada 'ExecutorLegado'; $true }
    $null = Invoke-SelecaoT @('C', 'EXCLUIR 1')
    $i = Get-ItemExecT $SID_A
    ((Get-Chamadas 'ExecutorLegado') -eq 1) -and ("$($i.Revalidacao)" -eq 'NaoRegistrada') -and ("$($i.Acao)" -eq 'Falha (pós-condição não confirmada)') -and ($null -eq $i.ResultadoExecucao) }
Test-Caso -Id 'F3.6' -Tipo Contrato 'O executor devolve [bool] (nunca o DTO): $true no sucesso, $false no aborto; o resultado tipado vem pela hashtable -Resultado' {
    if (-not $Script:Tem79) { return $false }
    $a1 = New-AlvoF1T   # (Reset-Cenario dentro: os dublês dos casos anteriores saem antes de conferir a assinatura)
    if (-not (Test-ParamT 'Remove-UserProfileControlled' 'Resultado')) { return $false }
    $r1 = Invoke-ExecutorT $a1
    $a2 = New-AlvoF1T; $Script:PLExtraT = @([pscustomobject]@{ Chave = "$SID_A.bak"; Sid = $SID_A; Bak = $true; Caminho = $Script:PerfilA.LocalPath }); $r2 = Invoke-ExecutorT $a2
    $ok = ($r1.Ok -is [bool]) -and ($r1.Ok -eq $true) -and ($r2.Ok -is [bool]) -and ($r2.Ok -eq $false) -and ("$($r1.Res.Etapas.PosCondicao.Estado)" -eq 'Confirmada') -and ("$($r1.Res.Acao)" -eq 'Removido') -and ("$($r2.Res.Acao)" -eq 'Abortado')
    if (-not $ok) { Write-Host ('      r1: {0} ({1}) pós={2} ação={3} | r2: {4} ({5}) ação={6}' -f $r1.Ok, $(if ($null -ne $r1.Ok) { $r1.Ok.GetType().Name }), $r1.Res.Etapas.PosCondicao.Estado, $r1.Res.Acao, $r2.Ok, $(if ($null -ne $r2.Ok) { $r2.Ok.GetType().Name }), $r2.Res.Acao) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'F3.7' -Tipo Contrato 'Conclusão × efeito no módulo: CONCLUÍDO/Completa/Confirmado, PARCIAL/Parcial/Parcial, FALHOU/Falha/Nenhum; o console nunca diz "NÃO realizado" de um efeito parcial confirmado' {
    if (-not (Test-ParamT 'Set-StatusModulo' 'Efeito')) { return $false }
    Reset-Cenario
    Set-StatusModulo -Nome 'MOD-C' -Status 'CONCLUÍDO' -Realizado $true -Efeito 'Confirmado' -EfeitosConfirmados 2 -EfeitosNaoRealizados 0
    Set-StatusModulo -Nome 'MOD-P' -Status 'PARCIAL' -Efeito 'Parcial' -EfeitosConfirmados 2 -EfeitosNaoRealizados 1
    Set-StatusModulo -Nome 'MOD-F' -Status 'FALHOU' -Efeito 'Nenhum' -EfeitosConfirmados 0 -EfeitosNaoRealizados 3
    $d = $Script:ModulosDetalhe
    $txt = @(Get-LinhasRelatorioFinal -Snapshot (New-SnapshotExecucao)) | ForEach-Object { $_.Texto }
    $lp = @($txt | Where-Object { $_ -match '^MOD-P' }) -join ''
    $ok = ("$($d['MOD-C'].Conclusao)" -eq 'Completa') -and ("$($d['MOD-P'].Conclusao)" -eq 'Parcial') -and ("$($d['MOD-F'].Conclusao)" -eq 'Falha') -and
          ($lp -match 'PARCIAL: 2 efeito\(s\) confirmado\(s\), 1 não realizado\(s\)') -and ($lp -cnotmatch 'NÃO realizado') -and ($d['MOD-C'].Realizado -eq $true)
    if (-not $ok) { Write-Host ('      conclusões: {0}/{1}/{2} | linha P: {3}' -f $d['MOD-C'].Conclusao, $d['MOD-P'].Conclusao, $d['MOD-F'].Conclusao, $lp) -ForegroundColor Yellow }
    $ok }
}

# =============================================================================
if (Test-Grupo 'F4') {
Write-Host ''; Write-Host '=== F4 — PARSER ÚNICO DA SELEÇÃO: TRYPARSE, LIMITES, SELEÇÃO PRESERVADA ===' -ForegroundColor Cyan
function Invoke-SemExcecaoT { param([scriptblock]$B) try { return [pscustomobject]@{ Ok = $true; Valor = (& $B); Erro = $null } } catch { return [pscustomobject]@{ Ok = $false; Valor = $null; Erro = $_.Exception.Message } } }
Test-Caso -Id 'F4.1' -Tipo Reproducao 'Número enorme ("99999999999999999999") na seleção sem backup e na manual: nenhuma exceção, nada marcado' {
    $a = Invoke-SemExcecaoT { @(Expand-ComandoSelecao -Texto '99999999999999999999' -Max 10) }
    $b = Invoke-SemExcecaoT { @(Expand-ComandoSelecao -Texto '1,2147483648' -Max 10) }
    $c = Invoke-SemExcecaoT { @(Expand-Selecao -Texto '99999999999999999999' -Max 10) }
    if (-not ($a.Ok -and $b.Ok -and $c.Ok)) { Write-Host ('      exceção: {0}' -f (@($a.Erro, $b.Erro, $c.Erro) | Where-Object { $_ }) -join ' | ') -ForegroundColor Yellow }
    $a.Ok -and $b.Ok -and $c.Ok -and (@($a.Valor).Count -eq 0) -and ((@($b.Valor) -join ',') -eq '1') -and (@($c.Valor).Count -eq 0) }
Test-Caso -Id 'F4.2' -Tipo Reproducao 'Intervalo enorme ("1-50000000", lista de 5): trabalho LIMITADO ao universo (intersecção antes de expandir) — rápido e no máximo 5 números' {
    # 50 milhões: a 7.9.0 percorria a faixa inteira (laço até o fim digitado); com 5 milhões o laço ainda cabia no limite e o caso não reproduzia
    $sw = [Diagnostics.Stopwatch]::StartNew(); $r = Invoke-SemExcecaoT { @(Expand-ComandoSelecao -Texto '1-50000000' -Max 5) }; $sw.Stop()
    $sw2 = [Diagnostics.Stopwatch]::StartNew(); $r2 = Invoke-SemExcecaoT { @(Expand-Selecao -Texto '3-900000000000' -Max 5) }; $sw2.Stop()
    if ($Detalhado -or $sw.ElapsedMilliseconds -ge 1500) { Write-Host ('      {0} ms / {1} ms' -f $sw.ElapsedMilliseconds, $sw2.ElapsedMilliseconds) -ForegroundColor Yellow }
    $r.Ok -and $r2.Ok -and (($r.Valor -join ',') -eq '1,2,3,4,5') -and (($r2.Valor -join ',') -eq '3,4,5') -and ($sw.ElapsedMilliseconds -lt 1500) -and ($sw2.ElapsedMilliseconds -lt 1500) }
Test-Caso -Id 'F4.3' -Tipo Reproducao 'Seletor: "D 99999999999999999999", número e faixa enormes => mensagem, SEM exceção; seleção e página mantidas (a pré-seleção continua igual)' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $p = Get-PlanoSelT
    $pre = @($p.Itens | Where-Object { $_.PreSelecionado } | ForEach-Object { $_.Chave } | Sort-Object) -join '|'
    Set-RespostasT @('D 99999999999999999999', '99999999999999999999', '1000-2147483648999', 'X'); Set-OperadorT
    $r = $null; $erro = $null
    try { $r = & { Show-SeletorSemBackup -Plano $p -Habilitada $true } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $sel = if ($r) { @(Get-ItensSelecionados -Modelo $r.Modelo | ForEach-Object { $_.Chave } | Sort-Object) -join '|' } else { '' }
    $msgD = @(Find-SegmentoTela -Linhas $Script:TelaT -Padrao 'não existe \(1').Count; $msgN = @(Find-SegmentoTela -Linhas $Script:TelaT -Padrao 'Entrada não aplicada|fora da lista').Count
    $ok = (-not $erro) -and $r -and ($r.Acao -eq 'Cancelar') -and ($sel -eq $pre) -and ($r.Modelo.Pagina -eq 0) -and ($msgD -ge 1) -and ($msgN -ge 1) -and ((Get-Mut) -eq 0)
    if (-not $ok) { Write-Host ('      erro={0} sel={1} pre={2} msgD={3} msgN={4}' -f $erro, $sel, $pre, $msgD, $msgN) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'F4.4' -Tipo Regressao 'Limites do parser: mais de 256 caracteres ou de 64 partes => recusado com mensagem; vazio => "nada digitado"' {
    if (-not (Test-FuncaoExiste 'ConvertFrom-TextoSelecao')) { return $false }
    $longo = ConvertFrom-TextoSelecao -Texto ('1,' * 130) -Max 10
    $partes = ConvertFrom-TextoSelecao -Texto ((1..65 | ForEach-Object { '1' }) -join ',') -Max 10
    $vazio = ConvertFrom-TextoSelecao -Texto '   ' -Max 10
    (-not $longo.Valido) -and ($longo.Mensagem -match 'longa demais') -and (@($longo.Numeros).Count -eq 0) -and
    (-not $partes.Valido) -and ($partes.Mensagem -match 'partes demais') -and (-not $vazio.Valido) -and ($vazio.Mensagem -eq 'nada digitado') }
Test-Caso -Id 'F4.5' -Tipo Contrato 'Semântica documentada: lista, espaços, invertida (aceita ou recusada), repetidos, recorte, faixa fora, parte inválida com e sem tudo-ou-nada' {
    if (-not (Test-FuncaoExiste 'ConvertFrom-TextoSelecao')) { return $false }
    $c = { param($Entrada, [switch]$I, [switch]$T) $r = ConvertFrom-TextoSelecao -Texto $Entrada -Max 5 -AceitarInvertida:$I -TudoOuNada:$T; '{0}|{1}' -f $r.Valido, (@($r.Numeros) -join ',') }
    $esp = [ordered]@{
        a = @((& $c '1,3-4'), 'True|1,3,4'); b = @((& $c ' 2 , 5 '), 'True|2,5'); c = @((& $c '4-2' -I), 'True|2,3,4'); d = @((& $c '4-2'), 'False|')
        e = @((& $c '1,1,2'), 'True|1,2'); f = @((& $c '3-9'), 'True|3,4,5'); g = @((& $c '7-9'), 'False|'); h = @((& $c 'a,2'), 'True|2'); i = @((& $c 'a,2' -T), 'False|')
        j = @((& $c '2 - 4'), 'True|2,3,4'); k = @((& $c '0,6'), 'False|')
    }
    $f = @($esp.Keys | Where-Object { $esp[$_][0] -ne $esp[$_][1] })
    if ($f.Count) { Write-Host ('      ' + (($f | ForEach-Object { '{0}: {1} (esperado {2})' -f $_, $esp[$_][0], $esp[$_][1] }) -join ' | ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'F4.6' -Tipo Contrato 'Um parser só: Expand-Selecao e Expand-ComandoSelecao delegam a ConvertFrom-TextoSelecao (nenhuma conversão [int] própria)' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $ok = $true
    foreach ($n in 'Expand-Selecao', 'Expand-ComandoSelecao') {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        $corpo = if ($f -and $f.Body.EndBlock) { @($f.Body.EndBlock.Statements | ForEach-Object { $_.Extent.Text }) -join "`n" } else { '' }   # sem o bloco param ([int]$Max é contrato)
        if (-not $f -or $corpo -notmatch 'ConvertFrom-TextoSelecao' -or $corpo -match '\[int\]') { $ok = $false } }
    $ok }
}

# =============================================================================
if (Test-Grupo 'F5') {
Write-Host ''; Write-Host '=== F5 — BENCHMARK: TRAVAS ANTES DE MEDIR E MEDIÇÕES DO CÓDIGO ENTREGUE ===' -ForegroundColor Cyan
$Script:FerramentaMedidaT = Join-Path $Script:RaizPacoteT 'Tools\Measure-Desempenho.ps1'
$Script:MotorT = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $PSHOME 'powershell.exe' }
function Invoke-MedidaT { param([string[]]$Argumentos, [string]$Arquivo)
    $enc = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
        $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Script:FerramentaMedidaT, '-ScriptPath', $ScriptPath) + @($Argumentos)
        if ($Arquivo) { $a += @('-ArquivoResultado', $Arquivo) }
        $saida = @(& $Script:MotorT @a 2>&1 | ForEach-Object { "$_" })
        return [pscustomobject]@{ Codigo = $LASTEXITCODE; Saida = ($saida -join "`n") }
    } finally { [Console]::OutputEncoding = $enc } }
function Get-IdentidadeModuloT {
    # mesma identidade da ferramenta: SHA-256 do texto normalizado de cada arquivo (fonte) ou do CORPO de cada região (pacote)
    # 7.11.0 (QA da 7.10.1, Q7) — no pacote o hash é RECALCULADO do corpo da região (antes era lido do "sha256=" do cabeçalho:
    # corpo alterado com o cabeçalho preservado passava); mesma regra de Tools\Measure-Desempenho.ps1
    $dir = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows'; $priv = Join-Path $dir 'Privado'; $h = [ordered]@{}
    $norm = { param([string]$t) if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }; (($t -replace "`r`n", "`n" -replace "`r", "`n").TrimEnd("`n", ' ', "`t")) -replace "`n", "`r`n" }
    if ([IO.Directory]::Exists($priv)) {
        foreach ($f in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $priv -Filter '*.ps1' | Sort-Object Name)) { $h[$f.Name] = Get-Sha256BytesT ([Text.Encoding]::UTF8.GetBytes((& $norm ([IO.File]::ReadAllText($f.FullName))))) }
    } else {
        $atual = $null; $buf = $null
        foreach ($l in @(((& $norm ([IO.File]::ReadAllText((Join-Path $dir 'ManutencaoWindows.psm1')))) -replace "`r`n", "`n") -split "`n")) {
            if (-not $atual -and $l -match '^#region (\S+\.ps1) sha256=[0-9A-F]{64}$') { $atual = $Matches[1]; $buf = New-Object System.Collections.ArrayList; continue }
            if ($atual -and $l -eq ('#endregion {0}' -f $atual)) { $h[$atual] = Get-Sha256BytesT ([Text.Encoding]::UTF8.GetBytes((& $norm (@($buf) -join "`n")))); $atual = $null; continue }
            if ($atual) { [void]$buf.Add($l) } }
    }
    return $h }
Test-Caso -Id 'F5.1' -Tipo Positivo 'Fixtura válida (relógio coerente, privilégio verificável, duas réplicas): os QUATRO cenários passam nas travas (código 0) e o resultado registra código e ambiente' {
    if (-not [IO.File]::Exists($Script:FerramentaMedidaT)) { return $false }
    $arq = Join-Path $Script:H.TmpBase ('medida-ok-{0}.json' -f [guid]::NewGuid().ToString('N').Substring(0, 6))
    $r = Invoke-MedidaT -Argumentos @('-Quantidades', '10', '-SomenteInvariantes') -Arquivo $arq
    $j = if ([IO.File]::Exists($arq)) { [IO.File]::ReadAllText($arq) | ConvertFrom-Json } else { $null }
    $ok = ($r.Codigo -eq 0) -and $j -and (@($j.Resultados).Count -eq 4) -and (@($j.Resultados | Where-Object { $_.Invariantes.Aprovado -ne $true }).Count -eq 0) -and ($j.CodigoMedido.CodigoSha256 -match '^[0-9A-F]{64}$') -and $j.Ambiente.Processadores
    if (-not $ok) { Write-Host ('      código {0}: {1}' -f $r.Codigo, ($r.Saida -split "`n" | Select-Object -Last 3) -join ' / ') -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'F5.2' -Tipo Reproducao 'Fixturas DEFEITUOSAS da 7.9.0 (relógio de parede incoerente; leitura de grupos sem objectSid) => medição INTERROMPIDA antes do cronômetro (código 3) e NENHUM tempo publicado' {
    if (-not [IO.File]::Exists($Script:FerramentaMedidaT)) { return $false }
    $ok = $true
    foreach ($d in 'RelogioIncoerente', 'PrivilegioIndeterminado') {
        $arq = Join-Path $Script:H.TmpBase ('medida-{0}.json' -f $d)
        $r = Invoke-MedidaT -Argumentos @('-Quantidades', '10', '-Cenarios', 'Misto', '-Defeito', $d) -Arquivo $arq
        if ($r.Codigo -ne 3 -or [IO.File]::Exists($arq) -or $r.Saida -notmatch 'REPROVADO') { $ok = $false; Write-Host ('      {0}: código {1}, arquivo {2}' -f $d, $r.Codigo, [IO.File]::Exists($arq)) -ForegroundColor Yellow } }
    $ok }
Test-Caso -Id 'F5.3' -Tipo Contrato 'Medições publicadas (Tests\Medidas): "depois" = o MÓDULO entregue (mesmos SHA-256 por arquivo), "antes" = código da 7.9.0; 4 cenários x 10/100/600/1000, travas aprovadas, repetições, mediana e dispersão, nos dois motores' {
    $dirM = Join-Path $raizTestes 'Medidas'; $idAtual = Get-IdentidadeModuloT; $ruim = @()
    foreach ($m in 'ps7', 'ps51') {
        foreach ($tipo in 'depois', 'antes') {
            # 7.10.1 — o "depois" é a medição do módulo DESTE pacote (medidas-v<versão do pacote>-depois); a identidade por arquivo continua exigida
            $arq = Join-Path $dirM $(if ($tipo -eq 'depois') { 'medidas-v{0}-depois-{1}.json' -f $Script:Versao, $m } else { 'medidas-v7.9.0-antes-{0}.json' -f $m })
            if (-not [IO.File]::Exists($arq)) { $ruim += "$tipo/$m ausente"; continue }
            $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json
            $res = @($j.Resultados)
            $comb = @($res | ForEach-Object { '{0}/{1}' -f $_.Cenario, $_.Alvos } | Sort-Object -Unique)
            if ($comb.Count -ne 16 -or @($res | Where-Object { $_.Invariantes.Aprovado -ne $true }).Count -or $j.SomenteInvariantes -or [int]$j.Repeticoes -lt 5 -or [int]$j.RepeticoesFluxo -lt 3) { $ruim += "$tipo/$m incompleto ($($comb.Count) combinações)" }
            $med = @($res | ForEach-Object { foreach ($k in 'Inventario', 'Avaliacao', 'Modelo', 'Tela', 'Redesenho', 'Relatorio', 'Fluxo') { if ($_.PSObject.Properties[$k]) { $_.$k } } })
            if (@($med | Where-Object { $null -eq $_.MedianaMs -or $null -eq $_.DesvioMs -or [int]$_.Execucoes -lt 3 }).Count) { $ruim += "$tipo/$m sem mediana/dispersão" }
            $motorOk = if ($m -eq 'ps7') { "$($j.Ambiente.Edicao)" -eq 'Core' } else { "$($j.Ambiente.Edicao)" -eq 'Desktop' }
            if (-not $motorOk) { $ruim += "$tipo/$m motor $($j.Ambiente.Edicao)" }
            if ($tipo -eq 'antes' -and ("$($j.CodigoMedido.CodigoSha256)" -ne $Script:CodigoV790T -or "$($j.CodigoMedido.Versao)" -ne '7.9.0')) { $ruim += "antes/$m não é o código da 7.9.0" }
            if ($tipo -eq 'depois') {
                $rec = $j.CodigoMedido.ArquivosModulo
                if (-not $rec) { $ruim += "depois/$m sem a identidade do módulo (medição anterior à ferramenta final)"; continue }
                $dif = @(@($idAtual.Keys) | Where-Object { -not $rec.PSObject.Properties[$_] -or "$($rec.$_)" -ne $idAtual[$_] })
                $extra = @(@($rec.PSObject.Properties.Name) | Where-Object { -not $idAtual.Contains($_) })
                if ("$($j.CodigoMedido.Versao)" -ne $Script:Versao -or $dif.Count -or $extra.Count) { $ruim += ('depois/{0}: módulo medido difere do entregue ({1})' -f $m, (@($dif + $extra) -join ',')) }
            }
        }
    }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'F5.4' -Tipo Contrato 'As medições INVÁLIDAS da 7.9.0 (cenário bloqueado, Elegiveis=0) estão separadas e declaradas como tal; nenhum ganho antigo é reaproveitado' {
    $dirI = Join-Path $raizTestes 'Medidas\v7.9.0-invalidas'; $leia = Join-Path $dirI 'LEIA-ME.md'
    $arqs = @(if ([IO.Directory]::Exists($dirI)) { Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $dirI -Filter '*.json' })
    $soltas = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath (Join-Path $raizTestes 'Medidas') -Filter 'medidas-v7.9.0-*.json' | Where-Object { $_.Name -notmatch '^medidas-v7\.9\.0-antes-ps(7|51)\.json$' })
    [IO.File]::Exists($leia) -and ($arqs.Count -ge 1) -and ($soltas.Count -eq 0) -and ([IO.File]::ReadAllText($leia) -match 'INVÁLID') }
}

# =============================================================================
if (Test-Grupo 'F6') {
Write-Host ''; Write-Host '=== F6 — IDENTIDADES INEQUÍVOCAS E "AVALIAÇÃO DISPONÍVEL; REMOÇÃO BLOQUEADA" ===' -ForegroundColor Cyan
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
function Get-TelaF { param([string]$Nome, [int]$L = 120, [int]$A = 40, [switch]$SemAdm)
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    $pol = if (Test-FuncaoExiste 'Get-ModeloPoliticasAtual') { Get-ModeloPoliticasAtual } else { $null }
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura $L -Altura $A -Politicas $pol }
function Get-NotaT { param($Menu, [string]$N) (@($Menu.Grupos | ForEach-Object { $_.Itens }) | Where-Object { "$($_.Numero)" -eq $N } | Select-Object -First 1).Nota }
Test-Caso -Id 'F6.1' -Tipo Reproducao 'RunAs com outra conta (100/120 col.): "Conta da sessão" = identidade COMPLETA, "Conta de execução" = token, "Autoridade da sessão" = domínio de logon, "Domínio da máquina" = ingresso' {
    $ok = $true
    foreach ($w in 100, 120) {
        $ls = @((Get-TelaF 'ExecucaoOutraConta' $w 40).Linhas)
        $r = [ordered]@{
            sessao = (Test-CampoTela $ls 'Conta da sessão:' 'EMPRESA\maria'); execucao = (Test-CampoTela $ls 'Conta de execução:' 'EMPRESA\suporte.admin')
            autoridade = (Test-CampoTela $ls 'Autoridade da sessão:' 'EMPRESA'); maquina = (Test-CampoTela $ls 'Domínio da máquina:' 'empresa.exemplo')
            semAmbiguo = -not (Test-CampoTela $ls 'Conta da sessão:' 'EMPRESA')
        }
        $f = @($r.Keys | Where-Object { -not $r[$_] }); if ($f.Count) { $ok = $false; Write-Host ('      {0} col.: {1}' -f $w, ($f -join ', ')) -ForegroundColor Yellow } }
    $ok }
Test-Caso -Id 'F6.2' -Tipo Regressao 'Nada inferido: WTS com erro => autoridade "Não identificado" (USERDOMAIN do ambiente NÃO aparece); sessão sem domínio => "não informada pela sessão" (nunca o DNS da máquina)' {
    $velho = $env:USERDOMAIN
    try {
        $env:USERDOMAIN = 'AMBIENTEFALSO'
        $tok = [pscustomobject]@{ Conta = 'EMPRESA\maria'; Sid = 'S-1-5-21-1-1-1-2001'; EhSistema = $false; Representacao = $false; Erro = $null }
        $wE = [pscustomobject]@{ SessionId = 2; Usuario = $null; Dominio = $null; Estacao = $null; EstadoConexao = $null; Protocolo = $null; Erro = 'WTSQuerySessionInformation: erro 5' }
        $wS = [pscustomobject]@{ SessionId = 2; Usuario = 'maria'; Dominio = ''; Estacao = 'Console'; EstadoConexao = 0; Protocolo = 0; Erro = $null }
        $amb = [pscustomobject]@{ Computador = 'PC-EXEMPLO'; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'; IngressoVerificado = $true; EntraJoined = $false }
        $cE = @(Get-ModeloContextoIdentidade -Identidade (ConvertTo-IdentidadeSessao -SessionId 2 -Wts $wE -Token $tok) -Ambiente $amb)
        $cS = @(Get-ModeloContextoIdentidade -Identidade (ConvertTo-IdentidadeSessao -SessionId 2 -Wts $wS -Token $tok) -Ambiente $amb)
        $aE = @($cE | Where-Object Chave -eq 'Autoridade')[0]; $aS = @($cS | Where-Object Chave -eq 'Autoridade')[0]
        ($aE.Rotulo -ceq 'Autoridade da sessão:') -and ($aE.Valor -ceq 'Não identificado') -and (@($cE | Where-Object { "$($_.Valor)" -match 'AMBIENTEFALSO' }).Count -eq 0) -and
        ($aS.Valor -ceq 'não informada pela sessão') -and ($aS.Valor -notmatch 'empresa\.exemplo')
    } finally { $env:USERDOMAIN = $velho } }
Test-Caso -Id 'F6.3' -Tipo Reproducao 'Opções 5 e 13 sem autorização: "[SÓ AVALIAÇÃO] Avaliação disponível; remoção bloqueada" + motivo; sem elevação: "[SEM ACESSO]"; autorizada: "[HABILITADA]" com EXCLUIR <n>' {
    $aut = [pscustomobject]@{ Local180 = $NEGA; SemBackupSelecao = $NEGA }
    $m = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false -Autorizacao365 $null -AutorizacaoManual $null -AutorizacoesPoliticas $aut -AutorizacaoSelecao $NEGA
    $s = Get-ModeloMenuTecnico -Administrador $false -PermitirUEFI $false -Simulacao $false -Autorizacao365 $null -AutorizacaoManual $null -AutorizacoesPoliticas $aut -AutorizacaoSelecao $NEGA
    $h = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false -Autorizacao365 $null -AutorizacaoManual $null -AutorizacoesPoliticas $aut -AutorizacaoSelecao $OKA
    $n5 = Get-NotaT $m '5'; $n13 = Get-NotaT $m '13'; $s5 = Get-NotaT $s '5'; $s13 = Get-NotaT $s '13'; $h13 = Get-NotaT $h '13'
    ($n5.Marcador -ceq '[SÓ AVALIAÇÃO]') -and ($n5.Texto -cmatch '^Avaliação disponível; remoção bloqueada') -and ($n13.Marcador -ceq '[SÓ AVALIAÇÃO]') -and ($n13.Texto -cmatch '^Avaliação disponível; remoção bloqueada · ') -and
    ($n13.Texto -match 'trava') -and ($n13.TextoMinimo -cmatch '^Remoção bloqueada') -and ($s5.Marcador -ceq '[SEM ACESSO]') -and ($s13.Marcador -ceq '[SEM ACESSO]') -and ($s13.Texto -match 'administrador') -and
    ($h13.Marcador -ceq '[HABILITADA]') -and ($h13.Texto -match 'EXCLUIR <n>') -and ($h13.Texto -match 'SEM BACKUP') -or
    $(Write-Host ('      n5: {0} {1} | n13: {2} {3} / mín {4} | s13: {5} {6} | h13: {7} {8}' -f $n5.Marcador, $n5.Texto, $n13.Marcador, $n13.Texto, $n13.TextoMinimo, $s13.Marcador, $s13.Texto, $h13.Marcador, $h13.Texto) -ForegroundColor Yellow; $false) }
Test-Caso -Id 'F6.4' -Tipo Positivo 'A opção "só avaliação" ABRE e avalia: sem autorização a seleção mostra o plano (itens avaliados), não pede EXCLUIR e não remove nada (7.3.4+: sem chave de consentimento, a falta de autorização vem da trava destrutiva da execução)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT
    $pa = New-PerfilT 'maria.EMPRESA' $SID_A 400; Set-CenarioSel -Perfis @($pa)
    if ($Script:Desde734) { $Script:Estado.DestrutivoBloqueado = $true }   # 7.3.4 — a seleção não depende mais de chave
    try { $null = Invoke-SelecaoT @('X') } finally { $Script:Estado.DestrutivoBloqueado = $false }
    $p = if ($Script:Estado.SelecaoSemBackup) { $Script:Estado.SelecaoSemBackup.Plano } else { $null }
    $p -and (@($p.Itens).Count -ge 1) -and (-not $p.Autorizada) -and ((Get-Mut) -eq 0) -and ((Get-Chamadas 'Pergunta:*EXCLUIR*') -eq 0) }
Test-Caso -Id 'F6.5' -Tipo Contrato 'Detalhes (opção 7): a nota completa da 13 ("[SÓ AVALIAÇÃO] Avaliação disponível; remoção bloqueada · motivos") e os rótulos "Conta da sessão"/"Conta de execução" (7.3.4+: com a trava destrutiva da execução)' {
    $null = Get-TelaF 'ExecucaoOutraConta' 120 40
    if ($Script:Desde734) { $Script:Estado.DestrutivoBloqueado = $true }   # 7.3.4 — sem chave a 13 nasce habilitada: a nota "só avaliação" vem da trava da execução
    $menu = Get-ModeloMenuAtual; $n13 = Get-NotaT $menu '13'; $Script:Estado.DestrutivoBloqueado = $false
    $d = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $d -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $null -SolicitacaoUEFI $null -LogCompleto $Script:FixturaLog -Largura 120 `
                       -Identidade $Script:Estado.Identidade -Contexto (Get-ModeloCabecalhoAtual).Contexto -Menu $menu
    (Test-CampoTela $d 'Opção 13' ('[SÓ AVALIAÇÃO] ' + $n13.Texto)) -and (@(Find-SegmentoTela -Linhas $d -Padrao '^Conta da sessão').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $d -Padrao '^Conta de execução').Count -ge 1) }
}

# =============================================================================
if (Test-Grupo 'P') {
Write-Host ''; Write-Host '=== P — PAINEL PRINCIPAL ===' -ForegroundColor Cyan
if (-not $Script:FxT) { $Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f } }
if (-not (Test-FuncaoExiste 'Get-TelaF')) {
    function Get-TelaF { param([string]$Nome, [int]$L = 120, [int]$A = 40, [switch]$SemAdm)
        Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }
        $pol = if (Test-FuncaoExiste 'Get-ModeloPoliticasAtual') { Get-ModeloPoliticasAtual } else { $null }
        Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura $L -Altura $A -Politicas $pol } }
Test-Caso -Id 'P1' -Tipo Contrato 'Cabeçalho curto (80/100/120): título, "v<versão> · Interface técnica · <modo>", e "Windows 11 · computador · IP · privilégio"; simulação mostra "Simulação" (7.3.6+: em 80 colunas o renderizador antigo fica sem moldura — nível 4, com as duas linhas a mais do menu —: título e versão na linha 0, "PC:" na linha 1; 100 e 120 como antes; 8.0.0+: com 17, 18 e 19, o nível 6, também sem moldura)' {
    $ok = $true
    foreach ($w in 80, 100, 120) {
        # 7.3.1 — estilo do painel de referência: moldura (linhas 0–2), "PC: <computador> · ... · privilégio" na linha 3 e a versão
        # completa uma vez — à direita da linha 3 (120) ou na linha 4 (80/100)
        # 7.3.6+: com as opções 15 e 16 o menu tem duas linhas a mais e, em 80x40, o renderizador antigo sobe do nível 2 ao 4 —
        # sem moldura (moldura só nos níveis 0–3): título e versão completa na linha 0 e "PC: …" na linha 1; 100 e 120 não mudam
        # 8.0.0+: com 17, 18 e 19 o mesmo caso, em 80x40, fica no nível 6 (medido) — continua sem moldura, com o mesmo arranjo
        $semMolduraT = $Script:Desde736 -and ($w -eq 80); $linhaPcT = if ($semMolduraT) { 1 } else { 3 }; $linhasVsT = if ($semMolduraT) { @(0) } else { @(3, 4) }
        $tf = Get-TelaF 'ExecucaoOutraConta' $w 40
        $ls = @($tf.Linhas); $u1 = @(Get-TextosSegmentosUteis $ls[$linhaPcT]); $esp = 'v{0} · Interface técnica · Interativo' -f $Script:Versao
        $vs = @(Find-SegmentoTela -Linhas $ls -Texto $esp)
        if (($vs.Count -ne 1) -or ($vs[0].Linha -notin $linhasVsT) -or ($u1[0] -cne 'PC:') -or ($u1 -notcontains 'PC-EXEMPLO') -or ($u1 -notcontains 'Administrador') -or ($semMolduraT -and ("$($tf.Nivel)" -ne $(if ($Script:Desde800) { '6' } else { '4' })))) { $ok = $false; Write-Host ('      {0}: versão {1} [{2}] nível {3}' -f $w, $vs.Count, ($u1 -join '|'), $tf.Nivel) -ForegroundColor Yellow } }
    $s = @((Get-TelaF 'ModoSimulacao' 120 40).Linhas)
    $ok -and (@(Find-SegmentoTela -Linhas $s -Padrao ' · Simulação$').Count -eq 1) }
Test-Caso -Id 'P2' -Tipo Contrato 'Rodapé: geração do relatório final e destino (JSON + HTML / só JSON no Corporativo / desligado), caminho completo nos detalhes, navegador NUNCA aberto' {
    Set-Mock 'Start-Process' { Add-Chamada 'Abrir:Start-Process' }; Set-Mock 'Invoke-Item' { Add-Chamada 'Abrir:Invoke-Item' }
    $null = Get-TelaF 'ExecucaoOutraConta' 120 40
    $Script:Config.GerarRelatorioJson = $true; $Script:Config.GerarRelatorioHtml = $true
    $l1 = @((Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura 120 -Altura 40).Linhas)
    $Script:Config.GerarRelatorioJson = $false; $Script:Config.GerarRelatorioHtml = $false
    $l2 = @((Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura 120 -Altura 40).Linhas)
    $Script:Estado.ModoEfetivo = 'Corporativo'; $mc = Get-ModeloRelatorioFinalAtual; $Script:Estado.ModoEfetivo = 'Interativo'
    $Script:Config.GerarRelatorioHtml = $true
    $d = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $d -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $null -SolicitacaoUEFI $null -LogCompleto $Script:Estado.LogFile -Largura 200 -Relatorio (Get-ModeloRelatorioFinalAtual)
    $pasta = Split-Path -Parent $Script:Estado.LogFile
    $null = & { Show-TelaPrincipal } 6> $null
    (@(Find-SegmentoTela -Linhas $l1 -Padrao '^Relatório final: JSON \+ HTML ao sair · destino ').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $l2 -Texto 'Relatório final: desligado (opção 10, item 19)').Count -eq 1) -and
    $mc.Json -and (-not $mc.Html) -and (Test-TextoEmPedacos -Linhas $d -Texto $pasta) -and (@(Find-SegmentoTela -Linhas $d -Padrao 'o navegador não é aberto').Count -ge 1) -and ((Get-Chamadas 'Abrir:*') -eq 0) }
Test-Caso -Id 'P3' -Tipo Contrato '80x25 (RunAs, SYSTEM, conta local, sem elevação): cabe ou pagina (cada página cabe); opções 0–14; "Perfis SEM BACKUP — seleção" inteiro; identidade presente' {
    $ok = $true
    foreach ($n in 'ExecucaoOutraConta', 'SessaoSistema', 'ContaLocalEmMaquinaAD', 'AcessoNegado') {
        $t = Get-TelaF $n 80 25 -SemAdm:($n -eq 'AcessoNegado')
        $pags = @(if (@($t.Paginas).Count -gt 1) { @($t.Paginas) } else { , @($t.Linhas) })
        $op = @(foreach ($pg in $pags) { Get-OpcoesMenuTela -Linhas @($pg) })
        $cabe = if (@($t.Paginas).Count -gt 1) { @($pags | Where-Object { (@($_).Count + 1) -gt 25 }).Count -eq 0 } else { (@($t.Linhas).Count + 1) -le 25 }
        $ops = (@(0..14 | Where-Object { $n0 = $_; @($op | Where-Object Numero -eq $n0).Count -lt 1 }).Count -eq 0)
        $r13 = (@($op | Where-Object { $_.Numero -eq 13 -and $_.Rotulo -ceq 'Perfis SEM BACKUP — seleção' }).Count -ge 1)
        $id = (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao '^(Conta \(sessão e execução\)|Conta da sessão|Conta de execução|Sessão interativa)').Count -ge 1)
        if (-not ($cabe -and $ops -and $r13 -and $id)) { $ok = $false; Write-Host ('      {0}: cabe={1} ops={2} r13={3} id={4}' -f $n, $cabe, $ops, $r13, $id) -ForegroundColor Yellow } }
    $ok }
Test-Caso -Id 'P4' -Tipo Contrato 'ASCII: o marcador "[SÓ AVALIAÇÃO]" e o texto continuam (só os símbolos gráficos mudam: "·" -> "|", "—" -> "-")' {
    $a = ConvertTo-TextoAsciiTela '[SÓ AVALIAÇÃO] Avaliação disponível; remoção bloqueada · trava — x'
    $a -ceq '[SÓ AVALIAÇÃO] Avaliação disponível; remoção bloqueada | trava - x' }
Test-Caso -Id 'P5' -Tipo Positivo 'Configurações, item 19: liga o HTML e o JSON SÓ nesta sessão (nenhum arquivo gravado) e mostra o destino' {
    $null = Get-TelaF 'ExecucaoOutraConta' 100 40
    Set-Mock 'Set-Content' { Add-Chamada 'Gravou:Set-Content' }; Set-Mock 'Out-File' { Add-Chamada 'Gravou:Out-File' }
    # 7.3.2 — as Configurações passaram a escrever pelas linhas da tela (Write-LinhasTela); o dublê de Write-LinhasTela que
    # o cenário de execução dos grupos anteriores deixa ativo desviaria a tela para objetos ($Script:TelaT): volta o original
    Reset-Mock 'Write-LinhasTela'
    $Script:Config.GerarRelatorioJson = $false; $Script:Config.GerarRelatorioHtml = $false
    Set-RespostasT @('19', '2', '19', '1', '0'); Set-OperadorT
    $reg = @()
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso { Show-Configuracoes }) } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    ($Script:Config.GerarRelatorioHtml -eq $true) -and ($Script:Config.GerarRelatorioJson -eq $true) -and ((Get-Chamadas 'Gravou:*') -eq 0) -and
    (@(Find-RegistroConsole -Registros $reg -Padrao '\[19\] Relatório final ao sair \(JSON / HTML\)').Count -ge 1) -and (@(Find-RegistroConsole -Registros $reg -Padrao 'destino ').Count -ge 1) }
Test-Caso -Id 'P6' -Tipo Contrato 'Redesenho sem coleta: 3 desenhos da tela principal => ZERO chamadas a CIM/Registro/serviços/TPM/Secure Boot; o modelo do relatório é PURO' {
    $null = Get-TelaF 'TodosConformes' 120 40
    foreach ($c in 'Get-CimInstance', 'Get-ItemProperty', 'Get-Service', 'Get-ScheduledTask', 'Get-Tpm', 'Confirm-SecureBootUEFI') { Set-Mock $c ([scriptblock]::Create("Add-Chamada 'Coleta:$c'; throw 'coleta proibida no redesenho'")) }
    $erro = $null
    try { $null = & { for ($k = 0; $k -lt 3; $k++) { Show-TelaPrincipal } } 6> $null } catch { $erro = $_.Exception.Message }
    (-not $erro) -and ((Get-Chamadas 'Coleta:*') -eq 0) -and (@($Script:FuncoesPurasTela) -contains 'Get-ModeloRelatorioFinal') }
Test-Caso -Id 'P7' -Tipo Contrato 'Largura: todas as fixturas em 20/40/80/100/120 colunas x 25/40 linhas — nenhuma linha passa da janela (marcadores longos encolhem o recuo)' {
    $ruim = @()
    foreach ($n in @($Script:FxT.Keys)) { foreach ($w in 20, 40, 80, 100, 120) { foreach ($h in 25, 40) {
        $ls = @((Get-TelaF $n $w $h).Linhas)
        if (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count) { $ruim += "$n ${w}x$h" } } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
if (Test-Grupo 'R') {
Write-Host ''; Write-Host '=== R — RELATÓRIO FINAL (CONSOLE, JSON E HTML DO MESMO SNAPSHOT) ===' -ForegroundColor Cyan
function Invoke-RelatorioFinalT {
    $Script:CodigoT = $null
    $reg = @(Get-RegistrosConsole -ManterSilencioso { $Script:CodigoT = Write-FinalReport })
    $pasta = Split-Path $Script:Estado.LogFile -Parent
    $arqJ = Join-Path $pasta ('Manutencao_Windows_{0}.json' -f $Script:Estado.RunId); $arqH = Join-Path $pasta ('Manutencao_Windows_{0}.html' -f $Script:Estado.RunId)
    [pscustomobject]@{ Console = $reg; Texto = (($reg | ForEach-Object { $_.Texto }) -join "`n"); Codigo = $Script:CodigoT
                       Json = $(if ([IO.File]::Exists($arqJ)) { [IO.File]::ReadAllText($arqJ) | ConvertFrom-Json } else { $null }); ArqJson = $arqJ
                       Html = $(if ([IO.File]::Exists($arqH) -and -not [IO.Directory]::Exists($arqH)) { [IO.File]::ReadAllText($arqH) } else { $null }); ArqHtml = $arqH; Pasta = $pasta } }
# sessão REAL da seleção com um removido (A, 400 dias) e um abortado na revalidação (L, processo vivo), identidade RunAs
function Set-RelatorioSelT {
    New-CenarioExecT
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) Add-Chamada "Processos:$Sid"; $l = @(if ($Sid -eq $SID_L) { [pscustomobject]@{ Nome = 'agente.exe'; ProcessId = 999 } }); [pscustomobject]@{ Confiavel = $true; Processos = $l; Erro = $null } }
    $tok = [pscustomobject]@{ Conta = 'EMPRESA\suporte.admin'; Sid = "$DOM-3001"; EhSistema = $false; Representacao = $false; Erro = $null }
    $wts = [pscustomobject]@{ SessionId = 2; Usuario = 'maria'; Dominio = 'EMPRESA'; Estacao = 'Console'; EstadoConexao = 0; Protocolo = 0; Erro = $null }
    $Script:Estado.Identidade = ConvertTo-IdentidadeSessao -SessionId 2 -Wts $wts -Token $tok
    $null = Invoke-SelecaoT @('C', 'EXCLUIR 2')
    # o relatório grava só na pasta temporária: sai o dublê do Test-Path da seleção (com ele, no Windows PowerShell 5.1,
    # Get-HashArquivo devolve vazio e a publicação sairia sem SHA-256 — conferido: sem o dublê o hash é o correto)
    Reset-Mock 'Test-Path'
    $null = New-LogPastaT; $Script:Config.GerarRelatorioJson = $true; $Script:Config.GerarRelatorioHtml = $true
    $Script:Estado['InicioSeg'] = (Get-SegundosMonotonicos) - 30 }
function Get-AlvoJsonT { param($J, [string]$Sid) @(@($J.Selecao)[0].Alvos | Where-Object { $_.SID -eq $Sid })[0] }
Test-Caso -Id 'R1' -Tipo Contrato 'JSON esquema 4 (ou posterior, que só acrescenta — 7.11: esquema 5): TODOS os campos de primeiro nível da 7.9.0 continuam (mesmo nome) e só se ACRESCENTA a seção Identidade (sessão, execução, autoridade, domínio da máquina)' {
    if (-not $Script:Tem79) { return $false }
    Set-RelatorioSelT; $r = Invoke-RelatorioFinalT; $j = $r.Json
    if (-not $j) { return $false }
    $nomes = @($j.PSObject.Properties.Name); $faltam = @($Script:ChavesJson790T | Where-Object { $nomes -notcontains $_ })
    $id = $j.Identidade
    $ok = ([int]$j.Esquema -ge 4) -and ($faltam.Count -eq 0) -and ($nomes -contains 'Selecao') -and $id -and ("$($id.ContaSessao)" -ceq 'EMPRESA\maria') -and ("$($id.ContaExecucao)" -ceq 'EMPRESA\suporte.admin') -and
          ("$($id.AutoridadeSessao)" -ceq 'EMPRESA') -and ("$($id.DominioMaquina)" -ceq 'empresa.exemplo')
    if (-not $ok) { Write-Host ('      esquema={0} faltam={1} id={2}' -f $j.Esquema, ($faltam -join ','), ($id | ConvertTo-Json -Compress)) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'R2' -Tipo Reproducao 'Por alvo, etapas TIPADAS no JSON e no HTML: o removido com revalidação Aprovada/efeito Concluido/pós-condição Confirmada; o abortado com revalidação Reprovada e o motivo' {
    if (-not $Script:Tem79) { return $false }
    Set-RelatorioSelT; $r = Invoke-RelatorioFinalT; $j = $r.Json; $h = $r.Html
    if (-not $j -or -not $h) { return $false }
    $a = Get-AlvoJsonT $j $SID_A; $l = Get-AlvoJsonT $j $SID_L
    $res = [ordered]@{
        jsonA = $a.ResultadoExecucao -and ("$($a.ResultadoExecucao.Etapas.Revalidacao.Estado)" -eq 'Aprovada') -and ("$($a.ResultadoExecucao.Etapas.Efeito.Estado)" -eq 'Concluido') -and ("$($a.ResultadoExecucao.Etapas.PosCondicao.Estado)" -eq 'Confirmada')
        jsonL = $l.ResultadoExecucao -and ("$($l.ResultadoExecucao.Etapas.Revalidacao.Estado)" -eq 'Reprovada') -and (@($l.ResultadoExecucao.Etapas.Revalidacao.Motivos).Count -ge 1) -and ("$($l.ResultadoExecucao.Etapas.Efeito.Estado)" -eq 'NaoIniciada')
        html = $h.Contains('Etapas: revalidação Aprovada · backup NaoSeAplica · efeito Concluido · pós-condição Confirmada') -and $h.Contains('Etapas: revalidação Reprovada') -and $h.Contains('Motivos das etapas')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'R3' -Tipo Reproducao 'Topo e identidades no HTML: resultado/código/motivo; efeito PARCIAL com quantidades; conta da sessão, de execução, autoridade e domínio da máquina em campos SEPARADOS' {
    if (-not $Script:Tem79) { return $false }
    Set-RelatorioSelT; $r = Invoke-RelatorioFinalT; $h = $r.Html
    if (-not $h) { return $false }
    # Refino 7.3: contas aparecem uma unica vez no cabecalho; autoridade e dominio no contexto.
    $campo = { param($Rot, $Val)
        if ((Get-Command Get-PendenciasRelatorio -ErrorAction SilentlyContinue) -and $Rot -in @('Conta da sessão','Conta de execução')) {
            $cab=[regex]::Match($h,'(?s)<header\b[^>]*>.*?</header>').Value
            return $cab.Contains(('{0}: {1}</div>' -f (ConvertTo-TextoHtml $Rot),(ConvertTo-TextoHtml $Val)))
        }
        return $h.Contains(('<dt>{0}</dt><dd>{1}</dd>' -f (ConvertTo-TextoHtml $Rot), (ConvertTo-TextoHtml $Val)))
    }
    $res = [ordered]@{
        topo = $h.Contains(('Código de saída: {0}<' -f $r.Codigo)) -and $h.Contains($(if(Get-Command Get-PendenciasRelatorio -ErrorAction SilentlyContinue){'Pendências e próximos passos'}else{'O que precisa de atenção'}))
        parcial = $h.Contains((ConvertTo-TextoHtml 'PARCIAL: 1 efeito(s) confirmado(s), 1 não realizado(s)'))
        ids = (& $campo 'Conta da sessão' 'EMPRESA\maria') -and (& $campo 'Conta de execução' 'EMPRESA\suporte.admin') -and (& $campo 'Autoridade da sessão' 'EMPRESA') -and (& $campo 'Domínio da máquina' 'empresa.exemplo')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'R4' -Tipo Contrato 'Envelope de publicações: o HTML lista o JSON publicado (caminho e SHA-256), o console mostra cada publicação com o caminho COMPLETO, e o snapshot fechado NÃO é alterado pelas publicações' {
    if (-not $Script:Tem79) { return $false }
    Set-RelatorioSelT; $r = Invoke-RelatorioFinalT; $h = $r.Html
    if (-not $h -or -not $r.Json) { return $false }
    $pj = @($Script:Estado.Publicacoes | Where-Object { $_.Artefato -eq 'JSON' })[0]
    $canon = ConvertTo-TextoCanonicoSnapshot -Snapshot (Get-SnapshotFechado)
    $res = [ordered]@{
        htmlEnvelope = $h.Contains((ConvertTo-TextoHtml $r.ArqJson)) -and $h.Contains('publicado e conferido') -and $h.Contains((ConvertTo-TextoHtml $pj.Sha256))
        console = (@(Find-RegistroConsole -Registros $r.Console -Padrao ('^\s*Relatório JSON \.+: ' + [regex]::Escape($r.ArqJson) + ' — publicado e conferido \(SHA-256 [0-9A-F]{64}\)')).Count -eq 1) -and
                  (@(Find-RegistroConsole -Registros $r.Console -Padrao ('^\s*Relatório HTML \.+: ' + [regex]::Escape($r.ArqHtml) + ' — publicado e conferido')).Count -eq 1)
        snapshot = ((Get-HashTextoSnapshot -Texto $canon) -eq $Script:Estado.FechamentoSha256) -and -not (Get-SnapshotFechado).PSObject.Properties['Publicacoes']
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'R5' -Tipo Reproducao 'HTML opcional FALHA (destino é uma pasta): JSON e log intactos, console mostra "FALHOU — motivo — destino <caminho>", código de saída inalterado, nenhuma manutenção repetida' {
    if (-not $Script:Tem79) { return $false }
    Set-RelatorioSelT
    $arqH = Join-Path (Split-Path $Script:Estado.LogFile -Parent) ('Manutencao_Windows_{0}.html' -f $Script:Estado.RunId)
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $arqH -Force | Out-Null
    $mut0 = Get-Mut; $log0 = [IO.File]::ReadAllText($Script:Estado.LogFile)
    $r = Invoke-RelatorioFinalT
    $res = [ordered]@{
        json = [bool]$r.Json -and ($r.Json.RunId -eq $Script:Estado.RunId); log = ([IO.File]::ReadAllText($Script:Estado.LogFile)).StartsWith($log0)
        console = (@(Find-RegistroConsole -Registros $r.Console -Padrao ('^\s*Relatório HTML \.+: FALHOU — .+ — destino ' + [regex]::Escape($arqH) + '$')).Count -eq 1)
        codigo = ([int]$r.Codigo -eq [int]$r.Json.ExitCode); semRepeticao = ((Get-Mut) -eq $mut0)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'R6' -Tipo Contrato 'HTML local: CSP com o hash do ÚNICO script (fixo, sem identidades), versão sem JavaScript (filtros ocultos, todas as linhas visíveis), impressão de todos os alvos, filtros acessíveis também na seleção' {
    if (-not $Script:Tem79) { return $false }
    Set-RelatorioSelT; $r = Invoke-RelatorioFinalT; $h = $r.Html
    if (-not $h) { return $false }
    $scr = [regex]::Match($h, '(?s)<script>(.*?)</script>').Groups[1].Value
    $res = [ordered]@{
        csp = ($h -match "script-src 'sha256-[A-Za-z0-9+/=]+'") -and ($h -match "default-src 'none'"); unico = ([regex]::Matches($h, '<script').Count -eq 1)
        fixo = ($scr -ceq ($Script:ScriptRelatorioHtml -replace "`r`n", "`n")) -and ($scr -notmatch [regex]::Escape($SID_A)) -and ($scr -notmatch 'maria')
        semJs = ($h -match '\.filtros\{display:none') -and ($h -match '\.js \.filtros\{display:flex') -and ($h -notmatch '<tr[^>]* hidden')
        impressao = ($h -match '@media print\{') -and ($h -match 'tr\[data-grupo\]\{display:table-row!important\}')
        filtros = ($h -match 'role="group" aria-label="Filtrar alvos"') -and ($h -match 'aria-pressed="true"') -and ($h -match 'aria-live="polite"') -and ([regex]::Matches($h, '<tr data-grupo="[a-z]+"><td>').Count -ge 3)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'R7' -Tipo Regressao 'Escape: nome HOSTIL de alvo da seleção ("<img src=x onerror=...>") nunca entra cru no HTML' {
    if (-not $Script:Tem79) { return $false }
    Set-RelatorioSelT; $s = New-SnapshotExecucao
    $hostil = '<img src=x onerror=alert(1)>'
    foreach ($a in @(@($s.Selecao)[0].Alvos)) { $a.Nome = $hostil }
    $h = ConvertTo-RelatorioHtml -Snapshot $s
    ($h -notmatch '<img src=x') -and $h.Contains('&lt;img src=x onerror=alert(1)&gt;') }
Test-Caso -Id 'R8' -Tipo Reproducao 'SEM duplicação: cada alvo da seleção aparece UMA vez no HTML; no JSON o plano da seleção referencia Selecao (DetalheAlvos) sem repetir o resultado tipado; campos legados do item continuam' {
    if (-not $Script:Tem79) { return $false }
    Set-RelatorioSelT; $r = Invoke-RelatorioFinalT; $h = $r.Html; $j = $r.Json
    if (-not $h -or -not $j) { return $false }
    $pl = @($j.HistoricoPoliticas | Where-Object { $_.PSObject.Properties['DetalheAlvos'] -and $_.DetalheAlvos -eq 'Selecao' })[0]
    $itA = if ($pl) { @($pl.Itens | Where-Object { $_.SID -eq $SID_A })[0] } else { $null }
    $res = [ordered]@{
        htmlUmaVez = ([regex]::Matches($h, [regex]::Escape(('SID {0}<' -f $SID_A))).Count -eq 1) -and ($h -match 'alvo\(s\) da seleção sem backup estão na seção')
        jsonRef = [bool]$pl -and $itA -and ($null -eq $itA.ResultadoExecucao) -and ("$($itA.Acao)" -eq 'Removido') -and ("$($itA.Revalidacao)" -eq 'Aprovada') -and ("$($itA.Nome)" -ne '')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
}

# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — REFATORAÇÃO DE Import-AppConfig: EQUIVALÊNCIA COM A 7.9.0 ===' -ForegroundColor Cyan
$txtV790 = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Script:ImportV790B64))
$Script:ImportV790Ok = ((Get-HashTextoT $txtV790) -eq $Script:ImportV790Sha)
if ($Script:ImportV790Ok) { . ([scriptblock]::Create(($txtV790 -replace '^function Import-AppConfig', 'function script:Import-AppConfigV790T'))) }
$Script:CorpusConfigT = [ordered]@{
    vazio = '{}'; v2 = '{"VersaoConfig":2}'; comentario = '{"_comentario":"x","VersaoConfig":2}'
    boolTexto = '{"VersaoConfig":2,"ExcluirContasLocais":"false"}'; boolObjeto = '{"VersaoConfig":2,"ExcluirContasLocais":{"a":1}}'; boolLista = '{"VersaoConfig":2,"ExcluirContasLocais":[true]}'
    intGrande = '{"VersaoConfig":2,"IdadeMinimaArquivoHoras":99999999999}'; intFracao = '{"VersaoConfig":2,"IdadeMinimaArquivoHoras":1.5}'; intNulo = '{"VersaoConfig":2,"IdadeMinimaArquivoHoras":null}'
    intTexto = '{"VersaoConfig":2,"IdadeMinimaArquivoHoras":"24"}'; intOk = '{"VersaoConfig":2,"IdadeMinimaArquivoHoras":48}'
    sidNaoLista = '{"VersaoConfig":2,"SidsProtegidosAdicionais":"S-1-5-21-1-2"}'; sidLista = '{"VersaoConfig":2,"SidsProtegidosAdicionais":["S-1-5-21-1-2","s-1-5-21-1-2","x"]}'
    desconhecida = '{"VersaoConfig":2,"ChaveInexistente":true}'; alias = '{"VersaoConfig":2,"TamanhoMaximoLogMB":20}'; aliasConflito = '{"VersaoConfig":2,"TamanhoMaximoLogMB":20,"LimiteDetalhamentoLogMB":30}'
    aliasIgual = '{"VersaoConfig":2,"TamanhoMaximoLogMB":30,"LimiteDetalhamentoLogMB":30}'
    enumOk = '{"VersaoConfig":2,"TemaCores":"escuro"}'; enumRuim = '{"VersaoConfig":2,"TemaCores":"roxo"}'
    caminhoOk = '{"VersaoConfig":2,"DestinoBackup":"C:\\Backups"}'; caminhoRuim = '{"VersaoConfig":2,"DestinoBackup":"C:\\a<b"}'
    ntpRuim = '{"VersaoConfig":2,"ServidoresNTP":"a b c"}'; urlRuim = '{"VersaoConfig":2,"TelemetriaUrl":"ftp://x"}'; idRuim = '{"VersaoConfig":2,"TelemetriaVariavelToken":"1ABC"}'
    listaStr = '{"VersaoConfig":2,"NavegadoresAdicionaisHabilitados":["Brave"," ","Brave"]}'; listaCam = '{"VersaoConfig":2,"RaizesNavegadoresPortateis":["D:\\Apps","rel\\x"]}'
    objetos = '{"VersaoConfig":2,"NavegadoresPortateisConfigurados":[{"Navegador":"TorBrower","Raiz":"D:\\Tor"},{"Navegador":"Brave","Raiz":"D:\\B"},{"Navegador":"Brave","Raiz":"D:\\B\\"},{"Navegador":"Brave","Raiz":"D:\\B","X":1}]}'
    legadas = '{"DiasInatividade":200,"CriarBackupPerfil":false,"ExcluirInativos365SemBackup":true}'; sintaxe = '{"VersaoConfig":2,'; nulo = ''
}
function Invoke-CargaT { param([string]$Nome, [string]$Corpo, [string]$Modo, [string]$Funcao)
    $arq = Join-Path $Script:H.TmpBase ('cfg-{0}.json' -f $Nome)
    [IO.File]::WriteAllText($arq, $Corpo, (New-Object Text.UTF8Encoding($false)))
    $Script:Estado.ModoEfetivo = $Modo
    $r = & $Funcao -Caminho $arq
    $cfg = (@($r.Config.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, (ConvertTo-Json -InputObject $r.Config[$_] -Compress -Depth 5) }) -join "`n")
    return ('{0}§{1}§{2}§{3}§{4}' -f $cfg, (@($r.Erros) -join "`n"), (@($r.Avisos) -join "`n"), $r.Origem, $r.Explicito) }
Test-Caso -Id 'C1' -Tipo Contrato ('Import-AppConfig refatorada = a da 7.9.0 (texto conferido por SHA-256) em {0} configurações x 2 modos: mesma configuração efetiva, mesmos erros e avisos (texto e ordem), mesma origem (7.3.4+: salvo o aviso de config.json sem VersaoConfig, que não bloqueia mais nada)' -f $Script:CorpusConfigT.Count) {
    if (-not $Script:ImportV790Ok) { return $false }
    Reset-Cenario; $div = @()
    # 7.3.4 — o ÚNICO texto que mudou de propósito é o aviso de config.json sem VersaoConfig (não bloqueia mais nada:
    # sem travas); ele é comparado à parte e o resto continua exatamente igual ao da 7.9.0
    # (a saída de Invoke-CargaT junta configuração§erros§avisos: o aviso é trocado onde estiver, até o fim da linha ou o próximo "§")
    $norm = { param([string]$S) if (-not $Script:Desde734) { return $S }; $S -replace 'config\.json sem VersaoConfig[^\n§]*', '<aviso: config.json sem VersaoConfig>' }
    $novoAviso = $true
    foreach ($modo in 'Interativo', 'Corporativo') {
        foreach ($n in $Script:CorpusConfigT.Keys) {
            $a = Invoke-CargaT $n $Script:CorpusConfigT[$n] $modo 'Import-AppConfigV790T'; $b = Invoke-CargaT $n $Script:CorpusConfigT[$n] $modo 'Import-AppConfig'
            if ((& $norm $a) -cne (& $norm $b)) { $div += "$modo/$n" }
            if ($Script:Desde734 -and $n -in @('vazio', 'legadas') -and (($b -notmatch 'lido como versão 1') -or ($b -match 'BLOQUEADAS'))) { $novoAviso = $false; $div += "$modo/$n(aviso)" } } }
    # arquivo explícito inexistente (-ConfigPath) e padrão ausente
    $Script:Estado.ModoEfetivo = 'Interativo'
    $x = Join-Path $Script:H.TmpBase 'nao-existe.json'
    $e1 = Import-AppConfigV790T -Caminho $x; $e2 = Import-AppConfig -Caminho $x
    if ((@($e1.Erros) -join '|') -cne (@($e2.Erros) -join '|') -or $e1.Origem -cne $e2.Origem) { $div += 'inexistente' }
    if ($div.Count) { Write-Host ('      divergem: {0}' -f ($div -join ', ')) -ForegroundColor Yellow }
    $Script:Estado.ModoEfetivo = 'Interativo'
    $div.Count -eq 0 }
Test-Caso -Id 'C2' -Tipo Contrato 'Import-AppConfig só ORQUESTRA: chama Read-ArquivoConfigJson, ConvertFrom-ValorConfig, Resolve-AliasLogConfig e Get-AvisosFormatoConfig; não lê arquivo nem valida tipo diretamente' {
    $f = (Get-AstCodigo -Caminho $ScriptPath).Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Import-AppConfig' }, $true)
    if (-not $f) { return $false }
    $cmds = @($f.Body.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Select-Object -Unique)
    (@('Read-ArquivoConfigJson', 'ConvertFrom-ValorConfig', 'Resolve-AliasLogConfig', 'Get-AvisosFormatoConfig') | Where-Object { $cmds -notcontains $_ }).Count -eq 0 -and
    ($cmds -notcontains 'Get-Content') -and ($cmds -notcontains 'ConvertFrom-Json') -and ($f.Body.Extent.Text -notmatch "switch \(\`$def\.Tipo\)") }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.9.0 (ALTERAÇÕES, NOVAS, CONSTANTES E ESTRUTURA DECLARADAS) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.9.0.json'
if ([IO.File]::Exists($arqImp)) { $Script:ImpressaoT = [IO.File]::ReadAllText($arqImp) | ConvertFrom-Json }
function Get-TextosFuncoesT { $ast = Get-AstCodigo -Caminho $ScriptPath; $h = @{}; foreach ($f in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $h[$f.Name] = $f.Extent.Text }; return $h }
function Get-TextosAtribuicoesT {
    $h = [ordered]@{}
    foreach ($arq in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) {
        $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($arq, [ref]$tk, [ref]$er)
        foreach ($s in $a.EndBlock.Statements) { if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }; $k = $s.Left.Extent.Text; if ($h.Contains($k)) { $h[$k] += "`n" + $s.Extent.Text } else { $h[$k] = $s.Extent.Text } } }
    return $h }
# a 7.9.1 foi etapa interna incorporada: o elo de paridade da 7.10.0 é a 7.9.0, com as declarações da 7.9.1 E da 7.10.0
$Script:DeclT = [ordered]@{}; foreach ($v in '7.9.1', '7.10.0') { if ($Script:AlteracoesDeclaradasPorVersao.Contains($v)) { foreach ($k in $Script:AlteracoesDeclaradasPorVersao[$v].Keys) { $Script:DeclT[$k] = $Script:AlteracoesDeclaradasPorVersao[$v][$k] } } }
# 7.10.1 — como nas suítes anteriores: a lista própria (7.9.1 + 7.10.0) continua EXATA e as alterações declaradas por versões
# POSTERIORES à 7.10.0 (Get-AlteracoesPosteriores, cada uma com motivo) justificam mudança, sem entrar na lista própria
$Script:PosterioresT = Get-AlteracoesPosteriores -Versao '7.10.0'
Test-Caso -Id 'V1' -Tipo Contrato 'Funções da 7.9.0: todas existem; as que mudaram são EXATAMENTE as declaradas (7.9.1 + 7.10.0; e as das versões posteriores), cada uma com motivo' {
    if (-not $Script:ImpressaoT -or $Script:DeclT.Count -eq 0) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) { if (-not $atual.ContainsKey($p.Name)) { $faltam += $p.Name } elseif ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    $naoDecl = @($mudaram | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PosterioresT.Contains($_) }); $semMud = @($Script:DeclT.Keys | Where-Object { $mudaram -notcontains $_ })
    $semMotivo = @($Script:DeclT.Keys | Where-Object { -not "$($Script:DeclT[$_])".Trim() })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count -or $semMotivo.Count) { Write-Host ('      faltam: {0} | sem declaração: {1} | declaradas sem mudança: {2} | sem motivo: {3}' -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ','), ($semMotivo -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and ($semMotivo.Count -eq 0) }
Test-Caso -Id 'V2' -Tipo Contrato 'Funções NOVAS da 7.10.0: exatamente as declaradas, cada uma com motivo; nenhuma removida (7.11.0: e as novas DECLARADAS por versões posteriores)' {
    if (-not $Script:ImpressaoT -or -not $Script:FuncoesNovasPorVersao.Contains('7.10.0')) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name); $atuais = @((Get-TextosFuncoesT).Keys)
    $decl = $Script:FuncoesNovasPorVersao['7.10.0']
    $novas = @($atuais | Where-Object { $antigas -notcontains $_ }); $removidas = @($antigas | Where-Object { $atuais -notcontains $_ })
    # 7.11.0 — como na 791 V2: a lista própria continua exata; as novas declaradas por versões POSTERIORES também são aceitas
    $novasPost = Get-FuncoesNovasPosteriores -Versao '7.10.0'
    $naoDecl = @($novas | Where-Object { -not $decl.Contains($_) -and -not $novasPost.Contains($_) }); $declInex = @($decl.Keys | Where-Object { $novas -notcontains $_ }); $semMotivo = @($decl.Keys | Where-Object { -not "$($decl[$_])".Trim() })
    if ($naoDecl.Count -or $declInex.Count -or $removidas.Count -or $semMotivo.Count) { Write-Host ('      novas sem declaração: {0} | declaradas inexistentes: {1} | removidas: {2}' -f ($naoDecl -join ','), ($declInex -join ','), ($removidas -join ',')) -ForegroundColor Yellow }
    ($naoDecl.Count -eq 0) -and ($declInex.Count -eq 0) -and ($removidas.Count -eq 0) -and ($semMotivo.Count -eq 0) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes do módulo: alteradas e novas exatamente as declaradas (7.9.1 + 7.10.0; e as das versões posteriores); nenhuma removida' {
    if (-not $Script:ImpressaoT -or -not $Script:ImpressaoT.PSObject.Properties['Atribuicoes']) { return $false }
    $decl = [ordered]@{}; foreach ($v in '7.9.1', '7.10.0') { foreach ($k in $Script:AtribuicoesPorVersao[$v].Keys) { $decl[$k] = $Script:AtribuicoesPorVersao[$v][$k] } }
    $atual = Get-TextosAtribuicoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Atribuicoes.PSObject.Properties) { if (-not $atual.Contains($p.Name)) { $faltam += $p.Name } elseif ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    # no PACOTE o .psm1 empacotado tem as atribuições do PRÓPRIO empacotador (Tools\New-BundleModulo.ps1), fora das regiões de origem
    $doBundle = @('$Script:ModuloEmpacotado', '$Script:ArquivosEmpacotados')
    $novas = @($atual.Keys | Where-Object { -not $Script:ImpressaoT.Atribuicoes.PSObject.Properties[$_] -and $doBundle -notcontains $_ })
    $tocadas = @($mudaram + $novas)
    $atrPost = Get-AtribuicoesPosteriores -Versao '7.10.0'   # 7.11.0 — declarações de versões posteriores só desculpam mudanças
    $naoDecl = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $atrPost.Contains($_) }); $semMud = @($decl.Keys | Where-Object { $tocadas -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ('      faltam: {0} | sem declaração: {1} | declaradas sem mudança: {2}' -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) }
Test-Caso -Id 'V4' -Tipo Contrato 'Estrutura declarada: arquivos novos (10g, 10h, 14g) na posição de carga declarada; função movida (Add-LinhasDetalhes) só no destino; nenhuma parte passa de 600 linhas (7.3.6+: também as quatro partes da Rede e Impressão — 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes —, cada uma logo depois da declarada e com no máximo 600 linhas)' {
    $est = Get-EstruturaPosterior -Versao '7.9.1'
    # 7.3.6+: as declarações (Tests\Alteracoes-Declaradas.ps1) já trazem as partes da 7.3.6; elas contam só quando a árvore testada é
    # desse release ou descende dele (Get-AcrescimosContrato, do Harness) — e então TODAS, na posição declarada e com o teto de 600
    # linhas, como os três arquivos da 7.10.0 (10g, 10h, 14g); antes da 7.3.6 valem só os três de sempre
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath
    foreach ($k in @($Script:AcrescimosPorRelease | ForEach-Object { @($_.Partes) } | Where-Object { @($acrT.Partes) -notcontains $_ })) { if ($est.ArquivosNovos.Contains($k)) { $est.ArquivosNovos.Remove($k) } }
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $ordem = if ([IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value; @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value }) }
        else { @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value }) }
    $i = { param($n) [Array]::IndexOf($ordem, $n) }
    $pos = @($est.ArquivosNovos.Keys | Where-Object { (& $i $_) -lt 0 -or (& $i $_) -ne (& $i $est.ArquivosNovos[$_].Depois) + 1 })
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $mov = @($est.Movidas.Keys | Where-Object { $fn = $_; $defs = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $fn }, $true)); $defs.Count -ne 1 -or ($defs[0].Extent.File -and ([IO.Path]::GetFileName($defs[0].Extent.File) -ne $est.Movidas[$fn].Para) -and ([IO.Path]::GetFileName($defs[0].Extent.File) -ne 'ManutencaoWindows.psm1')) })
    $partes = @('02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '10-Selecao-Usuarios.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1',
                '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1', '14f-Tela-Configuracoes.ps1', '20-Snapshot-Relatorio.ps1', '20b-Relatorio-Renderizadores.ps1') + @($est.ArquivosNovos.Keys)
    $grandes = @(foreach ($a in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) { $n = [IO.Path]::GetFileName($a); if ($partes -contains $n -and @([IO.File]::ReadAllLines($a)).Count -gt 600) { $n } })
    if ($pos.Count -or $mov.Count -or $grandes.Count) { Write-Host ('      posição: {0} | movidas: {1} | grandes: {2}' -f ($pos -join ','), ($mov -join ','), ($grandes -join ',')) -ForegroundColor Yellow }
    ($est.ArquivosNovos.Count -eq (3 + @($acrT.Partes).Count)) -and (@(@($acrT.Partes) | Where-Object { -not $est.ArquivosNovos.Contains($_) }).Count -eq 0) -and ($pos.Count -eq 0) -and ($mov.Count -eq 0) -and ($grandes.Count -eq 0) }
}

# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — RELEASE 7.10.0 ===' -ForegroundColor Cyan
Test-Caso -Id 'A1' -Tipo Contrato 'Versão do pacote (7.10.0 ou posterior) COERENTE em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG da versão, existente), .bat, .ps1 (.NOTES), config.json (_esquema) e config.schema.json; CHANGELOG-v7.10.0.md continua no pacote' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    # 7.10.1 — antes o literal 7.10.0; agora a versão do pacote, que não pode ser anterior à 7.10.0 (a exigência de coerência é a mesma)
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao $v -Minima '7.10.0' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'; $sch = Join-Path $Script:RaizPacoteT 'Config\config.schema.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    $res = [ordered]@{
        script = $vOk; manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v))) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.10.0.md'))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match ('Versão \.+: {0}' -f $ve)); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match ('v{0}' -f $ve))
        schema = [IO.File]::Exists($sch) -and ("$(([IO.File]::ReadAllText($sch) | ConvertFrom-Json).'$id')" -eq ('manutencao-windows/{0}/config.schema.json' -f $v))
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A2' -Tipo Contrato 'Contrato público inalterado desde a 7.9.0: 9 exportações; 14 parâmetros; códigos de saída; tarefas; 67 chaves de configuração (Compare-Contrato -FalharEmQuebra, só por AST; 7.3.6+: 71 chaves — as 67 e, pelo nome, as quatro da Rede e Impressão)' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $exp = @($m.FunctionsToExport)
    $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tk, [ref]$er)
    $params = @($a.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    # 7.3.6+: as chaves que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) entram pelo NOME; antes da 7.3.6, as 67
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath
    $chavesOkT = ($Script:Schema.Count -eq (67 + @($acrT.Chaves).Count)) -and (@(@($acrT.Chaves) | Where-Object { -not $Script:Schema.Contains($_) }).Count -eq 0)
    $ok = ($exp.Count -eq 9) -and ($params.Count -eq 14) -and $chavesOkT
    $base = Join-Path (Split-Path $Script:RaizPacoteT) 'Manutencao-Windows-v7.9.0\Manutencao-Windows.ps1'
    $cmp = Join-Path $Script:RaizPacoteT 'Tools\Compare-Contrato.ps1'
    if ([IO.File]::Exists($base) -and [IO.File]::Exists($cmp)) {
        $null = & $cmp -Base $base -Novo $ScriptPath -FalharEmQuebra *> $null
        if ($LASTEXITCODE -ne 0) { $ok = $false; Write-Host ('      Compare-Contrato: código {0}' -f $LASTEXITCODE) -ForegroundColor Yellow }
    } elseif ($Detalhado) { Write-Host '      (7.9.0 fora do pacote: comparação por AST só com as contagens)' -ForegroundColor Gray }
    if (-not $ok) { Write-Host ('      exportações {0} | parâmetros {1} | chaves {2}' -f $exp.Count, $params.Count, $Script:Schema.Count) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'A3' -Tipo Contrato 'Inventário de mutações REVISADO na 7.10.0 ou numa versão posterior (Versao e RevisadoEm); os pontos movidos para as etapas do executor têm guarda que cita o chamador único' {
    $arq = Join-Path $Script:RaizPacoteT 'Tools\pontos-de-mutacao.json'; if (-not [IO.File]::Exists($arq)) { return $false }
    $inv = [IO.File]::ReadAllText($arq) | ConvertFrom-Json
    $pts = @($inv.Pontos)
    $mov = @($pts | Where-Object { "$($_.Funcao)" -in @('Resolve-ProcessosAlvoExclusao', 'Remove-ContaLocalDoAlvo', 'Invoke-RemocaoPerfilMecanismo') })
    # 7.10.1 — revisado na 7.10.0 ou numa versão POSTERIOR (a 791 A15.4 exige a revisão pela versão do pacote), como a 790 A15.7
    # 7.3.1 — RevisadoEm: data ISO VÁLIDA a partir de 2026-10-01 (antes o literal "2026-10-": uma revisão posterior, em outro mês, reprovava)
    $dRev = [datetime]::MinValue; $dataOk = [datetime]::TryParseExact("$($inv.RevisadoEm)", 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$dRev) -and ($dRev -ge [datetime]'2026-10-01')
    (Test-VersaoLinhagem -Versao "$($inv.Versao)" -Minima '7.10.0' -Raiz (Split-Path -Parent $ScriptPath)) -and $dataOk -and ($mov.Count -ge 4) -and (@($mov | Where-Object { "$($_.Guarda)" -notmatch 'Remove-UserProfileControlled' }).Count -eq 0) }
Test-Caso -Id 'A4' -Tipo Contrato 'CHANGELOG-v7.10.0: matriz pedido × entrega × evidência, F1–F6, refatoração, painel, relatório, benchmark ANTES/DEPOIS com hashes, matriz A01–A20, NÃO TESTADO; a 7.9.1 declarada etapa interna' {
    $p = Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.10.0.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $res = [ordered]@{
        matriz = ($t -match '(?m)^## 0\. Pedido × entrega × evidência'); f = (@('F1', 'F2', 'F3', 'F4', 'F5', 'F6') | Where-Object { $t -notmatch ('(?m)^### {0}\b' -f $_) }).Count -eq 0
        a = (@(1..20 | Where-Object { $t -notmatch ('\bA{0:00}\b' -f $_) }).Count -eq 0); bench = ($t -match '(?m)^## .*[Bb]enchmark') -and ($t -match $Script:CodigoV790T.Substring(0, 12))
        naoTestado = ($t -match 'NÃO TESTADO'); v791 = ($t -match '7\.9\.1') -and ($t -match 'etapa interna')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A5' -Tipo Contrato 'CHANGELOG-v7.9.1 corrigido: não afirma mais que as medições da 7.9.0 "continuam valendo" (eram de cenário bloqueado) e aponta a 7.10.0' {
    $p = Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.9.1.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $sec9 = [regex]::Match($t, '(?ms)^## 9\. Medições.*?(?=^## 10\.)').Value
    [bool]$sec9 -and ($sec9 -notmatch 'continuam valendo') -and ($sec9 -match 'Elegiveis = 0') -and ($sec9 -match 'Errata') -and ($t -match 'incorporada\s+(>\s*)?à \*\*7\.10\.0\*\*') }
Test-Caso -Id 'A6' -Tipo Contrato 'README: título com a versão do pacote (7.10.0 ou posterior), seção 0.7100 (o que mudou, relatório final na opção 10, painel), estrutura com 10g/10h/14g' {
    $p = Join-Path $Script:RaizPacoteT 'README.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $sec = [regex]::Match($t, '(?ms)^## 0\.7100 .*?(?=^## 0\.791 )').Value
    ($t -match ('^# Manutenção Windows Unificada — v{0}' -f [regex]::Escape("$Script:Versao"))) -and (Test-VersaoLinhagem -Versao "$Script:Versao" -Minima '7.10.0' -Raiz (Split-Path -Parent $ScriptPath)) -and $sec -and ($sec -match 'item 19') -and ($sec -match 'Autoridade da sessão') -and ($t -match '10g-Executor-Etapas') -and ($t -match '10h-Resultado-Exclusao') -and ($t -match '14g-Tela-Detalhes') }
Test-Caso -Id 'A7' -Tipo Contrato 'TESTES-MANUAIS: roteiro de laboratório da 7.10 (AD com réplicas e RODC, replicação, console 80x25/temas/NO_COLOR, navegadores e impressão do HTML) com critérios' {
    $p = Join-Path $raizTestes 'TESTES-MANUAIS.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $sec = [regex]::Match($t, '(?ms)^## .*7\.10.*?(?=^## |\z)').Value
    $sec -and ($sec -match 'RODC') -and ($sec -match 'replica') -and ($sec -match '80x25') -and ($sec -match 'NO_COLOR') -and ($sec -match 'impress') -and ($sec -match 'navegador') -and ($sec -match 'Critério') }
Test-Caso -Id 'A8' -Tipo Contrato 'Gate: a suíte 7100 está na lista ÚNICA do gate (Test-RelatorioSuite: Get-SuitesGate do New-Pacote); o contrato de casos e hashes é conferido pelo Test-Pacote (CONTRATO)' {
    # o contrato só pode ser gerado DEPOIS de um gate completo e aprovado (Update-ContratoSuites): exigir aqui a 7100 já no contrato seria circular
    $gate = [IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Tools\Test-RelatorioSuite.ps1'))
    ($gate -match "'Invoke-TestesRevisao7100' = 'Revisao7100'") }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
