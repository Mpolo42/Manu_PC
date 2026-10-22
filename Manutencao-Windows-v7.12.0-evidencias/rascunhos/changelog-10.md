
## 10. Medições

**Método.** `Tools/Measure-Desempenho.ps1` da 7.12.0 medindo os DOIS códigos (7.11.1, fonte
`8CFF8A61…`; 7.12.0, fonte `8C81D830…`), com alvos FICTÍCIOS e as travas conferidas antes de
cronometrar; 4 cenários × 10/100/600/1000 alvos; 5 repetições (fluxos: 3) + aquecimento;
mediana, mínimo, máximo e desvio. Medição INTERCALADA: em cada combinação uma execução de cada
versão, alternando qual vai primeiro; PowerShell 7.6.6 e depois Windows PowerShell 5.1, sem
outra carga da sessão. As uniões publicadas são `Tests/Medidas/medidas-v7.11.1-antes-*.json` e
`medidas-v7.12.0-depois-*.json`; as **64 saídas brutas** e o **manifesto** (ordem, lado,
posição no par, versão e código medidos, SHA-256 de cada bruto, início/fim UTC, código de
saída, repetições, travas e host) estão em `Tests/Medidas/intercalado-v7.12.0` (A8 confere os
hashes). A comparação completa (todas as medidas e etapas) está nas evidências
(`medidas-intercaladas/comparacao.md`). Os números são o custo LOCAL do processo (AD, perfis e
contas simulados), numa única máquina sem isolamento de CPU.

Medianas com 1000 alvos (ms; diferença da 7.12.0 sobre a 7.11.1):

| Cenário / medida | PowerShell 7 | Windows PowerShell 5.1 |
|---|---|---|
| Misto — avaliação | 2056 → 1898 (−7,7%) | 7034 → 7021 (−0,2%) |
| Misto — relatório (snapshot+JSON+HTML) | 2894 → 3030 (+4,7%) | 12090 → 12476 (+3,2%) |
| Misto — só o HTML | 277 → 329 (+18,6%) | 1691 → 1881 (+11,2%) |
| Bloqueados — avaliação | 1120 → 1148 (+2,6%) | 4260 → 4239 (−0,5%) |
| Simulação — fluxo | 16857 → 16933 (+0,5%) | 40805 → 38274 (−6,2%) |
| Efeitos fictícios — fluxo | 21317 → 23005 (+7,9%; dp 298 → 1536) | 46388 → 48281 (+4,1%) |
| Efeitos fictícios — pós-condição (inclusiva) | 3308 → 3482 (+5,3%) | 4594 → 5565 (+21,1%) |
| Efeitos fictícios — relatório | 4064 → 4292 (+5,6%) | 14874 → 15952 (+7,2%) |
| Efeitos fictícios — só o HTML | 334 → 392 (+17,5%) | 1822 → 2039 (+12,0%) |
| Efeitos fictícios — JSON / HTML (KB) | 2965 → 3087 / 873 → 908 | 7240 → 7630 / 873 → 908 |

**Leitura honesta.** Nenhum ganho é afirmado. A 7.12.0 faz MAIS trabalho por alvo e isso
aparece: a pós-condição lê uma fonte a mais (a chave `.bak`) e guarda as fontes e os motivos;
o HTML ganhou `data-atencao`, a seção de pendências (que projeta cada alvo) e a busca; o
snapshot/JSON carregam a pós-condição mais rica (+4% a +5% de tamanho). O custo fica entre +4% e
+8% nos fluxos com efeitos de 1000 alvos e entre +11% e +19% só na geração do HTML; os fluxos
sem efeito (simulação, avaliação, bloqueados) ficaram dentro do ruído (±8%, inclusive o ponto
de −6,2% no 5.1, que não é ganho atribuível). Dispersão: no PowerShell 7 o fluxo com efeitos de
1000 alvos da 7.12.0 teve desvio de 1,5 s (mín 22,0 s, máx 25,0 s) — a diferença de +7,9% está
dentro de duas vezes esse desvio e não prova regressão causal; a do 5.1 (+4,1%, desvio ~1 s) é
coerente com o custo descrito. Uma medição anterior completa, feita antes da perda das saídas
brutas (decisão 12), mostrou o mesmo quadro (fluxos −4% a +3%, HTML +8% a +14% com 600–1000
alvos).

**Memória.** `MemoriaKB` de cada medida é a variação APROXIMADA do heap gerenciado depois de uma
execução (não é o pico do processo); `Memoria.PicoProcessoMB` é o pico do conjunto de trabalho
do PROCESSO da medição inteiro (limite superior): 262 → 249 MB (PowerShell 7) e 267 → 259 MB
(5.1) — sem diferença atribuível.

**Teto de 100000.** `-Quantidades` aceita até 100000 alvos: é o teto OPERACIONAL da ferramenta
(fixturas inteiras em memória e tempo de medição), não um limite funcional do produto.

**R3 (contadores).** Perfilamento à parte (módulo importado, alvos fictícios, PowerShell 7):
`Get-ContadoresPlano` ~15 ms com 100 alvos e ~185 ms com 1000; `Get-ContadoresSelecao` igual;
a projeção de todos os alvos ~16 ms com 1000. Com o fluxo de 1000 alvos na casa de 21–23 s, os
contadores são ~1% — o acumulador único não foi feito (decisão 6).
