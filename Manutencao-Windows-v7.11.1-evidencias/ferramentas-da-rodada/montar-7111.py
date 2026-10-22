import io, sys
base = r'C:\Users\sappi\OneDrive\Área de Trabalho\SCRIPS\Manutencao-Windows-v7.11.1\Tests'
scr = r'C:\Users\sappi\AppData\Local\Temp\claude\C--Users-sappi-OneDrive--rea-de-Trabalho-SCRIPS\78653eaf-fa9b-4b18-bf4f-b2d3918cdc94\scratchpad'
src = io.open(base + r'\Invoke-TestesRevisao7110.ps1', encoding='utf-8-sig', newline='').read()
assert '\r\n' in src
linhas = src.split('\r\n')
# cabeçalho + fixturas: linhas 1..294 (até antes do separador do grupo Q1)
assert linhas[294].startswith('# ====='), linhas[294]
cab = linhas[:294]

def troca(lista, velho, novo, n=1):
    txt = '\r\n'.join(lista)
    c = txt.count(velho)
    if c != n:
        sys.exit('esperado %d ocorrência(s) de %r, achou %d' % (n, velho, c))
    return txt.replace(velho, novo).split('\r\n')

# bloco de ajuda
ini = cab.index('<#'); fim = cab.index('#>')
ajuda = '''<#
.SYNOPSIS
    Suíte da 7.11.1: defeitos encontrados na revalidação da 7.11.0 (D1–D5),
    paridade com a 7.11.0 e release.

.DESCRIPTION
    Grupos:
      D1  último uso (LastUseTime) AUSENTE nas duas leituras não é "perfil
          alterado": a decisão sustentada pelo LastLogon da conta local (ou pela
          atividade no AD) volta a ser executável; mudança real continua abortando;
      D2  perfil que já não existia antes de qualquer efeito (provedor, pasta,
          ProfileList e, nas regras que a removem, a conta) => "Já ausente"
          (sucesso idempotente), nunca "abortado — preservado";
      D3  texto do módulo da seleção sem backup com já ausentes / efeito não
          confirmado, como o das políticas;
      D4  tabela de resultado do console com rótulo próprio para as ações da
          7.10/7.11 (nunca "AUTORIZADO" para um alvo executado);
      D5  retenção dos logs alcança o relatório HTML da ferramenta (e as sobras
          .tmp de publicação);
      V   paridade com a 7.11.0 (funções, assinaturas, constantes e estrutura);
      A   release 7.11.1 (versão, contrato público, documentação, gate, mutações).
    Dependências SIMULADAS (AD, perfis, contas, processos, Registro, relógio);
    arquivos só na pasta temporária da suíte. Nenhum DC real é consultado,
    nenhum perfil ou conta real é tocado, nenhuma telemetria é enviada.

.EXAMPLE
    .\\Invoke-TestesRevisao7111.ps1
    .\\Invoke-TestesRevisao7111.ps1 -ScriptPath <7.11.0>\\Manutencao-Windows.ps1 -Grupos D1,D2,D3,D4,D5   # controle negativo
#>'''.replace('\\\\', '\\').split('\n')
cab = cab[:ini] + ajuda + cab[fim + 1:]

cab = troca(cab, "[string[]]$Grupos = @('Q1', 'Q2', 'Q3', 'Q4', 'Q5', 'Q6', 'Q7', 'R', 'P', 'V', 'A'),", "[string[]]$Grupos = @('D1', 'D2', 'D3', 'D4', 'D5', 'V', 'A'),")
cab = troca(cab, "$Script:H.Suite = 'Revisao7110'", "$Script:H.Suite = 'Revisao7111'")
cab = troca(cab, "Set-ExecucaoSuite -Disponiveis @('Q1', 'Q2', 'Q3', 'Q4', 'Q5', 'Q6', 'Q7', 'R', 'P', 'V', 'A')", "Set-ExecucaoSuite -Disponiveis @('D1', 'D2', 'D3', 'D4', 'D5', 'V', 'A')")
cab = troca(cab, "Initialize-Sandbox -Rotulo 'mw7110'", "Initialize-Sandbox -Rotulo 'mw7111'")
cab = troca(cab, "$Script:Estado.RunId = 'TESTE0007110'", "$Script:Estado.RunId = 'TESTE0007111'")
cab = troca(cab, "# ---- fixturas da seleção (copiadas da Revisao7101, que as trouxe da Revisao7100/790: mesma base fictícia, espiões e operador) ----",
            "# ---- fixturas da seleção (copiadas da Revisao7110, que as trouxe da Revisao7101/7100/790: mesma base fictícia, espiões e operador) ----")
# insumos: os da 7.11.0 no lugar dos da 7.10.1
cab = troca(cab, "# ---- insumos da 7.10.1 (dados conferidos, não instruções) ---------------------------",
            "# ---- insumos da 7.11.0 (dados conferidos, não instruções) ---------------------------")
cab = troca(cab, "# código da FONTE da 7.10.1 medido como \"antes\" (Get-HashCodigo da entrada + manifesto + módulo)\r\n$Script:CodigoV7101T = '77B849052C12008A6743915245CDF28E08E0034284699A972B3B7A172A84E025'",
            "# código da FONTE da 7.11.0 (Get-HashCodigo da entrada + manifesto + módulo) e SHA-256 do ZIP entregue\r\n$Script:CodigoV7110T = 'C8B69A0C17B14DF98C5814ED5C5190E4305B3F6DBF1687EA6B107C379425816B'\r\n$Script:ZipV7110T = '5C1722801A90F3D315AB5A24C4116CE14B005A6026EF9BDBE1F8719B4F1656F6'")
cab = troca(cab, "# arquivos do módulo da 7.10.1, na ordem de carga (a 7.11.0 não acrescenta nem remove arquivos)\r\n$Script:ArquivosModulo7101T = @(",
            "# arquivos do módulo da 7.11.0, na ordem de carga (a 7.11.1 não acrescenta nem remove arquivos)\r\n$Script:ArquivosModulo7110T = @(")
cab = troca(cab, "# ---- auxiliares próprios da 7.10 ------------------------------------------------------", "# ---- auxiliares da 7.10 (trazidos da Revisao7110) ------------------------------------")

corpo = io.open(scr + r'\s7111-corpo.ps1', encoding='utf-8', newline='').read().replace('\r\n', '\n').split('\n')
while corpo and corpo[-1] == '':
    corpo.pop()
rodape = ['', '# =============================================================================',
          '# os dublês da fixtura saem ANTES do relatório (Get-FileHash do 5.1 chama Test-Path -PathType Container)',
          'Reset-TodosMocks', 'Remove-SandboxTmp', 'exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)']
todo = cab + [''] + corpo + rodape
texto = '\r\n'.join(todo) + '\r\n'
assert 'Revisao7110' not in texto.replace('Revisao7110, que', '').replace('trazidos da Revisao7110', ''), 'sobrou referência à 7110'
io.open(base + r'\Invoke-TestesRevisao7111.ps1', 'w', encoding='utf-8-sig', newline='').write(texto)
print('linhas:', len(todo))
