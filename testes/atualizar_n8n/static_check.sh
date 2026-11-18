#!/usr/bin/bash
# static_check.sh ARQUIVO.bat - conferencias que nao precisam executar o script:
# quebras de linha, caracteres fora do ASCII, tamanho das linhas e rotulos.
# Os bytes sao contados com tr/od para nenhuma ferramenta esconder os CR.
f="$1"
lf=$(tr -cd '\n' < "$f" | wc -c)
cr=$(tr -cd '\r' < "$f" | wc -c)
erros=0
echo "linhas (LF): $lf | bytes CR: $cr | tamanho: $(wc -c < "$f") bytes"
if [ "$lf" -eq "$cr" ]; then echo "quebras de linha: CRLF em todas as linhas"
else echo "ERRO: quebras de linha inconsistentes (o cmd.exe erra os rotulos sem CRLF)"; erros=1; fi
maior=$(tr -d '\r' < "$f" | awk '{ if (length($0) > m) m = length($0) } END { print m }')
echo "maior linha: $maior caracteres (limite do cmd: 8191)"
[ "$maior" -gt 8000 ] && { echo "ERRO: linha perto do limite do cmd"; erros=1; }
nao_ascii=$(LC_ALL=C grep -c -P '[^\x00-\x7F]' "$f")
[ "$nao_ascii" -gt 0 ] && { echo "ERRO: $nao_ascii linha(s) com caracteres fora do ASCII:"; LC_ALL=C grep -n -P '[^\x00-\x7F]' "$f" | head; erros=1; }
defined=$(tr -d '\r' < "$f" | grep -oE '^:[A-Za-z0-9_]+' | tr -d ':' | sort -u)
referenced=$(tr -d '\r' < "$f" | grep -oE '(goto|call) :[A-Za-z0-9_]+' | awk '{print $2}' | tr -d ':' | sort -u)
sem_def=$(comm -13 <(echo "$defined") <(echo "$referenced") | tr '\n' ' ')
sem_uso=$(comm -23 <(echo "$defined") <(echo "$referenced") | tr '\n' ' ')
dup=$(tr -d '\r' < "$f" | grep -oE '^:[A-Za-z0-9_]+' | sort | uniq -d | tr '\n' ' ')
[ -n "${sem_def// /}" ] && { echo "ERRO: rotulos usados e nao definidos: $sem_def"; erros=1; }
[ -n "${dup// /}" ] && { echo "ERRO: rotulos duplicados: $dup"; erros=1; }
[ -n "${sem_uso// /}" ] && echo "aviso: rotulos definidos e nao usados: $sem_uso"
rem_risco=$(tr -d '\r' < "$f" | grep -nE '^\s*rem .*(/\?|%)')
[ -n "$rem_risco" ] && { echo "ERRO: linhas rem com /? ou % (o cmd as interpreta):"; echo "$rem_risco"; erros=1; }
[ "$erros" -eq 0 ] && echo "checagem estatica: OK"
exit "$erros"
