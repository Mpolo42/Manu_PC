# Manutenção Windows Unificada — módulo ManutencaoWindows
# 18-Coleta-Paralela
# Novo na 7.6; carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 18 — COLETA PARALELA (7.6)
#  Leituras INDEPENDENTES e de SOMENTE LEITURA rodam ao mesmo tempo no
#  PowerShell 7 (ForEach-Object -Parallel, com limite de simultaneidade e
#  prazo total); no Windows PowerShell 5.1 continuam em sequência, como até a
#  7.5. Só blocos AUTÔNOMOS (sem funções do módulo) vão para os runspaces
#  paralelos. Hoje: a leitura de lastLogon em cada DC (Get-EvidenciaAtividadeAD).
#  O caminho paralelo só é ligado pela ENTRADA real (Invoke-ManutencaoWindows);
#  a configuração ColetaParalela=false o desliga.
# =============================================================================

$Script:ColetaParalela = $false   # ligado só por Invoke-ManutencaoWindows (execução real)
$Script:LimiteParalelo = 8        # leituras simultâneas no máximo

function Test-ColetaParalelaAtiva {
    <# 7.6 — PowerShell 7, ligada pela entrada real e não desligada na configuração. #>
    return [bool]($Script:ColetaParalela -and $PSVersionTable.PSVersion.Major -ge 7 -and ($null -eq $Script:Config -or $Script:Config.ColetaParalela -ne $false))
}

function Invoke-BlocoParalelo {
    <#
      EFEITO (7.6): executa o MESMO bloco AUTÔNOMO para cada item — em paralelo
      (ForEach-Object -Parallel, -ThrottleLimit, prazo total) quando a coleta
      paralela está ativa; senão em sequência, cada item em Invoke-ComTempoLimite
      (o comportamento até a 7.5). Devolve, NA ORDEM dos itens, objetos
      [Item, Saida, Erro]; item sem resposta no prazo => Erro preenchido.
      O bloco recebe (item, argumentos extras...) e não pode usar funções do módulo.
    #>
    param([Parameter(Mandatory = $true)][scriptblock]$Bloco, [object[]]$Itens = @(), [object[]]$ArgumentosExtras = @(), [int]$TimeoutSeg = 15, [int]$Limite = 8, [switch]$Sequencial)
    $itens = @($Itens)
    if ($itens.Count -eq 0) { return @() }
    if ($Sequencial -or -not (Test-ColetaParalelaAtiva)) {
        return @(foreach ($i in $itens) {
            $r = Invoke-ComTempoLimite -Bloco $Bloco -Argumentos (@(, $i) + @($ArgumentosExtras)) -TimeoutSeg $TimeoutSeg
            [pscustomobject]@{ Item = $i; Saida = @($r.Resultado); Erro = $(if ($r.Erro) { $r.Erro } elseif (-not $r.Concluido) { 'não concluído' } else { $null }) }
        })
    }
    $textoBloco = $Bloco.ToString(); $extras = @($ArgumentosExtras); $lista = $itens
    # -ErrorAction não é aceito com -Parallel: o erro de "prazo esgotado" é descartado AQUI (2>$null, com
    # $ErrorActionPreference local = Continue) para que os resultados que já chegaram fiquem; os itens sem
    # resposta viram "tempo limite" logo abaixo
    $brutos = @(& {
        $ErrorActionPreference = 'Continue'
        @(0..($itens.Count - 1) | ForEach-Object -Parallel {
            $idx = $_
            $b = [scriptblock]::Create($using:textoBloco)
            $a = @(, (($using:lista)[$idx])) + @($using:extras)
            try { [pscustomobject]@{ Indice = $idx; Saida = @(& $b @a); Erro = $null } }
            catch { [pscustomobject]@{ Indice = $idx; Saida = @(); Erro = $_.Exception.Message } }
        } -ThrottleLimit ([Math]::Max(1, $Limite)) -TimeoutSeconds ([Math]::Max(1, $TimeoutSeg)) 2>$null)
    })
    $porIndice = @{}; foreach ($x in $brutos) { if ($x -and $null -ne $x.Indice) { $porIndice[[int]$x.Indice] = $x } }
    return @(for ($i = 0; $i -lt $itens.Count; $i++) {
        if ($porIndice.ContainsKey($i)) { [pscustomobject]@{ Item = $itens[$i]; Saida = @($porIndice[$i].Saida); Erro = $porIndice[$i].Erro } }
        else { [pscustomobject]@{ Item = $itens[$i]; Saida = @(); Erro = ('tempo limite de {0} s esgotado (execução paralela)' -f $TimeoutSeg) } }
    })
}

function Read-LastLogonDCLote {
    <#
      EFEITO (rede, SOMENTE LEITURA; 7.6): lastLogon e objectSid do objeto
      <GUID=...> em VÁRIOS DCs ao mesmo tempo — o MESMO bloco LDAP de
      Read-LastLogonDC (Get-BlocoLastLogonDC). Uma leitura por servidor, na
      ordem pedida; falha ou prazo esgotado => leitura com Sucesso=$false.
    #>
    param([string[]]$Servidores = @(), [Parameter(Mandatory = $true)][string]$ObjectGuid, [int]$TimeoutSeg = 15)
    # 7.9 (R2) — prazo total = o tempo-limite EFETIVO da etapa (dentro do saldo da rodada); antes +5 s fora do orçamento
    $res = @(Invoke-BlocoParalelo -Bloco (Get-BlocoLastLogonDC) -Itens @($Servidores) -ArgumentosExtras @($ObjectGuid, $TimeoutSeg) -TimeoutSeg $TimeoutSeg -Limite $Script:LimiteParalelo)
    return @(foreach ($r in $res) {
        if (-not $r.Erro -and @($r.Saida).Count -eq 1) { @($r.Saida)[0] }
        else { [pscustomobject]@{ Servidor = "$($r.Item)"; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }) } }
    })
}
