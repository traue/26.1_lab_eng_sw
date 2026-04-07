# LabFlow — Esteira DevOps
## Jenkins · SonarQube · AWS EC2

> **Guia de aula — Lab de Engenharia de Software**
> Passo a passo completo para integrar o LabFlow em uma pipeline CI/CD
> usando Jenkins e SonarQube em instâncias EC2 separadas.

---

## Índice

1. [Visão Geral](#1-visão-geral)
2. [Infraestrutura — Security Groups](#2-infraestrutura--security-groups)
3. [Instalação dos Servidores](#3-instalação-dos-servidores)
   - 3.1 [SonarQube](#31-sonarqube-ec2-sonarqube)
   - 3.2 [Jenkins](#32-jenkins-ec2-jenkins)
   - 3.3 [Servidor de Deploy](#33-servidor-de-deploy-ec2-deploy)
4. [Configuração do SonarQube](#4-configuração-do-sonarqube)
5. [Configuração do Jenkins](#5-configuração-do-jenkins)
6. [Configuração do GitHub](#6-configuração-do-github)
7. [O Jenkinsfile — Explicado](#7-o-jenkinsfile--explicado)
8. [Primeiro Build](#8-primeiro-build)
9. [Fluxo Completo](#9-fluxo-completo)
10. [Troubleshooting](#10-troubleshooting)

---

## 1. Visão Geral

```
┌──────────────────────────────────────────────────────┐
│           GitHub (repositório LabFlow)                │
│      Webhook → dispara ao push na branch main         │
└──────────────────────┬───────────────────────────────┘
                       │ POST webhook (porta 80)
                       ▼
┌──────────────────────────────────────────────────────┐
│       EC2-Jenkins  (porta 80 via Nginx → 8080)        │
│                                                       │
│  [Checkout] → [Testes] → [SonarQube] → [QualityGate] │
│            → [Deploy SSH]                             │
└───────┬──────────────────────────────────────────────┘
        │ análise (IP privado :9000)      │ SSH deploy
        ▼                                 ▼
┌───────────────────┐          ┌──────────────────────┐
│  EC2-SonarQube    │          │  EC2-Deploy           │
│  porta 80: web    │          │  porta 80: LabFlow    │
│  porta 9000: app  │          │  git pull + compose   │
└───────────────────┘          └──────────────────────┘
```

### Resumo dos componentes

| Instância     | Serviço     | Porta interna | Porta pública (Nginx) |
|--------------|-------------|--------------|----------------------|
| EC2-Jenkins   | Jenkins     | 8080         | **80**               |
| EC2-SonarQube | SonarQube   | 9000         | **80**               |
| EC2-Deploy    | LabFlow App | 80           | **80**               |

> **Porta 80 em todas:** acesso externo somente pela 80 (restrição de rede).
> A comunicação entre EC2s usa IPs privados da VPC nas portas nativas,
> sem restrição, pois trafega dentro da AWS.

### Como o deploy funciona (sem registry)

O Jenkins se conecta via SSH ao servidor de deploy e executa:
```bash
git pull origin main          # baixa o código mais recente
docker compose up -d --build  # reconstrói e recria os containers
docker image prune -f         # limpa imagens antigas
```
As imagens Docker são construídas **dentro do próprio servidor de deploy**.
Não é necessário nenhum registry externo.

---

## 2. Infraestrutura — Security Groups

### EC2-Jenkins — `sg-jenkins`

| Protocolo | Porta | Origem           | Finalidade                    |
|-----------|-------|------------------|-------------------------------|
| TCP       | 22    | Seu IP           | SSH de administração          |
| TCP       | 80    | 0.0.0.0/0        | Acesso web (Nginx → Jenkins)  |
| TCP       | 8080  | sg-sonarqube     | Webhook de retorno do Sonar   |

### EC2-SonarQube — `sg-sonarqube`

| Protocolo | Porta | Origem       | Finalidade                      |
|-----------|-------|--------------|---------------------------------|
| TCP       | 22    | Seu IP       | SSH                             |
| TCP       | 80    | 0.0.0.0/0    | Acesso web (Nginx → SonarQube)  |
| TCP       | 9000  | sg-jenkins   | Jenkins envia análise           |

### EC2-Deploy — `sg-deploy`

| Protocolo | Porta | Origem       | Finalidade                      |
|-----------|-------|--------------|---------------------------------|
| TCP       | 22    | sg-jenkins   | Jenkins faz SSH para deploy     |
| TCP       | 80    | 0.0.0.0/0    | Acesso à aplicação LabFlow      |

---

## 3. Instalação dos Servidores

> **SO recomendado:** Ubuntu 22.04 LTS para todas as instâncias.
> **Tipo:** t3.small para Jenkins e Deploy; t3.medium para SonarQube.

---

### 3.1 SonarQube (EC2-SonarQube)

```bash
# Do seu computador local:
scp -i sua-chave.pem scripts/install-sonarqube.sh ubuntu@<IP-SONAR>:~/

ssh -i sua-chave.pem ubuntu@<IP-SONAR>
chmod +x install-sonarqube.sh
sudo bash install-sonarqube.sh
```

O script instala: Java 17, PostgreSQL 15, SonarQube 10.5, Nginx (porta 80).

Acesse `http://<IP-SONAR>` — login inicial: `admin` / `admin`.
**Troque a senha imediatamente quando solicitado.**

---

### 3.2 Jenkins (EC2-Jenkins)

```bash
scp -i sua-chave.pem scripts/install-jenkins.sh ubuntu@<IP-JENKINS>:~/

ssh -i sua-chave.pem ubuntu@<IP-JENKINS>
chmod +x install-jenkins.sh
sudo bash install-jenkins.sh
```

O script instala: Java 21, Maven 3.9, Docker, Jenkins LTS, Nginx (porta 80).

```bash
# Senha inicial:
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```

Acesse `http://<IP-JENKINS>` e siga o assistente.

---

### 3.3 Servidor de Deploy (EC2-Deploy)

```bash
scp -i sua-chave.pem scripts/setup-deploy-server.sh ubuntu@<IP-DEPLOY>:~/

ssh -i sua-chave.pem ubuntu@<IP-DEPLOY>
chmod +x setup-deploy-server.sh
sudo bash setup-deploy-server.sh
```

O script: instala Docker, clona o LabFlow em `/opt/labflow` e sobe a
aplicação pela primeira vez com `docker compose up --build`.

Acesse `http://<IP-DEPLOY>` — o LabFlow já deve estar rodando.

---

## 4. Configuração do SonarQube

Acesse `http://<IP-SONAR>` com `admin`.

### 4.1 Criar projeto

1. **Projects** → **Create project** → **Manually**
2. **Project display name:** `LabFlow`
3. **Project key:** `labflow`  ← _exatamente este valor_
4. Clicar **Set up** → **With Jenkins** → **Other**

### 4.2 Gerar token de autenticação

1. **Administration** → **Security** → **Users** → usuário `admin` → **Tokens**
2. **Generate Token**:
   - **Name:** `jenkins-token`
   - **Type:** `Global Analysis Token`
3. **Copiar o token** — aparece apenas uma vez.

### 4.3 Configurar webhook de retorno (Quality Gate)

O Quality Gate funciona porque o SonarQube notifica o Jenkins após a análise.

1. **Administration** → **Configuration** → **Webhooks** → **Create**
2. Preencher:
   - **Name:** `Jenkins`
   - **URL:** `http://<IP-PRIVADO-JENKINS>:8080/sonarqube-webhook/`
     > Use o **IP privado** da EC2 Jenkins (comunicação interna à VPC).
3. Clicar **Create**

---

## 5. Configuração do Jenkins

Acesse `http://<IP-JENKINS>`.

### 5.1 Instalação inicial

1. Cole a senha do `initialAdminPassword`
2. Escolha **Install suggested plugins**
3. Crie o usuário admin

### 5.2 Instalar plugins adicionais

**Manage Jenkins** → **Plugins** → **Available plugins**

| Plugin                    | Para quê                        |
|---------------------------|---------------------------------|
| **SonarQube Scanner**     | Integração com SonarQube        |
| **SSH Agent**             | Deploy via SSH                  |
| **Pipeline: Stage View**  | Visualização do pipeline        |

Marque todos → **Download now and install after restart**.

### 5.3 Configurar ferramentas globais

**Manage Jenkins** → **Tools**

**JDK:**
- **Add JDK** → desmarcar _Install automatically_
- **Name:** `JDK-21`
- **JAVA_HOME:** `/usr/lib/jvm/java-21-amazon-corretto`
  _(ou `/usr/lib/jvm/java-21-openjdk-amd64` se Ubuntu)_

**Maven:**
- **Add Maven** → desmarcar _Install automatically_
- **Name:** `Maven-3.9`
- **MAVEN_HOME:** `/opt/maven`

**SonarQube Scanner:**
- **Add SonarQube Scanner** → marcar _Install automatically_
- **Name:** `SonarScanner`

### 5.4 Configurar servidor SonarQube

**Manage Jenkins** → **System** → seção **SonarQube servers**

1. Marcar **Environment variables**
2. **Add SonarQube**:
   - **Name:** `SonarQube-Server`
   - **Server URL:** `http://<IP-PRIVADO-SONAR>:9000`
3. **Server authentication token** → **Add** → **Jenkins**:
   - **Kind:** `Secret text`
   - **Secret:** _(token gerado no passo 4.2)_
   - **ID:** `sonarqube-token`
4. Selecionar o token no campo de autenticação
5. **Save**

### 5.5 Configurar credencial SSH para o servidor de deploy

Primeiro, gere um par de chaves na EC2 Jenkins:

```bash
# Na EC2 Jenkins:
sudo su - jenkins
ssh-keygen -t ed25519 -f ~/.ssh/deploy_key -N ""
cat ~/.ssh/deploy_key.pub   # ← copie esta saída
```

Adicione a chave pública na EC2 Deploy:

```bash
# Na EC2 Deploy:
echo "<chave-pública-copiada>" >> ~/.ssh/authorized_keys
```

De volta ao Jenkins, adicione a credencial:

**Manage Jenkins** → **Credentials** → **System** → **Global** → **Add Credentials**

- **Kind:** `SSH Username with private key`
- **ID:** `deploy-server-key`  ← _igual ao Jenkinsfile_
- **Username:** `ubuntu` _(ou `ec2-user` se Amazon Linux)_
- **Private Key** → **Enter directly** → cole o conteúdo de `~/.ssh/deploy_key`

### 5.6 Ajustar IPs no Jenkinsfile

Edite o `Jenkinsfile` no repositório LabFlow com os IPs privados reais:

```groovy
environment {
    SONAR_PRIVATE_IP = '10.x.x.x'   // IP privado da EC2 SonarQube
    DEPLOY_SERVER_IP = '10.x.x.x'   // IP privado da EC2 Deploy
}
```

> Para ver os IPs privados: Console AWS → selecione a EC2 → aba **Details**
> → **Private IPv4 address**.

Faça commit e push para a `main`:

```bash
git add Jenkinsfile docker-compose.prod.yml
git commit -m "ci: adiciona pipeline Jenkins"
git push origin main
```

### 5.7 Criar o job Pipeline

1. **New Item** → nome: `LabFlow-Pipeline` → tipo **Pipeline** → **OK**
2. Seção **Build Triggers**: marcar `GitHub hook trigger for GITScm polling`
3. Seção **Pipeline**:
   - **Definition:** `Pipeline script from SCM`
   - **SCM:** `Git`
   - **Repository URL:** `https://github.com/traue/LabFlow.git`
   - **Branch:** `*/main`
   - **Script Path:** `Jenkinsfile`
4. **Save**

---

## 6. Configuração do GitHub

### 6.1 Criar webhook

1. Repositório LabFlow → **Settings** → **Webhooks** → **Add webhook**
2. Preencher:
   - **Payload URL:** `http://<IP-PÚBLICO-JENKINS>/github-webhook/`
   - **Content type:** `application/json`
   - **Which events:** `Just the push event`
   - **Active:** marcar
3. **Add webhook**

Um ✅ verde confirma que o Jenkins recebeu o ping inicial.

---

## 7. O Jenkinsfile — Explicado

```
┌─────────────────────────────────────────────────────┐
│  Stage 1: Checkout                                  │
│  • git clone / git pull do repositório              │
│  • exibe branch e hash do commit                    │
└─────────────────────┬───────────────────────────────┘
                      ▼
┌─────────────────────────────────────────────────────┐
│  Stage 2: Build & Testes                            │
│  • mvn clean test                                   │
│  • publica relatório JUnit no Jenkins               │
│  • FALHA aqui se algum teste não passar             │
└─────────────────────┬───────────────────────────────┘
                      ▼
┌─────────────────────────────────────────────────────┐
│  Stage 3: SonarQube — Análise                       │
│  • mvn sonar:sonar                                  │
│  • analisa: bugs, code smells, cobertura,           │
│    duplicações, vulnerabilidades                    │
│  • envia resultado para o servidor SonarQube        │
└─────────────────────┬───────────────────────────────┘
                      ▼
┌─────────────────────────────────────────────────────┐
│  Stage 4: Quality Gate                              │
│  • Jenkins aguarda webhook do SonarQube (≤5 min)    │
│  • se qualidade não passar, o build FALHA aqui      │
│  • resultado visível no painel do SonarQube         │
└─────────────────────┬───────────────────────────────┘
                      ▼
┌─────────────────────────────────────────────────────┐
│  Stage 5: Deploy — Produção                         │
│  • SSH para EC2-Deploy                              │
│  • git pull origin main                             │
│  • docker compose up -d --build                     │
│  • docker image prune -f                            │
│  • nova versão no ar em ~5 minutos                  │
└─────────────────────────────────────────────────────┘
```

---

## 8. Primeiro Build

### 8.1 Disparar manualmente

1. Jenkins → job `LabFlow-Pipeline` → **Build Now**
2. Clique no número do build → **Console Output**

### 8.2 Verificar resultados

**Jenkins:**
- Cada stage com ✅ verde = sucesso
- **Test Results**: histórico de testes JUnit

**SonarQube** (`http://<IP-SONAR>`):
- Projeto **LabFlow** com nota de qualidade
- Bugs, code smells, cobertura, duplicações

**Aplicação** (`http://<IP-DEPLOY>`):
```bash
# Na EC2 Deploy para ver status
cd /opt/labflow && docker compose ps
```

---

## 9. Fluxo Completo

Após toda a configuração, o dia a dia é:

```
  Dev                GitHub           Jenkins
   │                    │                │
   │  git push main ──► │                │
   │                    │ webhook ──────► │
   │                    │                │ [Checkout]
   │                    │                │ [Testes]
   │                    │                │ [SonarQube] ◄──► EC2-SonarQube
   │                    │                │ [Quality Gate]
   │                    │                │ [Deploy] ──SSH──► EC2-Deploy
   │                    │                │                      │
   │  nova versão no ar ◄──────────────────────────────────────┘
```

Em menos de **10 minutos** após um `git push`, a nova versão está
no ar, com qualidade verificada pelo SonarQube.

---

## 10. Troubleshooting

### Jenkins não recebe webhook do GitHub

```bash
# GitHub → Settings → Webhooks → Recent Deliveries → ver resposta
# Deve retornar HTTP 200

# Verificar se porta 80 aceita conexões externas:
# Console AWS → Security Group sg-jenkins → Inbound rules → TCP 80 → 0.0.0.0/0
```

### Quality Gate nunca retorna (timeout em 5 min)

```bash
# SonarQube precisa chamar o Jenkins — verificar o webhook:
# SonarQube → Administration → Webhooks → deve ter entradas recentes

# Na EC2 SonarQube, testar alcance ao Jenkins:
curl -v http://<IP-PRIVADO-JENKINS>:8080/sonarqube-webhook/

# Verificar Security Group Jenkins: porta 8080 aceita do IP/SG do SonarQube?
```

### Falha no Stage Deploy (SSH)

```bash
# Testar SSH manualmente a partir do Jenkins:
sudo su - jenkins
ssh -i ~/.ssh/deploy_key ubuntu@<IP-PRIVADO-DEPLOY>

# Se falhar: verificar authorized_keys na EC2 Deploy:
cat ~/.ssh/authorized_keys   # deve conter a chave pública do jenkins

# Verificar Security Group Deploy: porta 22 aceita IP privado do Jenkins?
```

### docker compose up --build falha no deploy

```bash
# Na EC2 Deploy:
cd /opt/labflow
git status        # verificar se está na main
git log --oneline -3  # confirmar que o pull chegou

docker compose up -d --build 2>&1 | tail -30
docker compose ps
docker compose logs --tail 20
```

### SonarQube não inicia

```bash
sudo systemctl status sonarqube
sudo tail -f /opt/sonarqube/logs/sonar.log

# Problema comum: vm.max_map_count
sudo sysctl vm.max_map_count   # deve ser >= 524288
sudo sysctl -w vm.max_map_count=524288
sudo systemctl restart sonarqube
```

---

## Referências

- [Jenkins Pipeline Syntax](https://www.jenkins.io/doc/book/pipeline/syntax/)
- [SonarQube — Jenkins Extension](https://docs.sonarqube.org/latest/analyzing-source-code/scanners/jenkins-extension-sonarqube/)
- [Docker Compose — Documentação](https://docs.docker.com/compose/)
