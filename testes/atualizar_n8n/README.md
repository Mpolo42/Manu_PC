# Testes do atualizar_n8n.bat

Bateria automática que executa o `atualizar_n8n.bat` contra ferramentas falsas
(docker, wsl, winget, powershell, netsh…). Nada é instalado, nenhuma
configuração do Windows é alterada e nenhum container de verdade é tocado.

## Como rodar

No Git Bash, a partir da raiz do repositório:

```bash
bash testes/atualizar_n8n/rodar_testes.sh
```

- Só um grupo de cenários (o filtro é uma expressão regular aplicada ao nome):
  `bash testes/atualizar_n8n/rodar_testes.sh "" "backup|restaurar"`
- Outro arquivo: `bash testes/atualizar_n8n/rodar_testes.sh caminho/do/script.bat`
- Máquina lenta, menos cenários ao mesmo tempo:
  `PARTES=2 bash testes/atualizar_n8n/rodar_testes.sh`

Requisitos: Git for Windows (Git Bash) e o .NET Framework 4, cujo `csc.exe` já
vem no Windows 10 e 11. A bateria leva alguns minutos. Na tela aparecem só as
falhas e o resumo; o registro completo fica em
`%LOCALAPPDATA%\atualizar_n8n_testes\resultado.txt`.

## Como funciona

| Arquivo | Papel |
|---|---|
| `rodar_testes.sh` | Checagem estática, compila o simulador, roda os cenários em paralelo e resume |
| `static_check.sh` | Confere CRLF, caracteres fora do ASCII, tamanho das linhas, rótulos usados e definidos, linhas `rem` perigosas |
| `tests.sh` | Os cenários (`t_*`): monta a máquina falsa, executa o script e confere a saída, o código de saída e as chamadas feitas |
| `shim.cs` | Um `.exe` que, copiado como `docker.exe`, `wsl.exe` etc., executa `mocks\<nome>.sh` com os mesmos argumentos |
| `runner.cmd` | Troca `ProgramFiles`, `TEMP`, `APPDATA` e `PATH`, e se recusa a rodar se alguma ferramenta capaz de alterar a máquina não estiver substituída |
| `mocks\*.sh` | As ferramentas falsas. O estado de cada cenário fica em arquivos (`state\`) e cada chamada é registrada em `calls.log` |

Programas reais usados pela bateria: `cmd`, `findstr`, `choice`, `tar` e
`forfiles`, sempre em pastas de teste.

Para criar um cenário, copie um `t_*` parecido em `tests.sh`. As funções `flag`
e `val` ligam comportamentos das ferramentas falsas (por exemplo
`flag fail_pull` faz o `docker pull` falhar), e `expect_out`, `expect_call` e
`expect_seq` conferem o resultado.

## Roteiro de teste real

A bateria não substitui um teste na máquina de verdade. Depois de reiniciar o
Windows pela opção **Reiniciar** do menu Iniciar:

| # | Como testar | Resultado esperado |
|---|---|---|
| CT-01 | `atualizar_n8n.bat /verificar` | Nenhum impedimento; nada é alterado |
| CT-02 | Rodar o script (duplo clique) | Docker Desktop inicia, o n8n é criado e http://localhost:5678 abre |
| CT-03 | Rodar o script de novo | "JA ESTA ATUALIZADO"; o container não é recriado |
| CT-04 | Em outro computador ou celular da mesma rede, abrir o endereço "Na rede" mostrado pelo script | Tela do n8n; regra "n8n - porta 5678" no firewall do Windows. Numa rede marcada como Pública, o script avisa e o acesso só funciona depois de marcá-la como Privada |
| CT-05 | `atualizar_n8n.bat /backup` | `.zip` novo em `C:\Temp\n8n_backups` e o n8n volta a rodar |
| CT-06 | Em outra máquina, ou com `PASTA_DADOS` apontando para uma pasta vazia: `atualizar_n8n.bat /restaurar caminho\do\backup.zip` | Workflows e credenciais do backup aparecem no n8n |
| CT-07 | Reiniciar o Windows e esperar | O Docker Desktop abre sozinho e o n8n volta a responder |
| CT-08 | Abrir `logs\atualizar_n8n_AAAA-MM-DD.log`, ao lado do script | Uma entrada por execução, com início, validação e código de saída |
| CT-09 | Em uma máquina sem Docker, rodar o script | O Docker Desktop é instalado pela Microsoft Store; na primeira vez o winget pede para aceitar os termos da Store (responder `Y`) |
| CT-10 | Mudar `PASTA_DADOS` para uma pasta nova e vazia (ex.: `C:\n8n\dados`) e rodar o script | O script recusa e mostra os comandos para copiar os dados; depois da cópia, o container passa a usar a pasta nova com os workflows de antes |
