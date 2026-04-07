#!/bin/bash
# =============================================================================
#  install-sonarqube.sh — SonarQube Community no Amazon Linux 2023
# =============================================================================
#  Execute como root ou com sudo:
#    chmod +x install-sonarqube.sh
#    sudo bash install-sonarqube.sh
#
#  Ao final:
#    - SonarQube responde em http://localhost:9000
#    - Nginx em porta 80 faz proxy para 9000
#    - Login inicial: admin / admin (troque na primeira entrada)
#
#  ATENÇÃO: SonarQube requer no mínimo 2 GB de RAM.
#           Use t3.medium ou superior.
# =============================================================================
set -euo pipefail

SONAR_VERSION="10.5.1.90531"
SONAR_HOME="/opt/sonarqube"
SONAR_USER="sonarqube"

echo "=========================================="
echo " Instalando SonarQube ${SONAR_VERSION}"
echo " Amazon Linux 2023"
echo "=========================================="

# ── 1. Pré-requisitos de sistema ─────────────────────────────────────────────
echo "[1/8] Configurando pré-requisitos do sistema..."

# SonarQube requer esses limites de kernel
sysctl -w vm.max_map_count=524288
sysctl -w fs.file-max=131072

cat >> /etc/sysctl.conf << 'EOF'
vm.max_map_count=524288
fs.file-max=131072
EOF

cat >> /etc/security/limits.conf << 'EOF'
sonarqube  -  nofile   131072
sonarqube  -  nproc    8192
EOF

# ── 2. Atualizar e instalar dependências ──────────────────────────────────────
echo "[2/8] Instalando dependências..."
dnf update -y
dnf install -y \
    java-17-amazon-corretto \
    java-17-amazon-corretto-devel \
    unzip \
    wget \
    curl \
    nginx \
    postgresql15 \
    postgresql15-server

# ── 3. Configurar PostgreSQL para SonarQube ───────────────────────────────────
echo "[3/8] Configurando PostgreSQL..."

# Inicializar banco de dados
postgresql-setup --initdb

# Configurar autenticação md5
PG_HBA="/var/lib/pgsql/data/pg_hba.conf"
if [ -f "${PG_HBA}" ]; then
    sed -i 's/ident$/md5/g' "${PG_HBA}"
    sed -i 's/peer$/md5/g'  "${PG_HBA}"
fi

systemctl enable postgresql
systemctl start postgresql

# Criar banco e usuário para SonarQube
sudo -u postgres psql << 'SQL'
CREATE USER sonarqube WITH PASSWORD 'sonarqube';
CREATE DATABASE sonarqube OWNER sonarqube;
GRANT ALL PRIVILEGES ON DATABASE sonarqube TO sonarqube;
SQL

echo "Banco PostgreSQL criado para SonarQube"

# ── 4. Criar usuário sonarqube ────────────────────────────────────────────────
echo "[4/8] Criando usuário sonarqube..."
if ! id -u ${SONAR_USER} &>/dev/null; then
    useradd -r -m -d ${SONAR_HOME} -s /bin/bash ${SONAR_USER}
fi

# ── 5. Baixar e instalar SonarQube ────────────────────────────────────────────
echo "[5/8] Baixando SonarQube ${SONAR_VERSION}..."
cd /opt

SONAR_ZIP="sonarqube-${SONAR_VERSION}.zip"
if [ ! -f "/opt/${SONAR_ZIP}" ]; then
    wget -q --show-progress \
        "https://binaries.sonarsource.com/Distribution/sonarqube/${SONAR_ZIP}" \
        -O "/opt/${SONAR_ZIP}"
fi

echo "Descompactando..."
unzip -q "/opt/${SONAR_ZIP}" -d /opt
mv /opt/sonarqube-${SONAR_VERSION} ${SONAR_HOME} 2>/dev/null || true

chown -R ${SONAR_USER}:${SONAR_USER} ${SONAR_HOME}

# ── 6. Configurar SonarQube ───────────────────────────────────────────────────
echo "[6/8] Configurando SonarQube..."

