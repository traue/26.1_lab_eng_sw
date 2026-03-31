#!/bin/bash

set -e

echo "Atualizando pacotes..."
sudo apt update

echo "Instalando dependências..."
sudo apt install -y fontconfig ca-certificates curl gnupg

# Java (use 21 se possível, senão 17)
echo "Instalando Java..."
sudo apt install -y openjdk-21-jre || sudo apt install -y openjdk-17-jre

echo "Adicionando chave do Jenkins (2026)..."
sudo mkdir -p /etc/apt/keyrings

curl -fsSL https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key | \
  sudo tee /etc/apt/keyrings/jenkins-keyring.asc > /dev/null

echo "Adicionando repositório do Jenkins..."
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] \
https://pkg.jenkins.io/debian-stable binary/" | \
sudo tee /etc/apt/sources.list.d/jenkins.list > /dev/null

echo "Atualizando repositórios..."
sudo apt update

echo "Instalando Jenkins..."
sudo apt install -y jenkins

echo "Habilitando e iniciando serviço..."
sudo systemctl enable jenkins
sudo systemctl start jenkins

echo "Status do Jenkins:"
sudo systemctl status jenkins --no-pager

echo "Senha inicial:"
sudo cat /var/lib/jenkins/secrets/initialAdminPassword