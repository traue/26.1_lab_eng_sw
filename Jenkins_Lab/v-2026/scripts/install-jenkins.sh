#!/bin/bash
# =============================================================================
#  install-jenkins.sh — Jenkins LTS no Amazon Linux 2023
# =============================================================================
#  Execute como root ou com sudo:
#    chmod +x install-jenkins.sh
#    sudo bash install-jenkins.sh
#
#  Ao final:
#    - Jenkins responde em http://localhost:8080
#    - Nginx em porta 80 faz proxy para 8080
#    - Java 21, Maven 3.9 e Docker instalados
# =============================================================================
set -euo pipefail

JENKINS_HOME="/var/lib/jenkins"

echo "=========================================="
echo " Instalando Jenkins LTS"
echo " Amazon Linux 2023"
echo "=========================================="

# ── 1. Atualizar sistema e instalar pré-requisitos ────────────────────────────
echo "[1/7] Atualizando sistema..."
dnf update -y
dnf install -y \
    java-21-amazon-corretto \
    java-21-amazon-corretto-devel \
    git \
    curl \
    wget \
    nginx \
    unzip

# ── 2. Instalar Maven 3.9 ─────────────────────────────────────────────────────
echo "[2/7] Instalando Maven 3.9..."
MAVEN_VERSION="3.9.7"
MAVEN_DIR="/opt/maven"

if [ ! -d "${MAVEN_DIR}" ]; then
    wget -q "https://dlcdn.apache.org/maven/maven-3/${MAVEN_VERSION}/binaries/apache-maven-${MAVEN_VERSION}-bin.tar.gz" \
        -O /tmp/maven.tar.gz
    mkdir -p ${MAVEN_DIR}
    tar -xzf /tmp/maven.tar.gz -C ${MAVEN_DIR} --strip-components=1
    rm -f /tmp/maven.tar.gz
fi

# Configurar variáveis de ambiente globais
cat > /etc/profile.d/maven.sh << EOF
export JAVA_HOME=/usr/lib/jvm/java-21-amazon-corretto
export M2_HOME=${MAVEN_DIR}
export PATH=\${M2_HOME}/bin:\${JAVA_HOME}/bin:\${PATH}
EOF
chmod +x /etc/profile.d/maven.sh
source /etc/profile.d/maven.sh

echo "Maven instalado: $(mvn --version | head -1)"

# ── 3. Instalar Docker ────────────────────────────────────────────────────────
echo "[3/7] Instalando Docker..."
dnf install -y docker
systemctl enable docker
systemctl start docker

# ── 4. Instalar Jenkins ───────────────────────────────────────────────────────
echo "[4/7] Instalando Jenkins..."
wget -O /etc/yum.repos.d/jenkins.repo \
    https://pkg.jenkins.io/redhat-stable/jenkins.repo
rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key

dnf install -y jenkins

# Configurar Jenkins para usar Java 21
JENKINS_CONFIG="/etc/sysconfig/jenkins"
if [ -f "${JENKINS_CONFIG}" ]; then
    sed -i 's/^JENKINS_JAVA_CMD=.*/JENKINS_JAVA_CMD="\/usr\/bin\/java"/' "${JENKINS_CONFIG}"
fi

# Adicionar jenkins ao grupo docker (necessário para usar Docker no pipeline)
usermod -aG docker jenkins

# ── 5. Aumentar limites de sistema ────────────────────────────────────────────
echo "[5/7] Configurando limites do sistema..."
cat >> /etc/security/limits.conf << 'EOF'
jenkins soft nofile 65536
jenkins hard nofile 65536
EOF

# ── 6. Configurar Nginx como proxy reverso (porta 80 → 8080) ─────────────────
echo "[6/7] Configurando Nginx (porta 80 → 8080)..."
cat > /etc/nginx/conf.d/jenkins.conf << 'EOF'
# Jenkins — proxy reverso na porta 80

upstream jenkins {
    server 127.0.0.1:8080 fail_timeout=0;
}

server {
    listen 80;
    server_name _;

    access_log /var/log/nginx/jenkins_access.log;
    error_log  /var/log/nginx/jenkins_error.log;

    # Jenkins precisa de uploads maiores para plugins e artefatos
    client_max_body_size 100m;
    client_body_timeout  120s;
    proxy_read_timeout   120s;
    proxy_connect_timeout 120s;
    proxy_send_timeout   120s;

    location / {
        proxy_pass         http://jenkins;
        proxy_set_header   Host              $host;
        proxy_set_header   X-Real-IP         $remote_addr;
        proxy_set_header   X-Forwarded-For   $proxy_add_x_forwarded_for;
        proxy_set_header   X-Forwarded-Proto $scheme;

        # Necessário para Jenkins com proxy reverso
        proxy_set_header   X-Forwarded-Host  $host;
        proxy_set_header   X-Forwarded-Port  80;
    }
}
EOF

rm -f /etc/nginx/conf.d/default.conf
nginx -t
systemctl enable nginx
systemctl restart nginx

# ── 7. Iniciar Jenkins ────────────────────────────────────────────────────────
echo "[7/7] Iniciando Jenkins..."
systemctl enable jenkins
systemctl start jenkins

echo ""
echo "=========================================="
echo " Instalação concluída!"
echo "=========================================="
echo ""
echo " Jenkins está iniciando (aguarde ~60 segundos)..."
echo ""
echo " Acompanhe com:"
echo "   sudo journalctl -u jenkins -f"
echo ""
echo " Acesso:"
echo "   Interface Web : http://<IP-PÚBLICO>    (porta 80)"
echo "   Direto        : http://localhost:8080"
echo ""
echo " Senha inicial do admin:"
echo "   sudo cat /var/lib/jenkins/secrets/initialAdminPassword"
echo ""
echo "=========================================="

# Aguardar Jenkins e mostrar senha
echo "Aguardando Jenkins iniciar..."
for i in $(seq 1 24); do
    if curl -sf http://localhost:8080/login > /dev/null 2>&1; then
        echo ""
        echo "✅ Jenkins está no ar!"
        echo ""
        PASSWORD_FILE="${JENKINS_HOME}/secrets/initialAdminPassword"
        if [ -f "${PASSWORD_FILE}" ]; then
            echo ">>> Senha inicial: $(cat ${PASSWORD_FILE})"
        fi
        echo ""
        break
    fi
    echo -n "."
    sleep 5
done

echo ""
echo "Versões instaladas:"
java --version
mvn --version
docker --version
