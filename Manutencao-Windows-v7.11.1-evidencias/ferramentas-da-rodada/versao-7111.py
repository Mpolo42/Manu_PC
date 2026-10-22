import io, sys
R = r'C:\Users\sappi\OneDrive\Área de Trabalho\SCRIPS\Manutencao-Windows-v7.11.1'

def troca_bytes(rel, pares):
    p = R + '\\' + rel
    b = open(p, 'rb').read()
    for velho, novo, n in pares:
        v = velho.encode('utf-8'); w = novo.encode('utf-8')
        c = b.count(v)
        if c != n:
            sys.exit('%s: esperado %d de %r, achou %d' % (rel, n, velho, c))
        b = b.replace(v, w)
    open(p, 'wb').write(b)
    print('ok', rel)

troca_bytes(r'Modulo\ManutencaoWindows\Privado\01-Identidade-Estado.ps1', [("$Script:Versao  = '7.11.0'", "$Script:Versao  = '7.11.1'", 1)])
troca_bytes(r'Manutencao-Windows.ps1', [
    ('Versão .....: 7.11.0 (', 'Versão .....: 7.11.1 (', 1),
    ('fim da entrada (EOF) e alias do log)', 'fim da entrada (EOF) e alias do log; 7.11.1: revalidação da 7.11.0 — perfil sem LastUseTime nas duas leituras não é "perfil alterado", perfil que já não existia termina "já ausente", rótulos da tabela de resultado, texto do módulo da seleção e retenção do relatório HTML)', 1)])
troca_bytes(r'Manutencao-Windows.bat', [('v7.11.0', 'v7.11.1', 2)])
troca_bytes(r'Modulo\ManutencaoWindows\ManutencaoWindows.psd1', [
    ('manifesto do módulo (7.11.0).', 'manifesto do módulo (7.11.1).', 1),
    ("ModuleVersion        = '7.11.0'", "ModuleVersion        = '7.11.1'", 1),
    ("ReleaseNotes = 'Ver CHANGELOG-v7.11.0.md na raiz do pacote.'", "ReleaseNotes = 'Ver CHANGELOG-v7.11.1.md na raiz do pacote.'", 1)])
troca_bytes(r'Modulo\ManutencaoWindows\ManutencaoWindows.psm1', [('módulo raiz (7.11.0).', 'módulo raiz (7.11.1).', 1)])
troca_bytes(r'Config\config.json', [('Unificada v7.11.0 -', 'Unificada v7.11.1 -', 1)])
troca_bytes(r'Tools\pontos-de-mutacao.json', [
    ('"RevisadoEm": "2026-10-08"', '"RevisadoEm": "2026-10-10"', 1),
    ('"Versao": "7.11.0"', '"Versao": "7.11.1"', 1),
    ('Só arquivos Manutencao_Windows_*.log|json da pasta de log;', 'Só arquivos Manutencao_Windows_*.log|json|html (e as sobras .tmp deles) da pasta de log (7.11.1: o HTML da 7.8 entrou);', 1)])
troca_bytes(r'Tools\Test-RelatorioSuite.ps1', [
    ("    # 7.11.0 — suíte da 7.11.0 (QA da 7.10.1:", "    # 7.11.1 — suíte da 7.11.1 (revalidação da 7.11.0: D1 LastUseTime ausente nas duas leituras, D2 perfil já ausente, D3 texto do módulo da seleção, D4 rótulos da tabela de resultado, D5 retenção do HTML; paridade com a 7.11.0, release)\r\n    'Invoke-TestesRevisao7111' = 'Revisao7111'\r\n    # 7.11.0 — suíte da 7.11.0 (QA da 7.10.1:", 1)])
