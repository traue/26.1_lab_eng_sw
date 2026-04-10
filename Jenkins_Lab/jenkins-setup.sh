#!/bin/bash
# =============================================================================
# jenkins-setup.sh
# Instalação do Jenkins LTS em Ubuntu 22.04/24.04 (EC2)
# Inclui: Java 21 (build do LabFlow), Maven 3.9, Docker (para builds)
# Porta padrão: 8080
# =============================================================================

set -e

echo "========================================="
echo " Instalação do Jenkins - Início"
echo "========================================="

# 1. Atualizar pacotes do sistema
echo "[1/8] Atualizando pacotes do sistema..."
sudo apt update -y && sudo apt upgrade -y

# 2. Instalar dependências
echo "[2/8] Instalando dependências..."
sudo apt install -y fontconfig ca-certificates curl gnupg lsb-release git wget unzip

# 3. Instalar Java 21 (requisito do LabFlow — Spring Boot 3.2 + Java 21)
#    Jenkins LTS funciona perfeitamente com Java 21
echo "[3/8] Instalando Java 21 (JDK completo para compilação)..."
sudo apt install -y openjdk-21-jdk
java -version
echo "JAVA_HOME=$(dirname $(dirname $(readlink -f $(which java))))"

# 4. Instalar Maven 3.9
echo "[4/8] Instalando Maven..."
sudo apt install -y maven
mvn --version

# 5. Instalar Docker (para builds de imagens Docker no pipeline)
echo "[5/8] Instalando Docker..."
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt update -y
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

# 6. Adicionar repositório oficial do Jenkins
echo "[6/8] Adicionando repositório do Jenkins..."
sudo mkdir -p /etc/apt/keyrings

sudo wget -O /etc/apt/keyrings/jenkins-keyring.asc \
  https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key

echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc]" \
  https://pkg.jenkins.io/debian-stable binary/ | \
  sudo tee /etc/apt/sources.list.d/jenkins.list > /dev/null

# 7. Instalar Jenkins
echo "[7/8] Instalando Jenkins..."
sudo apt update -y
sudo apt install -y jenkins

# Adicionar Jenkins ao grupo docker (para executar builds Docker)
sudo usermod -aG docker jenkins

# 8. Habilitar e iniciar o serviço
echo "[8/8] Habilitando e iniciando o Jenkins..."
sudo systemctl daemon-reload
sudo systemctl enable jenkins
sudo systemctl start jenkins

# Aguardar Jenkins iniciar completamente
echo "Aguardando Jenkins iniciar (pode levar até 60s)..."
sleep 30

echo ""
echo "========================================="
echo " Jenkins instalado com sucesso!"
echo "========================================="
echo ""
echo "Ferramentas instaladas:"
echo "  Java:   $(java -version 2>&1 | head -1)"
echo "  Maven:  $(mvn --version 2>&1 | head -1)"
echo "  Docker: $(docker --version)"
echo ""
echo "Status do serviço:"
sudo systemctl status jenkins --no-pager
echo ""
echo "Senha inicial de administrador:"
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
echo ""
echo ""
echo "Acesse: http://<IP_PUBLICO_EC2>:8080"
echo ""
echo "IMPORTANTE: Certifique-se de que o Security Group"
echo "da EC2 permite tráfego na porta 8080 (TCP)."
echo "========================================="