#!/usr/bin/bash
# Roda a bateria de testes do atualizar_n8n.bat (Git Bash do Git for Windows).
#   uso: bash rodar_testes.sh [SCRIPT.bat] [filtro]
#     SCRIPT.bat  padrao: o atualizar_n8n.bat da raiz do repositorio
#     filtro      expressao regular: roda so os cenarios cujo nome combina
#                 com ela (ex.: backup ou backup|restaurar)
#     PARTES=N    quantas copias da bateria rodam em paralelo (padrao 6)
# Nada e instalado e nenhum container de verdade e tocado: todas as
# ferramentas externas sao falsas (pasta mocks).
set -u
H="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="${1:-$H/../../atualizar_n8n.bat}"
FILTRO="${2-}"
PARTES="${PARTES:-6}"
[ -f "$SCRIPT" ] || { echo "script nao encontrado: $SCRIPT"; exit 2; }

echo "== checagem estatica: $SCRIPT"
bash "$H/static_check.sh" "$SCRIPT" || exit 1

# Pasta de trabalho com nome curto (sem espacos nem acentos) e fora de pastas Temp
W="$(cygpath -u "$(cygpath -d "$LOCALAPPDATA")")/atualizar_n8n_testes"
export ATUALIZAR_N8N_TESTES="$W"
HN="$W/harness"
rm -rf "$W"; mkdir -p "$HN"
cp -r "$H/mocks" "$H/runner.cmd" "$HN/"

# Simulador de ferramentas: compilado com o csc do .NET Framework (vem no Windows)
CSC="$(ls -d /c/Windows/Microsoft.NET/Framework64/v4.*/csc.exe 2>/dev/null | tail -1)"
[ -n "$CSC" ] || { echo "csc.exe do .NET Framework 4 nao encontrado"; exit 2; }
if ! "$CSC" -nologo -out:"$(cygpath -w "$HN/shim.exe")" "$(cygpath -w "$H/shim.cs")" > "$W/csc.txt" 2>&1; then
  cat "$W/csc.txt"; exit 2
fi
export HARNESS="$HN"

echo "== cenarios ($PARTES em paralelo; registro completo em $(cygpath -w "$W")\\resultado.txt)"
inicio=$(date +%s)
pids=""
for i in $(seq 0 $((PARTES - 1))); do
  PART_N="$PARTES" PART_I="$i" bash "$H/tests.sh" "$SCRIPT" "$FILTRO" > "$W/parte_$i.txt" 2>&1 &
  pids="$pids $!"
done
for p in $pids; do wait "$p"; done
cat "$W"/parte_*.txt > "$W/resultado.txt"

# Na tela, so as falhas (com o nome do cenario) e o resumo
awk '/^== /{ c = $0 } /FALHA|TESTES:|runner:|shim/{ if (c != ultimo) { print c; ultimo = c } print }' "$W/resultado.txt"
partes_ok=$(grep -c '^verificacoes:' "$W/resultado.txt")
read -r total ok falhas < <(grep '^verificacoes:' "$W/resultado.txt" |
  awk -F'[:|]' '{ v += $2; o += $4; f += $6 } END { print v + 0, o + 0, f + 0 }')
cenarios=$(grep -c '^== ' "$W/resultado.txt")
echo
echo "=========================================="
echo "cenarios: $cenarios | verificacoes: $total | ok: $ok | falhas: $falhas | tempo: $(( $(date +%s) - inicio )) s"
if [ "$partes_ok" -ne "$PARTES" ]; then
  echo "ERRO: $((PARTES - partes_ok)) parte(s) da bateria terminaram antes do resumo (veja resultado.txt)"
  exit 1
fi
if [ "$falhas" -gt 0 ]; then
  echo "cenarios com falha:$(grep -h '^cenarios com falha:' "$W/resultado.txt" | sed 's/^cenarios com falha://' | tr ' ' '\n' | sort -u | tr '\n' ' ')"
  exit 1
fi
echo "TODOS OS CENARIOS PASSARAM"
