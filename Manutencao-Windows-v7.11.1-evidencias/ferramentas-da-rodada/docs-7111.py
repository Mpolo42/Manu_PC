import io, sys
R = r'C:\Users\sappi\OneDrive\Área de Trabalho\SCRIPS\Manutencao-Windows-v7.11.1'

def editar(rel, pares, anexo=None):
    p = R + '\\' + rel
    b = open(p, 'rb').read()
    assert not b.startswith(b'\xef\xbb\xbf'), rel + ' tem BOM'
    t = b.decode('utf-8')
    assert t.count('\r\n') == t.count('\n'), rel + ' tem LF sozinho'
    for velho, novo, n in pares:
        c = t.count(velho)
        if c != n:
            sys.exit('%s: esperado %d de %r, achou %d' % (rel, n, velho[:80], c))
        t = t.replace(velho, novo)
    if anexo:
        if not t.endswith('\r\n'):
            t += '\r\n'
        t += anexo
    assert t.count('\r\n') == t.count('\n')
    open(p, 'wb').write(t.encode('utf-8'))
    print('ok', rel)

def crlf(s):
    return s.replace('\r\n', '\n').replace('\n', '\r\n')

secao = crlf('''## 0.7111 Versão 7.11.1 — correção de cinco defeitos encontrados na revalidação da 7.11.0

A 7.11.1 parte da 7.11.0 e **só corrige defeitos**: nenhuma função nova ou removida (as
429 definições continuam), nenhuma assinatura alterada e o mesmo contrato público (nove
exportações, 14 parâmetros, 21 tarefas, 11 códigos de saída, 67 chaves, opções 0–14).
Nenhuma regra de idade, elegibilidade ou proteção mudou. As seções 0.7110 e 0.7101
continuam valendo.

- **Perfil sem `LastUseTime` (D1).** A conferência da fotografia do perfil (Q2 da 7.11.0)
  tratava o último uso AUSENTE nas duas leituras como "perfil alterado". Perfis cuja idade
  vem do `LastLogon` da conta local (ou, na AD >9 meses, da atividade no AD) nunca eram
  removidos e, nas regras que removem a conta, a **conta saía e o perfil ficava** (falha no
  efeito). Agora ausente nas duas leituras não é mudança; ausente só numa delas, ilegível,
  instante diferente ou no futuro continuam abortando com **[PERFIL_ALTERADO]**.
- **Perfil que já não existia (D2).** Removido por outro processo antes de qualquer efeito,
  e com a verificação independente confirmando tudo ausente (perfil, pasta, ProfileList e,
  nas regras que a removem, a conta local), o alvo termina como **Já ausente** — sucesso
  idempotente, como a conta da 7.11.0 — e não mais como "Abortado — preservado" (SUCESSO
  PARCIAL, código 4). Com qualquer resíduo, o aborto continua.
- **Texto do módulo da seleção (D3).** A seleção sem backup diz "já ausentes=" e "efeito não
  confirmado=" no resultado do módulo e na linha da sessão no relatório, como as políticas.
- **Tabela de resultado do console (D4).** "Já ausente", "Ausente (efeito não confirmado)",
  "Erro (etapa X)" e "Não removido (...)" têm rótulo próprio (**JÁ AUSENTE**, **EFEITO NÃO
  CONF.**, **ERRO**, **ERRO (SIMUL.)**, **NÃO REMOVIDO**); antes o alvo executado aparecia
  como AUTORIZADO.
- **Retenção dos logs (D5).** `RetencaoLogsDias` passa a alcançar o relatório HTML da
  ferramenta (`Manutencao_Windows_<RunId>.html`, gerado desde a 7.8) e as sobras `.tmp` da
  publicação; continua só com o prefixo da ferramenta, sem recursão e nunca em
  Auditoria/Simulação.

Evidência e limites: `CHANGELOG-v7.11.1.md`. Roteiro de laboratório (NÃO TESTADO):
`Tests/TESTES-MANUAIS.md`, seção **AE**.

''')

