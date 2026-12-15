# Medições da 7.9.0 — INVÁLIDAS como benchmark do cenário prometido

Estes três arquivos foram publicados pela ferramenta `Tools\Measure-Desempenho.ps1` da 7.9.0
e estão guardados aqui só como registro histórico.

Eles NÃO medem o cenário anunciado (seleção com perfis elegíveis): em todos os resultados
`Elegiveis = 0`. A fixtura da 7.9.0 tinha dois defeitos, confirmados no QA (F5) e reproduzidos
pela 7.10.0:

- relógio de parede não fixado: a evidência temporal era ancorada em 03/10/2026, mas a medição
  rodou dias depois; a referência temporal acusava salto e nenhuma idade era comprovada;
- leitura de grupos (tokenGroups) dublada sem `objectSid` nem `TokenGroups`: o privilégio no AD
  ficava indeterminado (`AD_SID_DIVERGENTE`) e os perfis de domínio eram preservados.

Por isso nenhum percentual ou ganho tirado destes arquivos vale para a 7.9.0 nem para a 7.10.0.
As medições válidas (com as travas conferidas antes do cronômetro e o código identificado por
SHA-256) estão em `Tests\Medidas\medidas-v7.9.0-antes-*.json` (código da 7.9.0) e
`Tests\Medidas\medidas-v7.10.0-depois-*.json` (código entregue), descritas no CHANGELOG-v7.10.0.
