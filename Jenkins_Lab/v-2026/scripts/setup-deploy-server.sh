#!/bin/bash
# =============================================================================
#  setup-deploy-server.sh — Servidor de Produção (Ubuntu ou Amazon Linux 2023)
# =============================================================================
#  Execute como root ou com sudo:
#    chmod +x setup-deploy-server.sh
#    sudo bash setup-deploy-server.sh
#
#  O que faz:
#    - Instala Docker e Git
#    - Clona o repositório LabFlow em /opt/labflow
#    - Sobe a aplicação com docker compose
#
#  O Jenkins fará deploy via SSH executando:
#    git pull origin main
#    docker compose up -d --build
# =============================================================================
set -euo pipefail

REPO_URL="https://github.com/traue/LabFlow.git"
DEPLOY_DIR="/opt/labflow"
DEPLOY_USER="ec2-user"  # Ubuntu: troque para "ubuntu"

echo "=========================================="
echo " Configurando Servidor de Deploy"
echo "=========================================="

# ── 1. Detectar distro e instalar Docker ──────────────────────────────────────
echo "[1/4] Instalando Docker e Git..."

if command -v apt-get &>/dev/null; then
    # Ubuntu / Debian
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y ca-certificates curl gnupg git
    curl -fsSL https://get.docker.com | sh
    DEPLOY_USER="ubuntu"
elif command -v dnf &>/dev/null; then
    # Amazon Linux 2023
    dnf update -y
    dnf install -y docker git
    DEPLOY_USER="ec2-user"
fi

systemctl enable docker
systemctl start docker
usermod -aG docker ${DEPLOY_USER}

echo "Docker: $(docker --version)"
echo "Git   : $(git --version)"

# ── 2. Instalar Docker Compose plugin ─────────────────────────────────────────
if ! docker compose version &>/dev/null 2>&1; then
    echo "Instalando Docker Compose plugin..."
    COMPOSE_VERSION="v2.27.0"
    mkdir -p /usr/local/lib/docker/cli-plugins
    curl -SL "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64" \
        -o /usr/local/lib/docker/cli-plugins/docker-compose
    chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
fi

echo "Docker Compose: $(docker compose version)"

# ── 3. Clonar repositório LabFlow ─────────────────────────────────────────────
echo "[3/4] Clonando repositório LabFlow..."
if [ -d "${DEPLOY_DIR}/.git" ]; then
    echo "Repositório já existe. Atualizando..."
    cd "${DEPLOY_DIR}"
    git pull origin main
else
    git clone "${REPO_URL}" "${DEPLOY_DIR}"
fi

chown -R ${DEPLOY_USER}:${DEPLOY_USER} "${DEPLOY_DIR}"
echo "Repositório em: ${DEPLOY_DIR}"

# ── 4. Primeira subida da aplicação ───────────────────────────────────────────
echo "[4/4] Subindo LabFlow pela primeira vez..."
cd "${DEPLOY_DIR}"

# Primeiro build pode demorar (download de imagens base + compilação Maven)
docker compose up -d --build

echo ""
echo "=========================================="
echo " Configuração concluída!"
echo "=========================================="
echo ""
echo " Aplicação: http://<IP-PÚBLICO-DESTA-EC2>"
echo ""
echo " Acompanhe os logs:"
echo "   cd ${DEPLOY_DIR} && docker compose logs -f"
echo ""
echo " Status dos containers:"
echo "   docker compose ps"
echo ""
echo "=========================================="
echo " PRÓXIMO PASSO — Jenkins:"
echo " Adicione a chave SSH do Jenkins nesta EC2:"
echo ""
echo "   Na EC2 Jenkins:"
echo "   sudo su - jenkins"
echo "   ssh-keygen -t ed25519 -f ~/.ssh/deploy_key -N ''"
echo "   cat ~/.ssh/deploy_key.pub"
echo ""
echo "   Nesta EC2 (deploy):"
echo "   echo '<chave_publica_acima>' >> ~/.ssh/authorized_keys"
echo "=========================================="
