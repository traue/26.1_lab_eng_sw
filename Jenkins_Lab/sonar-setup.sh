#!/bin/bash
# =============================================================================
# sonar-setup.sh
# Instalação do SonarQube Community Build 26.x em Ubuntu 22.04/24.04 (EC2)
# Porta padrão: 9000
# Requisitos mínimos: t3.medium (2 vCPUs, 4GB RAM)
# =============================================================================

set -e

echo "========================================="
echo " Instalação do SonarQube - Início"
echo "========================================="

# -------------------------------------------------------
# 1. Ajustes de Kernel e Limites (requisitos do SonarQube)
# -------------------------------------------------------
echo "[1/8] Configurando parâmetros de kernel e limites..."

# Backup dos arquivos originais
sudo cp /etc/sysctl.conf /root/sysctl.conf_backup 2>/dev/null || true
sudo cp /etc/security/limits.conf /root/sec_limit.conf_backup 2>/dev/null || true

# Parâmetros de kernel (vm.max_map_count é obrigatório para Elasticsearch)
sudo tee -a /etc/sysctl.conf > /dev/null <<EOT
vm.max_map_count=524288
fs.file-max=131072
EOT
sudo sysctl -p

# Limites para o usuário sonarqube
sudo tee -a /etc/security/limits.conf > /dev/null <<EOT
sonarqube   -   nofile   131072
sonarqube   -   nproc    8192
EOT

# -------------------------------------------------------
# 2. Instalar Java 21 (requisito do SonarQube 26.x)
# -------------------------------------------------------
echo "[2/8] Instalando Java 21..."
sudo apt update -y && sudo apt upgrade -y
sudo apt install -y openjdk-21-jdk wget unzip curl gnupg2 lsb-release
java -version

# -------------------------------------------------------
# 3. Instalar e configurar PostgreSQL
# -------------------------------------------------------
echo "[3/8] Instalando PostgreSQL..."
sudo apt install -y postgresql postgresql-contrib

sudo systemctl enable postgresql
sudo systemctl start postgresql

echo "[4/8] Configurando banco de dados do SonarQube..."
# Criar usuário e banco de dados para o SonarQube
sudo -i -u postgres psql -c "CREATE USER sonar WITH ENCRYPTED PASSWORD 'sonar_lab_2026';" 2>/dev/null || \
  sudo -i -u postgres psql -c "ALTER USER sonar WITH ENCRYPTED PASSWORD 'sonar_lab_2026';"
sudo -i -u postgres psql -c "CREATE DATABASE sonarqube OWNER sonar;" 2>/dev/null || true
sudo -i -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE sonarqube TO sonar;"

sudo systemctl restart postgresql

# -------------------------------------------------------
# 4. Baixar e instalar SonarQube Community Build 26.x
# -------------------------------------------------------
echo "[5/8] Baixando SonarQube Community Build 26.3..."
SONAR_VERSION="26.3.0.120487"
SONAR_ZIP="sonarqube-${SONAR_VERSION}.zip"
SONAR_URL="https://binaries.sonarsource.com/Distribution/sonarqube/${SONAR_ZIP}"

cd /tmp
sudo wget -q "$SONAR_URL" -O "$SONAR_ZIP"
sudo unzip -o "$SONAR_ZIP" -d /opt/
sudo mv /opt/sonarqube-${SONAR_VERSION} /opt/sonarqube

# -------------------------------------------------------
# 5. Criar usuário e configurar permissões
# -------------------------------------------------------
echo "[6/8] Criando usuário 'sonarqube'..."
if ! id "sonarqube" &>/dev/null; then
  sudo groupadd sonarqube 2>/dev/null || true
  sudo useradd -r -g sonarqube -d /opt/sonarqube -s /bin/bash sonarqube
fi
sudo chown -R sonarqube:sonarqube /opt/sonarqube

# -------------------------------------------------------
# 6. Configurar SonarQube
# -------------------------------------------------------
echo "[7/8] Configurando SonarQube..."
sudo cp /opt/sonarqube/conf/sonar.properties /root/sonar.properties_backup

sudo tee /opt/sonarqube/conf/sonar.properties > /dev/null <<EOT
# Configuração do Banco de Dados
sonar.jdbc.username=sonar
sonar.jdbc.password=sonar_lab_2026
sonar.jdbc.url=jdbc:postgresql://localhost:5432/sonarqube

# Configuração do Servidor Web
sonar.web.host=0.0.0.0
sonar.web.port=9000
sonar.web.javaAdditionalOpts=-server

# Configuração do Elasticsearch
sonar.search.javaOpts=-Xmx512m -Xms512m -XX:MaxDirectMemorySize=256m -XX:+HeapDumpOnOutOfMemoryError

# Logs
sonar.log.level=INFO
sonar.path.logs=logs
EOT

# -------------------------------------------------------
# 7. Criar serviço systemd
# -------------------------------------------------------
echo "[8/8] Criando serviço systemd e iniciando..."
sudo tee /etc/systemd/system/sonarqube.service > /dev/null <<EOT
[Unit]
Description=SonarQube service
After=syslog.target network.target postgresql.service

[Service]
Type=forking
ExecStart=/opt/sonarqube/bin/linux-x86-64/sonar.sh start
ExecStop=/opt/sonarqube/bin/linux-x86-64/sonar.sh stop
User=sonarqube
Group=sonarqube
Restart=always
LimitNOFILE=131072
LimitNPROC=8192

[Install]
WantedBy=multi-user.target
EOT

sudo systemctl daemon-reload
sudo systemctl enable sonarqube
sudo systemctl start sonarqube

# Aguardar SonarQube iniciar (pode levar 2-3 minutos)
echo ""
echo "Aguardando SonarQube iniciar (pode levar até 3 minutos)..."
sleep 60

echo ""
echo "========================================="
echo " SonarQube instalado com sucesso!"
echo "========================================="
echo ""
echo "Status do serviço:"
sudo systemctl status sonarqube --no-pager
echo ""
echo "Credenciais padrão:"
echo "  Usuário: admin"
echo "  Senha:   admin"
echo "  (Será solicitada alteração no primeiro login)"
echo ""
echo "Acesse: http://<IP_PUBLICO_EC2>:9000"
echo ""
echo "IMPORTANTE: Certifique-se de que o Security Group"
echo "da EC2 permite tráfego na porta 9000 (TCP)."
echo ""
echo "Caso o SonarQube não inicie, verifique os logs:"
echo "  sudo tail -100 /opt/sonarqube/logs/sonar.log"
echo "  sudo tail -100 /opt/sonarqube/logs/web.log"
echo "  sudo tail -100 /opt/sonarqube/logs/es.log"
echo "========================================="