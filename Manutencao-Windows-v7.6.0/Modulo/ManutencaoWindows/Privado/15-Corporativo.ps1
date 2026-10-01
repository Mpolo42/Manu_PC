# Manutenção Windows Unificada — módulo ManutencaoWindows (7.6.0)
# 15-Corporativo
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 15 — MODO CORPORATIVO (conservador por padrão)
# =============================================================================


function Get-TarefasNormalizadas {
    <#
      Aceita, de forma equivalente:
         -Tarefas Diagnostico,Hora
         -Tarefas "Diagnostico;Hora"
         -Tarefas "Diagnostico, Hora"
         -Tarefas @('Diagnostico','Hora')
      Normaliza (separadores, espaços, caixa) e valida item a item.
      Retorna Lista + Erros; no Corporativo, item inválido => código 7.
    #>
    param([string[]]$Entrada)

    $validas = Get-TarefasValidas
    $lista = @(); $erros = @()
    foreach ($bruto in @($Entrada)) {
        if (-not $bruto) { continue }
        foreach ($parte in ($bruto -split '[,;]+')) {
            $t = $parte.Trim()
            if (-not $t) { continue }
            $descont = @($Script:TarefasDescontinuadas.Keys | Where-Object { $_ -ieq $t })
            if ($descont.Count -gt 0) { $erros += $Script:TarefasDescontinuadas[$descont[0]]; continue }
            $match = $validas | Where-Object { $_ -ieq $t } | Select-Object -First 1
            if (-not $match) { $erros += "Tarefa desconhecida: '$t'. Valores aceitos: $($validas -join ', ')."; continue }
            if ($lista -contains $match) { continue }   # duplicata é apenas ignorada
            $lista += $match
        }
    }
    return [pscustomobject]@{ Lista = @($lista); Erros = @($erros) }
}
