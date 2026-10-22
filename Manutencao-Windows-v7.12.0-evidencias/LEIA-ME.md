# Evidências da rodada 7.12.0 (fora do ZIP)

Material de apoio da rodada 7.12.0 (pedido de 2026-10-11: corrigir os achados N1–N4 da QA da
7.11.1 e refinar o código, o painel e o relatório HTML). Nada aqui é necessário para usar o
pacote; o ZIP `Manutencao-Windows-v7.12.0.zip` é autossuficiente (a medição intercalada, com as
saídas brutas e o manifesto, vai DENTRO dele, em `Tests/Medidas/intercalado-v7.12.0`).

| Pasta | Conteúdo |
|---|---|
| `reproducao-antes/` | Resultado da suíte nova (`Invoke-TestesRevisao7120.ps1`, grupos N1–N4, H, R, P, T) contra o código da **7.11.1** ANTES da correção, nos dois motores: as reproduções reprovam e os controles aprovam. As mesmas execuções estão no pacote como `Tests/Resultados/controle-negativo-7111-Invoke-TestesRevisao7120-*.json`. |
| `demonstrativos/` | Dados FICTÍCIOS gerados pelo código entregue: `relatorio-demonstrativo.html` (sessão inventada com alvos de todas as categorias, real e simulada, políticas e seleção; abre offline, sem recursos externos), o JSON e o console da mesma sessão; transcrições do painel principal (80x25, 80x45, 120x25, 120x45, 60x20; Unicode e ASCII) e dos detalhes da opção 7 para cinco cenários de identidade. |
| `medidas-intercaladas/` | Log da medição intercalada (`medir.log`) e as saídas brutas com os manifestos por motor (cópias exatas das que vão no pacote). |
| `gate/` | Logs do gate na fonte (23 suítes × 2 motores) e do gate na cópia reextraída do ZIP. |
| `ferramentas-da-rodada/` | Scripts usados para montar a rodada: gate na fonte, medição intercalada com manifesto, junção do manifesto, comparação das medições, tabela de resultados, demonstrativos. |
| `rascunhos/` | Partes do `CHANGELOG-v7.12.0.md` como foram redigidas (o arquivo final está no pacote). |
| `new-pacote.log` | Saída do `Tools/New-Pacote.ps1` que gerou o ZIP (Test-Pacote na fonte e no pacote, as 46 execuções do gate NO PACOTE, manifesto, resultados, reextração). |

Observação: a primeira medição intercalada desta rodada perdeu as saídas brutas (estavam numa
pasta temporária limpa durante uma interrupção da sessão, junto com uma atualização do Windows);
a medição foi refeita inteira e a publicada é a segunda, com os brutos aqui e no pacote.

Limites: tudo foi feito com dependências SIMULADAS (provedor de perfis, Registro, AD, contas,
processos, relógio; leitura negada sintetizada; o script do relatório num DOM mínimo pelo
JScript do Windows); nenhum perfil, conta, chave, DC ou navegador real foi usado. Ver a seção
**NÃO TESTADO** do `CHANGELOG-v7.12.0.md` e a seção **AF** de `Tests/TESTES-MANUAIS.md`.
