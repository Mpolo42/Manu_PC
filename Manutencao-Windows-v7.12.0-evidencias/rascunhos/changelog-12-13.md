
## 12. Decisões para revisão

1. **Rótulo "Conta de execução:"** mantido (o pedido fala em "Executando como"): é o mesmo
   conceito e o rótulo é fixado por seis suítes desde a rc4/7.10; renomeá-lo exigiria mudar
   testes antigos. A distinção sessão × execução × domínio da máquina × autoridade continua
   (P2; transcrições nas evidências).
2. **Título curto** "Manutenção Windows 7.12" mantido (fixado pela RevisaoRc7 Y1.1/Y1.13), com a
   versão COMPLETA à direita; os dois vêm da mesma fonte, `$Script:Versao` (P3 troca a versão e
   confere os dois).
3. **`.bak` na pós-condição FINAL (N2).** Depois de uma remoção real, `ProfileList\<SID>.bak`
   remanescente deixa a pós-condição NaoConfirmada (ação "Falha (pós-condição não confirmada)",
   SUCESSO PARCIAL). Antes era ignorada. É a mesma prova de "ausência completa"; nada a remove.
4. **Pasta ilegível imediatamente antes do mecanismo (N1)** passa a abortar (ou falhar na etapa
   Efeito, se a conta já saiu) com **[CAMINHO_INDET]**; antes a guarda da cadeia de reparse era
   pulada. Mais conservador; sem efeito nos casos legíveis.
5. **Publicação divergente (R6).** Arquivo final com SHA-256 diferente do `.tmp` gravado =
   falha da publicação; no corporativo com o JSON obrigatório, a falha muda status/código pela
   regra de sempre (`JsonObrigatorioFalhou`). Hash INDISPONÍVEL não é falha: "integridade NÃO
   verificada" (status e código inalterados).
6. **R3 e o auxiliar único de publicação não foram implementados** (seção 3): sem ganho medido
   que justificasse a reescrita; registrado com os números.
7. **Funções movidas entre partes** (cinco, declaradas) em vez de partes novas: a 7111 V5 exige
   os mesmos 39 arquivos e o teto de 600 linhas por parte.
8. **N4 pelo JScript do Windows.** N4.1, N4.3, N4.5 e N4.6 executam o script do relatório com
   `cscript.exe`; numa máquina com o Windows Script Host desligado por política esses casos
   REPROVAM (nunca contam como aprovados) — o caso diz que não foi executado.
9. **Desempenho (seção 10):** nada a afirmar como ganho; o HTML e o snapshot ficaram mais
   pesados nos maiores cenários (mais dados por alvo: fontes e motivos da pós-condição,
   `data-atencao`, pendências).
10. **Tempo das suítes:** `Invoke-TestesTelaAleatoria` leva ~12 min no Windows PowerShell 5.1
    (já era assim na 7.11.1); um executor externo com teto de 360 s por suíte o interromperia —
    teto da ferramenta de QA, não falha do produto; nenhum teste foi reduzido.
11. **Instabilidade observada:** `Invoke-TestesRevisao770` P3 (runner Pester sintético) reprovou
    UMA vez no 5.1 com dois gates rodando em paralelo na mesma máquina e aprovou sozinho e no
    gate sequencial; não há mudança da 7.12 nessa área.
12. **Medição repetida:** as saídas brutas da primeira medição intercalada ficaram numa pasta
    temporária que foi limpa durante uma interrupção da sessão; a medição foi REFEITA inteira e
    os números publicados (Tests/Medidas) são os da segunda, com as saídas brutas e o manifesto
    no pacote. A primeira, conferida antes da perda, mostrou o mesmo quadro.
13. **Painel auditado contra o pedido** (modelos adaptativos, resumo da opção 7, duas colunas,
    paginação, opções 0–14, estados bloqueados legíveis, identidade, diagnóstico, seletor): já
    atendia, com uma lacuna — consulta AD completa porém antiga aparecia como simples
    "completa"; agora aparece DESATUALIZADA (P4). Nenhuma outra mudança visual foi feita sem
    requisito explícito (a tela continua a da proposta visual).

## 13. NÃO TESTADO

Nada desta rodada tocou perfis, contas, Registro, AD/LDAP, backups ou telemetria reais. Ficam
para laboratório (`Tests/TESTES-MANUAIS.md`, seção **AF**, além das AB–AE):

- **ACL real** negando a pasta do perfil e a chave do ProfileList (AF1/AF2): o comportamento do
  `Test-Path` real com acesso negado (erro, `$false` ou `$true`) é o que a homologação confirma;
  os testes usam um erro sintetizado.
- **`.bak` real** de perfil temporário (AF3).
- **Efeito não confirmado** provocado num Windows real (AF4).
- **Navegadores reais** (Edge/Chrome/Firefox): filtros, busca, contador, CSP aplicada, impressão
  A4 em PDF e leitor de tela/teclado (AF5/AF6) — os testes usam um DOM mínimo fictício.
- **Verificação offline** de um backup real com `Tools/Test-ManifestoBackup.ps1` (AF7) e a
  publicação sob antivírus/indexador (AF8).
- Console real em terminais e tamanhos diferentes (as telas são verificadas sobre objetos e nas
  transcrições), restauração de backup, DCs/RODCs reais, OneDrive, junction e EFS reais.
