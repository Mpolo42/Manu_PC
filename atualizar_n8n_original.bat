@echo off
echo ==========================================
echo Iniciando a atualizacao do n8n...
echo ==========================================
echo.

echo [1/4] Parando o container n8n_digital...
docker stop n8n_digital

echo [2/4] Removendo o container antigo...
docker rm n8n_digital

echo [3/4] Baixando a imagem mais recente do n8n...
docker pull n8nio/n8n

echo [4/4] Iniciando o novo container atualizado...
docker run -d --name n8n_digital -p 5678:5678 -v "C:\Temp\n8n:/home/node/.n8n" --restart unless-stopped -e TZ=America/Fortaleza n8nio/n8n

echo.
echo ==========================================
echo Atualizacao concluida com sucesso!
echo Acesse http://localhost:5678 no seu navegador.
echo ==========================================
pause
