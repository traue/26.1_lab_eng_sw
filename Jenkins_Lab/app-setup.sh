#!/bin/bash
# =============================================================================
# app-setup.sh
# Instalação do servidor de aplicação para o LabFlow (Docker Compose)
# Ubuntu 22.04/24.04 (EC2)
#
# O LabFlow é composto por microsserviços orquestrados via Docker Compose:
#   - auth-service    (porta 8081)
#   - project-service (porta 8082)
#   - review-service  (porta 8083)
#   - frontend/nginx  (porta 3000)
#   - 3x PostgreSQL   (portas 5432-5434, internas)
#   - adminer         (porta 9090)
#
# Portas expostas: 3000 (app), 8081-8083 (APIs), 9090 (adminer)
# =============================================================================

set -e

echo "========================================="
echo " Instalação do App Server (Docker) - Início"
echo "========================================="

# 1. Atualizar pacotes do sistema
echo "[1/5] Atualizando pacotes do sistema..."
sudo apt update -y && sudo apt upgrade -y

# 2. Instalar dependências
echo "[2/5] Instalando dependências..."
sudo apt install -y ca-certificates curl gnupg lsb-release git

# 3. Instalar Docker Engine + Docker Compose Plugin
echo "[3/5] Instalando Docker..."
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt update -y
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

# Adicionar usuário ubuntu ao grupo docker
sudo usermod -aG docker ubuntu

# 4. Verificar instalação
echo "[4/5] Verificando Docker..."
sudo docker --version
sudo docker compose version

# 5. Clonar e subir o LabFlow
echo "[5/5] Clonando e subindo o LabFlow..."
cd /home/ubuntu
if [ ! -d "LabFlow" ]; then
  git clone https://github.com/traue/LabFlow.git
fi
cd LabFlow

# Subir todos os serviços
sudo docker compose up -d --build

echo ""
echo "Aguardando containers iniciarem (pode levar até 3 minutos no primeiro build)..."
sleep 60

echo ""
echo "========================================="
echo " App Server (LabFlow) instalado!"
echo "========================================="
echo ""
echo "Status dos containers:"
sudo docker compose ps
echo ""
echo "URLs de acesso:"
echo "  Frontend (App):      http://<IP_PUBLICO_EC2>:3000"
echo "  auth-service API:    http://<IP_PUBLICO_EC2>:8081"
echo "  project-service API: http://<IP_PUBLICO_EC2>:8082"
echo "  review-service API:  http://<IP_PUBLICO_EC2>:8083"
echo "  Adminer (DB Admin):  http://<IP_PUBLICO_EC2>:9090"
echo ""
echo "Usuários padrão:"
echo "  admin / admin123  (Administrador)"
echo "  prof  / prof1234  (Professor)"
echo ""
echo "IMPORTANTE: Certifique-se de que o Security Group"
echo "da EC2 permite tráfego nas portas:"
echo "  3000 (Frontend), 8081-8083 (APIs), 9090 (Adminer)"
echo ""
echo "Comandos úteis:"
echo "  cd /home/ubuntu/LabFlow"
echo "  sudo docker compose ps          # Status dos containers"
echo "  sudo docker compose logs -f     # Logs em tempo real"
echo "  sudo docker compose down        # Parar (mantém dados)"
echo "  sudo docker compose down -v     # Parar e limpar dados"
echo "  sudo docker compose up -d       # Reiniciar"
echo "========================================="
