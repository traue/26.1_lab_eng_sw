#!/bin/bash
# =============================================================================
# nexus-setup.sh
# Instalação do Nexus Repository Manager 3 em Ubuntu 22.04/24.04 (EC2)
# Porta padrão: 8081
# =============================================================================

set -e

echo "========================================="
echo " Instalação do Nexus - Início"
echo "========================================="

# 1. Atualizar pacotes do sistema
echo "[1/7] Atualizando pacotes do sistema..."
sudo apt update -y && sudo apt upgrade -y

# 2. Instalar dependências (Java 21 já vem embutido no bundle desde Nexus 3.78+)
echo "[2/7] Instalando dependências..."
sudo apt install -y wget
echo "Nota: Java 21 JDK já está incluído no bundle do Nexus 3.78+"

# 3. Criar diretórios e baixar Nexus
echo "[3/7] Baixando Nexus Repository Manager..."
sudo mkdir -p /opt/nexus
sudo mkdir -p /tmp/nexus
cd /tmp/nexus

NEXUS_URL="https://download.sonatype.com/nexus/3/latest-linux-x86_64.tar.gz"
sudo wget "$NEXUS_URL" -O nexus.tar.gz

# 4. Extrair e instalar
echo "[4/7] Extraindo Nexus..."
sudo tar xzf nexus.tar.gz -C /opt/nexus/

# Identificar o diretório extraído (nexus-3.x.x-xx)
NEXUS_DIR=$(ls -d /opt/nexus/nexus-3* 2>/dev/null | head -1)
if [ -z "$NEXUS_DIR" ]; then
  echo "ERRO: Diretório do Nexus não encontrado após extração!"
  exit 1
fi
NEXUS_DIR_NAME=$(basename "$NEXUS_DIR")
echo "Diretório do Nexus: $NEXUS_DIR_NAME"

# Limpeza
sudo rm -f /tmp/nexus/nexus.tar.gz

# 5. Criar usuário nexus
echo "[5/7] Criando usuário 'nexus'..."
if ! id "nexus" &>/dev/null; then
  sudo useradd -r -m -d /opt/nexus -s /bin/bash nexus
fi
sudo chown -R nexus:nexus /opt/nexus

# Configurar para rodar como usuário nexus
echo 'run_as_user="nexus"' | sudo tee /opt/nexus/$NEXUS_DIR_NAME/bin/nexus.rc > /dev/null

# 6. Criar serviço systemd
echo "[6/7] Criando serviço systemd..."
sudo tee /etc/systemd/system/nexus.service > /dev/null <<EOT
[Unit]
Description=Nexus Repository Manager
After=network.target

[Service]
Type=forking
LimitNOFILE=65536
ExecStart=/opt/nexus/$NEXUS_DIR_NAME/bin/nexus start
ExecStop=/opt/nexus/$NEXUS_DIR_NAME/bin/nexus stop
User=nexus
Group=nexus
Restart=on-abort
TimeoutSec=600

[Install]
WantedBy=multi-user.target
EOT

# 7. Iniciar Nexus
echo "[7/7] Iniciando Nexus..."
sudo systemctl daemon-reload
sudo systemctl enable nexus
sudo systemctl start nexus

# Aguardar Nexus iniciar (pode levar 2-3 minutos)
echo "Aguardando Nexus iniciar (pode levar até 3 minutos)..."
sleep 60

echo ""
echo "========================================="
echo " Nexus instalado com sucesso!"
echo "========================================="
echo ""
echo "Status do serviço:"
sudo systemctl status nexus --no-pager
echo ""
echo "Senha inicial de admin:"
if [ -f /opt/nexus/sonatype-work/nexus3/admin.password ]; then
  sudo cat /opt/nexus/sonatype-work/nexus3/admin.password
  echo ""
else
  echo "(Arquivo de senha ainda não foi criado."
  echo " Aguarde mais alguns minutos e execute:"
  echo " sudo cat /opt/nexus/sonatype-work/nexus3/admin.password)"
fi
echo ""
echo "Acesse: http://<IP_PUBLICO_EC2>:8081"
echo ""
echo "IMPORTANTE: Certifique-se de que o Security Group"
echo "da EC2 permite tráfego na porta 8081 (TCP)."
echo "========================================="
