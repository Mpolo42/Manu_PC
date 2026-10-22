# CHANGELOG — Manutenção Windows Unificada v7.3.0

Entrega de 16/10/2026, derivada da **7.12.0**, conforme a numeração 7.3 pedida pelo usuário. Identidade de release: `7.3.0-refatoracao-7.12.0`. O histórico da antiga 7.3.0 permanece intacto em `CHANGELOG-v7.3.0-historico.md`.

## Procedência

- ZIP original 7.12.0: `942C221CAAD58C555898C763B18BFAD71FD7FA4F6FA138C6AFEEB890E3A7F8E7`, 2.623.699 bytes, 312 arquivos.
- Os 39 arquivos da fonte modular disponível foram conferidos contra os corpos e hashes das 39 regiões do ZIP antes da cópia. A diferença de FileList no manifesto corresponde a fonte modular versus bundle.
- Originais da 7.12.0 e das revisões anteriores preservados. Desenvolvimento em cópia isolada; distribuição regenerada da fonte modular.

## Correções

**Fallback de remoção: leitura desconhecida não confirma conclusão.** `Remove-UserProfileFallbackSafely` ainda usava `-not (Test-Path ...)` para preencher Completo. Sob Continue, erro de leitura podia virar verdadeiro; sob Stop podia lançar exceção. O resultado agora usa o leitor de três estados e só confirma quando a ausência é comprovada. O retorno mantém a assinatura e os campos; há diagnóstico para o estado desconhecido. A pós-condição independente da 7.12.0 já impedia confirmar sucesso global sem a prova final. Não foi demonstrada exclusão indevida.

**Verificador offline de backup: hashes parciais não equivalem a cobertura completa.** Um manifesto com dois arquivos e hash em apenas um podia retornar 0. Agora a saída é 4, com cobertura parcial explícita. Todos os arquivos com tamanho/hash conferidos continuam retornando 0; divergência retorna 1; manifesto inválido retorna 2; modo só por tamanho continua 4. Nenhuma política de backup ou exclusão mudou.


**Paginação em janela baixa.** Quando o cabeçalho não cabia como bloco fixo, a paginação desativava sua repetição depois de já ter separado o conteúdo e podia perder identidade e alertas de todas as páginas. O cabeçalho inteiro agora participa do fluxo paginado nesse caso. As fixtures incluem 40×10, 30×15 e identidades longas, com prova de que todas as linhas permanecem acessíveis.

## Refatoração e otimização

- Acumulador comum para contagens de alvos: uma passagem pela coleção e pela projeção de cada alvo. Os wrappers `Get-ContadoresPlano` e `Get-ContadoresSelecao` conservam seus campos, ordem, assinaturas e classificações, incluindo nulos, desconhecidos, erros e simulação.
- Lista canônica de planos por OperationId para snapshot e apresentação. A última fotografia da mesma operação substitui a anterior sem alterar a ordem; operações diferentes do mesmo SID continuam distintas. Registros sem OperationId só se unem quando são a mesma referência, sem deduplicação heurística de identidade.
- Pendências e próximos passos únicos na apresentação, preservando os dados originais e os campos legados do snapshot/JSON.
- Todas as funções existentes foram preservadas; as adições e alterações são registradas em `Tests/Alteracoes-Declaradas.ps1` com motivo e conferidas por AST/paridade.

As medições de funções puras e seus limites estão nas evidências da QA. Não se reivindica ganho de velocidade em disco, rede, AD ou manutenção real a partir dessas medições.

## Painel e relatório HTML

- Cabeçalho com versão completa de fonte única, conta da sessão, conta de execução e domínio da máquina claramente identificados; dicas concentradas e adaptação para terminais compactos preservadas.
- HTML gerado por padrão ao final, por pedido explícito. Única mudança intencional de default: `GerarRelatorioHtml=true`. A chave continua permitindo desligar a geração; JSON, log e contratos das falhas de publicação permanecem disponíveis.
- Resumo operacional, navegação interna e pendências sem repetição de identidade, modo e duração em vários blocos. Detalhes do histórico continuam disponíveis e não se perdem por SID repetido.
- Estilo local com fontes do Windows, foco de teclado, busca/filtros independentes, tabelas e detalhes acessíveis. Sem dependência externa ou coleta ao abrir o arquivo.
- Impressão em papel claro, com todas as linhas e detalhes; estados abertos/fechados preservados após impressão. Validação real em navegador/impressora é separada dos testes de estrutura/DOM.

## Versão e contratos

A numeração pública 7.3.0 é inferior à 7.12.0 numa comparação numérica. Para manter a procedência correta sem aceitar o pacote histórico como atual, ferramentas de desenvolvimento usam um manifesto explícito de linhagem com identidade exclusiva, pai 7.12.0 e hash do ZIP de origem. Manifesto ausente, identidade trocada, ciclo ou ramo desconhecido são rejeitados pelos testes apropriados. As comparações numéricas históricas continuam disponíveis para pacotes anteriores que não possuem o novo manifesto.

São preservadas as nove exportações, 14 parâmetros CLI, 21 tarefas, 11 códigos de saída, 67 chaves e opções 0–14. Não há alteração de limiares, proteção, consentimento, trava, exclusão, backup ou telemetria. O seletor continua ≥364 dias locais OU ≥270 dias locais com fora do AD comprovado; os demais perfis ficam visíveis e bloqueados. As políticas legadas Local180, AD9Meses de calendário e Local365 continuam separadas.

## Validação

**Limitação conhecida de apresentação (P2).** No adaptador legado, `Acao=Removido` sem resultado tipado/pós-condição pode entrar na projeção como efeito novo, embora o detalhe informe confirmação ausente. Não foi demonstrado desvio do executor real; registros legados incompletos não devem ser tratados como prova de remoção. Os campos e contadores legados foram preservados nesta entrega. A dimensão explícita de confiança e a reconciliação do resumo com esses detalhes permanecem como próximo refinamento. A demonstração visual usa evidências integralmente fictícias e coerentes.

Execução integral do bundle final: **52 execuções de suíte/motor**, **3.536 casos aprovados** (IDs únicos por suíte/motor), zero falhas. Cada resultado foi conferido por identidade, hash do código, completude, casos e grupos. As suítes antigas foram preservadas e três suítes novas cobrem linhagem/contratos, interface e segurança. Os gates semânticos e de integridade são aplicados antes da publicação do ZIP e repetidos na cópia reextraída.

Não houve manutenção real, exclusão de perfil/conta real, consulta a DC, elevação de tarefas do produto, restauração de backup real ou telemetria. Fixtures não homologam AD/RODC, concorrência, EFS, OneDrive, junctions ou ACL reais. Console real, navegador, leitor de tela e impressão exigem homologação separada. O pacote não tem assinatura digital.