editar('README.md', [
    ('# Manutenção Windows Unificada — v7.11.0\r\n', '# Manutenção Windows Unificada — v7.11.1\r\n', 1),
    ('**AB**, **AC** e **AD** de `Tests/TESTES-MANUAIS.md`', '**AB**, **AC**, **AD** e **AE** de `Tests/TESTES-MANUAIS.md`', 1),
    ('## Estrutura atual (7.11.0) e índice', '## Estrutura atual (7.11.1) e índice', 1),
    ('— 21 suítes no gate (harness com dublês', '— 22 suítes no gate (harness com dublês', 1),
    ('0.7110 (projeção central e o que mudou), `Tests/Alteracoes-Declaradas.ps1`', '0.7110 (projeção central e o que mudou), 0.7111 (correções da revalidação da 7.11.0), `Tests/Alteracoes-Declaradas.ps1`', 1),
    ('| **QA** — conferir uma versão | `CHANGELOG-v7.11.0.md` (matriz pedido → implementação → teste → limite, A01–A26, resultados por suíte e motor, NÃO TESTADO), `Tests/TESTES-MANUAIS.md` (seção AD: roteiro de laboratório),',
     '| **QA** — conferir uma versão | `CHANGELOG-v7.11.1.md` (defeitos D1–D5 com causa, correção e evidência; resultados por suíte e motor; controle negativo; NÃO TESTADO) e `CHANGELOG-v7.11.0.md` (matriz A01–A26 da 7.11.0), `Tests/TESTES-MANUAIS.md` (seções AD e AE: roteiros de laboratório),', 1),
    ('\r\n## 0.7110 Versão 7.11.0', '\r\n' + secao + '## 0.7110 Versão 7.11.0', 1),
    ('7.11.0: os mesmos 39; projeção central do resultado em 10h-Resultado-Exclusao);',
     '7.11.0: os mesmos 39; projeção central do resultado em 10h-Resultado-Exclusao;\r\n│                              7.11.1: os mesmos 39 — só correções);', 1),
    ('├── CHANGELOG-v7.11.0.md       v7.10.1 → v7.11.0 (QA da 7.10.1: Q1–Q7, projeção central, entradas, painel e relatório)\r\n',
     '├── CHANGELOG-v7.11.0.md       v7.10.1 → v7.11.0 (QA da 7.10.1: Q1–Q7, projeção central, entradas, painel e relatório)\r\n├── CHANGELOG-v7.11.1.md       v7.11.0 → v7.11.1 (revalidação da 7.11.0: defeitos D1–D5)\r\n', 1),
    ('│   ├── Invoke-TestesRevisao7110.ps1 7.11.0:', '│   ├── Invoke-TestesRevisao7111.ps1 7.11.1: defeitos D1–D5 da revalidação da 7.11.0, paridade com a 7.11.0 (429 funções), release\r\n│   ├── Invoke-TestesRevisao7110.ps1 7.11.0:', 1),
])

ae = crlf('''
## AE. Homologação da v7.11.1 — correções D1–D5 da revalidação da 7.11.0 (SOMENTE em laboratório AD / VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** As correções foram
provadas com dependências SIMULADAS (`Tests\\Invoke-TestesRevisao7111.ps1`: provedor de
perfis, Registro, contas, processos e relógio fictícios; espiões no lugar da remoção). As
seções AB, AC e AD continuam pendentes e valem para a 7.11.1. **Critério geral de
aprovação:** nenhum perfil ou conta removido fora do esperado; conta e perfil de uma regra
que remove os dois saem JUNTOS ou nenhum dos dois; o relatório igual ao que aconteceu. Use
contas e perfis DESCARTÁVEIS.

| # | Cenário | Como provocar | Critério de aprovação | Status |
|---|---|---|---|---|
| AE1 | **Perfil local sem LastUseTime (D1)** | numa VM, conta LOCAL de teste com perfil antigo cujo `Win32_UserProfile.LastUseTime` venha vazio (ex.: apagar `LocalProfileLoadTimeLow/High` da subchave do ProfileList dela) e `LastLogon` antigo; opção 13 (364 dias) e, noutra rodada, regra Local >365 dias por `-Tarefas` | o perfil é avaliado pela fonte `Conta local (LastLogon)`; a execução remove o perfil (e, na Local >365 dias, a conta) **sem** [PERFIL_ALTERADO]; nunca a conta sozinha | NÃO TESTADO |
| AE2 | **Último uso que aparece entre a avaliação e o efeito (D1)** | como AE1, mas entrar com a conta depois da avaliação e antes de confirmar | **ABORTADO [PERFIL_ALTERADO]** citando `LastUseTime` (ou proteção de sessão); nada removido; na regra que remove a conta, a falha fica na etapa Efeito com o motivo | NÃO TESTADO |
| AE3 | **Perfil removido por outro processo (D2)** | selecionar um perfil na opção 13; antes de digitar `EXCLUIR <n>`, removê-lo por fora (Configurações do sistema > Contas > perfis, ou `Remove-CimInstance` noutra sessão elevada) | resultado **"Já ausente"**: 0 removido(s) nesta execução, nenhum abortado, status SUCESSO (código 0); o módulo diz `já ausentes=1`; se sobrar a pasta ou a chave do ProfileList, o resultado continua **Abortado** | NÃO TESTADO |
| AE4 | **Tabela de resultado do console (D4)** | provocar um "Já ausente" (AE3) e um erro no mecanismo (pasta bloqueada depois da revalidação) na opção 5, item 2 | a tabela de RESULTADO mostra **JÁ AUSENTE** e **ERRO** nos alvos (nunca AUTORIZADO) e cabe em 80 colunas | NÃO TESTADO |
| AE5 | **Retenção do relatório HTML (D5)** | pasta de log com `Manutencao_Windows_<RunId>.html` e `.json.tmp` com data alterada para mais de `RetencaoLogsDias`, um HTML recente e um arquivo de outro nome | numa execução real os antigos da ferramenta somem; o recente e o de outro nome ficam; em Auditoria/Simulação nada é apagado (só o aviso no log) | NÃO TESTADO |
''')
editar(r'Tests\TESTES-MANUAIS.md', [], anexo=ae.lstrip('\r\n'))
