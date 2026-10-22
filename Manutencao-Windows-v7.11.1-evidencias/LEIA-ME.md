# Evidências da rodada 7.11.1 (fora do ZIP)

Material de apoio da revalidação da 7.11.0 (pedido de 2026-10-10: "Revalide a procura de
erros e os corrija"). Nada aqui é necessário para usar o pacote; o ZIP
`Manutencao-Windows-v7.11.1.zip` é autossuficiente.

| Pasta | Conteúdo |
|---|---|
| `reproducao-antes/` | Resultado da suíte nova (`Invoke-TestesRevisao7111.ps1`, grupos D1–D5) contra o código da **7.11.0** ANTES da correção, nos dois motores: 9 reprovações (as reproduções) e 7 aprovações (os controles). `ScriptSha256` = C8B69A0C… (fonte da 7.11.0). As mesmas execuções estão no pacote como `Tests/Resultados/controle-negativo-7110-Invoke-TestesRevisao7111-*.json`. |
| `analise-estatica/` | Analisador SÓ DE LEITURA pelo parser do PowerShell (`analise-ast.ps1`; a variante `-tools` inclui Tools e o harness): comandos inexistentes, parâmetros nomeados que a função chamada não tem e variáveis lidas sem atribuição. Resultado na 7.11.0 e na 7.11.1: um único aviso, falso positivo (`Set-ItemProperty -Type`, parâmetro dinâmico do provedor do Registro). O analisador foi conferido antes num arquivo de teste com erros plantados (detectou os quatro). |
| `ferramentas-da-rodada/` | Scripts usados para montar a rodada: impressão das funções da 7.11.0 com a conferência fonte × bundle do ZIP (`gerar-impressao.ps1`), montagem da suíte 7111 (`montar-7111.py` + `s7111-corpo.ps1`), troca de versão byte a byte (`versao-7111.py`), documentação (`docs-7111.py`), gate na fonte (`gate.ps1`) e medição intercalada (`medir-intercalado.ps1`). |
| `gate/` | Logs do gate na fonte (22 suítes × 2 motores; a 7100 aparece duas vezes: antes e depois da medição) e do gate completo na cópia reextraída do ZIP. |
| `medidas-intercaladas/` | As 64 execuções brutas da medição (7.11.0 × 7.11.1, 16 combinações × 2 motores, alternando a ordem), o log e a confirmação ABBA do ponto destoante (5.1, fluxo com efeitos, 1000 alvos). |
| `new-pacote.log` | Saída do `Tools/New-Pacote.ps1` que gerou o ZIP: Test-Pacote na fonte e no pacote, as 44 execuções do gate NO PACOTE, NUnit/JUnit, manifesto, resultados, reextração. |

Limites: tudo foi feito com dependências SIMULADAS (provedor de perfis, Registro, AD,
contas, processos, relógio); nenhum perfil, conta ou DC real foi tocado. Ver a seção
**NÃO TESTADO** do `CHANGELOG-v7.11.1.md` e a seção **AE** de `Tests/TESTES-MANUAIS.md`.