SONAR_PROPS="${SONAR_HOME}/conf/sonar.properties"

# Banco de dados
echo "" >> "${SONAR_PROPS}"
echo "# ==== Configuração do banco de dados ====" >> "${SONAR_PROPS}"
cat >> "${SONAR_PROPS}" << 'EOF'
sonar.jdbc.username=sonarqube
sonar.jdbc.password=sonarqube
sonar.jdbc.url=jdbc:postgresql://localhost/sonarqube
EOF

# JVM — ajuste de memória
SONAR_WRAPPER="${SONAR_HOME}/conf/wrapper.conf"
sed -i 's/wrapper.java.maxmemory=.*/wrapper.java.maxmemory=1024/' "${SONAR_WRAPPER}" || true

# Porta
echo "" >> "${SONAR_PROPS}"
echo "sonar.web.port=9000" >> "${SONAR_PROPS}"

# ── 7. Criar serviço systemd ──────────────────────────────────────────────────
echo "[7/8] Criando serviço systemd..."
cat > /etc/systemd/system/sonarqube.service << EOF
[Unit]
Description=SonarQube service
After=syslog.target network.target postgresql.service

[Service]
Type=forking
ExecStart=${SONAR_HOME}/bin/linux-x86-64/sonar.sh start
ExecStop=${SONAR_HOME}/bin/linux-x86-64/sonar.sh stop
ExecReload=${SONAR_HOME}/bin/linux-x86-64/sonar.sh restart
User=${SONAR_USER}
Group=${SONAR_USER}
Restart=on-failure
StandardOutput=journal
StandardError=journal
LimitNOFILE=131072
LimitNPROC=8192
TimeoutStartSec=300

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable sonarqube

# ── Configurar Nginx (porta 80 → 9000) ────────────────────────────────────────
echo "[8/8] Configurando Nginx (porta 80 → 9000)..."
cat > /etc/nginx/conf.d/sonarqube.conf << 'EOF'
# SonarQube — proxy reverso na porta 80

server {
    listen 80;
    server_name _;

    access_log /var/log/nginx/sonarqube_access.log;
    error_log  /var/log/nginx/sonarqube_error.log;

    client_max_body_size 50m;
    proxy_read_timeout   300s;
    proxy_connect_timeout 300s;
    proxy_send_timeout   300s;

    location / {
        proxy_pass         http://127.0.0.1:9000;
        proxy_set_header   Host              $host;
        proxy_set_header   X-Real-IP         $remote_addr;
        proxy_set_header   X-Forwarded-For   $proxy_add_x_forwarded_for;
        proxy_set_header   X-Forwarded-Proto $scheme;
    }
}
EOF

rm -f /etc/nginx/conf.d/default.conf
nginx -t
systemctl enable nginx
systemctl restart nginx

# ── Iniciar SonarQube ─────────────────────────────────────────────────────────
echo "Iniciando SonarQube..."
systemctl start sonarqube

echo ""
echo "=========================================="
echo " Instalação concluída!"
echo "=========================================="
echo ""
echo " SonarQube está iniciando (pode levar 2-5 minutos)..."
echo ""
echo " Acompanhe com:"
echo "   sudo journalctl -u sonarqube -f"
echo "   sudo tail -f ${SONAR_HOME}/logs/sonar.log"
echo "   sudo tail -f ${SONAR_HOME}/logs/web.log"
echo ""
echo " Acesso:"
echo "   Interface Web : http://<IP-PÚBLICO>    (porta 80)"
echo "   Direto        : http://localhost:9000"
echo ""
echo " Credenciais iniciais: admin / admin"
echo " ⚠️  Troque a senha no primeiro acesso!"
echo ""
echo "=========================================="

echo "Aguardando SonarQube iniciar..."
for i in $(seq 1 60); do
    if curl -sf http://localhost:9000/api/system/status 2>/dev/null | grep -q "UP\|STARTING"; then
        echo ""
        echo "✅ SonarQube está respondendo!"
        break
    fi
    echo -n "."
    sleep 5
done
