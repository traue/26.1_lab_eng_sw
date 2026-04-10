# Laboratório: Pipeline CI/CD com Jenkins, Nexus e SonarQube

## Visão Geral

Este laboratório configura um pipeline de integração contínua completo para o projeto [LabFlow](https://github.com/traue/LabFlow) — uma plataforma de microsserviços (Java 21 / Spring Boot 3.2) com frontend SPA, orquestrada via Docker Compose.

São utilizadas **4 instâncias EC2** na AWS:

| Servidor | Porta(s) | Tipo EC2 Mínimo | Função |
|-----------|----------|------------------|--------|
| **Jenkins** | 8080 | t2.medium (4GB RAM) | Orquestrador do pipeline CI/CD (Java 21, Maven, Docker) |
| **Nexus** | 8081 | t2.medium (4GB RAM) | Repositório de artefatos (JARs) |
| **SonarQube** | 9000 | t2.medium (4GB RAM) | Análise estática de código |
| **App Server** | 3000, 8081-8083, 9090 | t2.medium (4GB RAM) | Servidor de produção (Docker Compose) |

### Sobre o LabFlow

O LabFlow é composto por **3 microsserviços** + **1 frontend**:

| Serviço | Porta | Tecnologia |
|---------|-------|-----------|
| `auth-service` | 8081 | Java 21, Spring Boot 3.2, PostgreSQL |
| `project-service` | 8082 | Java 21, Spring Boot 3.2, PostgreSQL |
| `review-service` | 8083 | Java 21, Spring Boot 3.2, PostgreSQL |
| `frontend` | 3000 | Vanilla JS (SPA) + NGINX |

**Repositório:** https://github.com/traue/LabFlow

---

## Pré-requisitos

- Conta AWS com acesso ao Console (AWS Academy ou conta pessoal)
- Par de chaves SSH (.pem) criado na região desejada
- Conhecimento básico de terminal Linux

---

## PARTE 1 — Criação das Instâncias EC2

### 1.1 Configurações comuns para TODAS as 4 instâncias

| Parâmetro | Valor |
|-----------|-------|
| AMI | Ubuntu Server 22.04 LTS (ou 24.04 LTS) |
| Arquitetura | 64-bit (x86) |
| Key Pair | Selecionar seu par de chaves existente |
| VPC/Subnet | Default (mesma para todas) |

### 1.2 Criar instância do Jenkins

1. No Console AWS, vá em **EC2 → Launch Instance**
2. **Nome:** `Jenkins-Server`
3. **Tipo:** `t2.medium` (4GB RAM — necessário para compilar o LabFlow com Maven + Docker)
4. **Security Group** — crie um novo com as regras:

   | Tipo | Protocolo | Porta | Origem | Descrição |
   |------|-----------|-------|--------|-----------|
   | SSH | TCP | 22 | Seu IP | Acesso SSH |
   | Custom TCP | TCP | 8080 | 0.0.0.0/0 | Jenkins Web UI |

5. **Storage:** 20 GB gp3 (builds Maven + imagens Docker ocupam espaço)
6. Clique em **Launch Instance**

### 1.3 Criar instância do Nexus

1. **Nome:** `Nexus-Server`
2. **Tipo:** `t2.medium` (mínimo 4GB RAM — Nexus consome bastante memória)
3. **Security Group** — crie um novo com as regras:

   | Tipo | Protocolo | Porta | Origem | Descrição |
   |------|-----------|-------|--------|-----------|
   | SSH | TCP | 22 | Seu IP | Acesso SSH |
   | Custom TCP | TCP | 8081 | 0.0.0.0/0 | Nexus Web UI |

4. **Storage:** 15 GB gp3
5. Clique em **Launch Instance**

### 1.4 Criar instância do SonarQube

1. **Nome:** `SonarQube-Server`
2. **Tipo:** `t2.medium` (mínimo 4GB RAM — Elasticsearch exige isso)
3. **Security Group** — crie um novo com as regras:

   | Tipo | Protocolo | Porta | Origem | Descrição |
   |------|-----------|-------|--------|-----------|
   | SSH | TCP | 22 | Seu IP | Acesso SSH |
   | Custom TCP | TCP | 9000 | 0.0.0.0/0 | SonarQube Web UI |

4. **Storage:** 15 GB gp3
5. Clique em **Launch Instance**

### 1.5 Criar instância do App Server (Produção)

1. **Nome:** `App-Server`
2. **Tipo:** `t2.medium` (4GB RAM — roda 3 microsserviços + 3 PostgreSQL + NGINX via Docker)
3. **Security Group** — crie um novo com as regras:

   | Tipo | Protocolo | Porta | Origem | Descrição |
   |------|-----------|-------|--------|-----------|
   | SSH | TCP | 22 | Seu IP | Acesso SSH |
   | Custom TCP | TCP | 3000 | 0.0.0.0/0 | Frontend (NGINX) |
   | Custom TCP | TCP | 8081-8083 | 0.0.0.0/0 | APIs (auth, project, review) |
   | Custom TCP | TCP | 9090 | 0.0.0.0/0 | Adminer (DB admin) |

4. **Storage:** 20 GB gp3
5. Clique em **Launch Instance**

### 1.6 Anotar os IPs

Após as 4 instâncias estarem com status **Running**, anote os IPs públicos:

```
Jenkins:    __.__.__.__ 
Nexus:      __.__.__.__
SonarQube:  __.__.__.__
App Server: __.__.__.__
```

---

## PARTE 2 — Instalação dos Serviços

### 2.1 Instalar Jenkins

```bash
# Conectar via SSH
ssh -i "sua-chave.pem" ubuntu@<IP_JENKINS>

# Baixar e executar o script de instalação
# Opção A: Clonar o repositório
git clone <URL_DO_REPOSITORIO>
cd Jenkins_Lab
chmod +x jenkins-setup.sh
sudo ./jenkins-setup.sh

# Opção B: Copiar e colar o conteúdo do script diretamente no terminal
# (cole o conteúdo do arquivo jenkins-setup.sh)
```

**O que o script instala:**
- Java 21 (JDK completo — necessário para compilar o LabFlow)
- Maven 3.9+
- Docker e Docker Compose (para builds de imagens)
- Jenkins LTS

**Após a execução:**
- O script exibirá a **senha inicial** do Jenkins
- Anote essa senha! Você precisará dela no próximo passo
- Se perdeu a senha: `sudo cat /var/lib/jenkins/secrets/initialAdminPassword`

**Verificar se está funcionando:**
```bash
sudo systemctl status jenkins
# Deve aparecer: active (running)
```

**Acessar no navegador:** `http://<IP_JENKINS>:8080`

### 2.2 Instalar Nexus

```bash
# Conectar via SSH
ssh -i "sua-chave.pem" ubuntu@<IP_NEXUS>

# Baixar e executar o script de instalação
git clone <URL_DO_REPOSITORIO>
cd Jenkins_Lab
chmod +x nexus-setup.sh
sudo ./nexus-setup.sh
```

**Após a execução:**
- O Nexus demora 2-3 minutos para iniciar completamente
- Senha inicial: `sudo cat /opt/nexus/sonatype-work/nexus3/admin.password`
- Usuário padrão: `admin`

**Verificar se está funcionando:**
```bash
sudo systemctl status nexus
# Deve aparecer: active (running)

# Se ainda mostra "starting", aguarde e verifique novamente:
sleep 60 && sudo systemctl status nexus
```

**Acessar no navegador:** `http://<IP_NEXUS>:8081`

### 2.3 Instalar SonarQube

```bash
# Conectar via SSH
ssh -i "sua-chave.pem" ubuntu@<IP_SONARQUBE>

# Baixar e executar o script de instalação
git clone <URL_DO_REPOSITORIO>
cd Jenkins_Lab
chmod +x sonar-setup.sh
sudo ./sonar-setup.sh
```

**Após a execução:**
- Credenciais padrão: `admin` / `admin`
- Será solicitada alteração de senha no primeiro login

**Verificar se está funcionando:**
```bash
sudo systemctl status sonarqube
# Deve aparecer: active (running)

# Em caso de problemas, verificar logs:
sudo tail -50 /opt/sonarqube/logs/sonar.log
sudo tail -50 /opt/sonarqube/logs/web.log
sudo tail -50 /opt/sonarqube/logs/es.log
```

**Acessar no navegador:** `http://<IP_SONARQUBE>:9000`

### 2.4 Instalar App Server (Produção)

```bash
# Conectar via SSH
ssh -i "sua-chave.pem" ubuntu@<IP_APP_SERVER>

# Baixar e executar o script de instalação
git clone <URL_DO_REPOSITORIO>
cd Jenkins_Lab
chmod +x app-setup.sh
sudo ./app-setup.sh
```

**O que o script faz:**
- Instala Docker e Docker Compose
- Clona o repositório LabFlow
- Executa `docker compose up -d --build` (sobe todos os microsserviços)

**Após a execução (primeiro build pode levar 3-5 minutos):**
- O LabFlow estará rodando com todos os microsserviços
- Usuários padrão:
  - `admin` / `admin123` (Administrador)
  - `prof` / `prof1234` (Professor)

**Verificar se está funcionando:**
```bash
cd /home/ubuntu/LabFlow
sudo docker compose ps
# Todos os containers devem estar "Up" ou "healthy"

# Se algum container falhou:
sudo docker compose logs <nome-do-container>
```

**Acessar no navegador:**
- **Aplicação:** `http://<IP_APP_SERVER>:3000`
- **Swagger auth:** `http://<IP_APP_SERVER>:8081/swagger-ui.html`
- **Adminer (banco):** `http://<IP_APP_SERVER>:9090`

---

## PARTE 3 — Configuração Inicial dos Serviços

### 3.1 Configurar Jenkins (primeira vez)

1. Acesse `http://<IP_JENKINS>:8080`
2. Cole a **senha inicial** que foi exibida pelo script
3. Clique em **"Install suggested plugins"** e aguarde
4. Crie o usuário administrador:
   - Username: `admin`
   - Password: (escolha uma senha)
   - Full name: Seu Nome
   - E-mail: seu@email.com
5. Confirme a URL do Jenkins (mantenha o padrão) → **Save and Finish**
6. Clique em **"Start using Jenkins"**

### 3.2 Instalar Plugins necessários no Jenkins

1. Vá em **Manage Jenkins → Plugins → Available plugins**
2. Busque e instale os seguintes plugins (marque todos e instale de uma vez):
   - **SonarQube Scanner**
   - **Pipeline Maven Integration**
   - **Pipeline Utility Steps**
   - **Docker Pipeline**
   - **SSH Agent** (para deploy no App Server)
   - **Git** (geralmente já instalado)
3. Marque **"Restart Jenkins when installation is complete"**
4. Aguarde o Jenkins reiniciar e faça login novamente

### 3.3 Configurar ferramentas no Jenkins (JDK e Maven)

1. Vá em **Manage Jenkins → Tools**

2. **JDK installations → Add JDK:**
   - Name: `JDK21`
   - Desmarcar "Install automatically"
   - JAVA_HOME: `/usr/lib/jvm/java-21-openjdk-amd64`

3. **Maven installations → Add Maven:**
   - Name: `Maven3`
   - Desmarcar "Install automatically"
   - MAVEN_HOME: `/usr/share/maven`

4. Clique em **Save**

### 3.4 Configurar Nexus (primeira vez)

1. Acesse `http://<IP_NEXUS>:8081`
2. Clique em **"Sign In"** (canto superior direito)
3. Use: `admin` e a senha do arquivo (obtida no passo 2.2)
4. O wizard pedirá para definir uma nova senha — defina e anote
5. Na tela "Configure Anonymous Access":
   - Selecione **"Enable anonymous access"** (para facilitar o lab)
6. Clique em **Finish**

**Criar repositório para o LabFlow (opcional mas recomendado):**
1. Vá em **Settings (engrenagem) → Repositories → Create repository**
2. Selecione **maven2 (hosted)**
3. Name: `labflow-release`
4. Version policy: **Release**
5. Clique em **Create repository**
6. Repita para criar `labflow-snapshot` com Version policy: **Snapshot**

### 3.5 Configurar SonarQube (primeira vez)

1. Acesse `http://<IP_SONARQUBE>:9000`
2. Login: `admin` / `admin`
3. Defina uma nova senha quando solicitado

**Gerar token para o Jenkins:**
1. Clique no seu avatar (canto superior direito) → **My Account**
2. Vá na aba **Security**
3. Em "Generate Tokens":
   - Name: `jenkins`
   - Type: **Global Analysis Token**
   - Expires in: **No expiration** (ou 90 days para o lab)
4. Clique em **Generate**
5. **COPIE E SALVE O TOKEN** — ele não será exibido novamente!

**Configurar Webhook para o Jenkins (necessário para o Quality Gate):**
1. No SonarQube, vá em **Administration → Configuration → Webhooks**
2. Clique em **Create**
3. Preencha:
   - Name: `Jenkins`
   - URL: `http://<IP_JENKINS>:8080/sonarqube-webhook/` (não esqueça a barra final `/`)
   - Secret: (deixe em branco)
4. Clique em **Create**

> **⚠️ Sem este webhook, o estágio "Quality Gate" do pipeline ficará travado até dar timeout.**

---

## PARTE 4 — Integrar Jenkins com Nexus e SonarQube

### 4.1 Adicionar credenciais no Jenkins

1. Vá em **Manage Jenkins → Credentials → System → Global credentials → Add Credentials**

2. **Credencial do Nexus:**
   - Kind: Username with password  
   - Username: `admin`
   - Password: (senha que você definiu no Nexus)
   - ID: `nexus-credentials`
   - Description: `Nexus Login`

3. **Credencial do SonarQube:**
   - Kind: Secret text
   - Secret: (cole o token gerado no SonarQube)
   - ID: `sonarqube-token`
   - Description: `SonarQube Token`

4. **Credencial SSH do App Server (para deploy automático):**
   - Kind: SSH Username with private key
   - ID: `app-server-ssh`
   - Description: `App Server SSH Key`
   - Username: `ubuntu`
   - Private Key: Enter directly → cole o conteúdo do seu arquivo `.pem`
   
   > Para copiar a chave: `cat ~/sua-chave.pem` no seu computador local

### 4.2 Configurar SonarQube Server no Jenkins

> **⚠️ IMPORTANTE:** A seção "SonarQube servers" só aparece em System **após** o plugin **SonarQube Scanner for Jenkins** ter sido instalado (passo 3.2) e o Jenkins reiniciado. Se ela não aparecer, volte ao passo 3.2 e confirme que o plugin foi instalado e que o Jenkins foi reiniciado.

1. Vá em **Manage Jenkins → System**
2. Procure a seção **"SonarQube servers"**
3. Marque **"Environment variables"**
4. Clique em **"Add SonarQube"**:
   - Name: `SonarQube-Server`
   - Server URL: `http://<IP_SONARQUBE>:9000` (inclua o `http://` e a porta `:9000` — ex: `http://54.210.100.50:9000`)
   - Server authentication token: selecione `sonarqube-token`
5. Clique em **Save**

### 4.3 Configurar SonarQube Scanner no Jenkins

1. Vá em **Manage Jenkins → Tools**
2. Procure **"SonarQube Scanner installations"**
3. Clique em **"Add SonarQube Scanner"**:
   - Name: `SonarScanner`
   - Marque "Install automatically"
   - Selecione a versão mais recente
4. Clique em **Save**

---

## PARTE 5 — Criar o Pipeline no Jenkins

### 5.1 Criar o Job

1. Na tela inicial do Jenkins, clique em **"New Item"**
2. Nome: `LabFlow-Pipeline`
3. Selecione **"Pipeline"** → clique em **OK**

### 5.2 Configurar o Pipeline

Na seção **Pipeline**, selecione "Pipeline script" e cole o seguinte Jenkinsfile:

> **⚠️ ANTES DE COLAR: substitua os 2 placeholders abaixo pelos IPs reais das suas EC2:**
> - `<IP_NEXUS>` → IP público da EC2 Nexus (ex: `34.228.31.58`)
> - `<IP_APP_SERVER>` → IP público da EC2 App Server (ex: `3.95.200.10`)

```groovy
pipeline {
    agent any

    tools {
        maven 'Maven3'
        jdk 'JDK21'
    }

    environment {
        NEXUS_URL     = '<IP_NEXUS>:8081'
        NEXUS_REPO    = 'labflow-release'
        NEXUS_CRED_ID = 'nexus-credentials'
    }

    stages {
        stage('Checkout') {
            steps {
                git branch: 'main',
                    url: 'https://github.com/traue/LabFlow.git'
            }
        }

        stage('Build') {
            steps {
                sh 'mvn clean compile -DskipTests'
            }
        }

        stage('Test') {
            steps {
                sh 'mvn test'
            }
            post {
                always {
                    junit allowEmptyResults: true,
                          testResults: '**/target/surefire-reports/*.xml'
                }
            }
        }

        stage('SonarQube Analysis') {
            steps {
                withSonarQubeEnv('SonarQube-Server') {
                    sh 'mvn sonar:sonar -Dsonar.projectKey=labflow -Dsonar.projectName=LabFlow'
                }
            }
        }

        stage('Quality Gate') {
            steps {
                timeout(time: 5, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }

        stage('Package') {
            steps {
                sh 'mvn package -DskipTests'
            }
        }

        stage('Upload to Nexus') {
            steps {
                script {
                    def services = ['auth-service', 'project-service', 'review-service']
                    services.each { svc ->
                        withCredentials([usernamePassword(
                            credentialsId: "${NEXUS_CRED_ID}",
                            usernameVariable: 'NEXUS_USER',
                            passwordVariable: 'NEXUS_PASS')]) {
                            sh """
                                curl -u "\$NEXUS_USER:\$NEXUS_PASS" \\
                                  --upload-file ${svc}/target/${svc}-1.0.0-SNAPSHOT.jar \\
                                  "http://${NEXUS_URL}/repository/${NEXUS_REPO}/com/labflow/${svc}/${env.BUILD_NUMBER}/${svc}-${env.BUILD_NUMBER}.jar"
                            """
                        }
                    }
                }
            }
        }

        stage('Deploy to App Server') {
            steps {
                sshagent(['app-server-ssh']) {
                    sh """
                        ssh -o StrictHostKeyChecking=no ubuntu@<IP_APP_SERVER> '
                            cd /home/ubuntu/LabFlow &&
                            git pull origin main &&
                            sudo docker compose down &&
                            sudo docker compose up -d --build
                        '
                    """
                }
            }
        }
    }

    post {
        success {
            echo 'Pipeline executado com sucesso! LabFlow atualizado em produção.'
        }
        failure {
            echo 'Pipeline falhou. Verifique os logs.'
        }
    }
}
```

> **IMPORTANTE:**
> - Substitua `<IP_NEXUS>`, `<IP_APP_SERVER>` pelos IPs reais das suas EC2
> - O estágio "Deploy" requer a credencial SSH `app-server-ssh` (veja seção 4.1)
> - O nome do artefato JAR (`*-0.0.1-SNAPSHOT.jar`) pode variar — verifique em `target/` após o primeiro build
> - O `sonar:sonar` usa o plugin Maven do SonarQube, que detecta automaticamente os módulos do projeto

### 5.3 Executar o Pipeline

1. Clique em **Save**
2. Clique em **"Build Now"**
3. Acompanhe a execução clicando no build number → **"Console Output"**

---

## Troubleshooting

### Jenkins não abre no navegador
```bash
# Verificar se o serviço está rodando
sudo systemctl status jenkins

# Ver logs de erro
sudo journalctl -u jenkins -n 50

# Reiniciar
sudo systemctl restart jenkins
```
- Verifique o Security Group: a porta 8080 deve estar aberta

### Nexus não inicia / demora muito
```bash
# Nexus precisa de BASTANTE memória. Se usar t2.micro, vai falhar.
# Verificar memória disponível:
free -h

# Ver logs do Nexus:
sudo tail -100 /opt/nexus/sonatype-work/nexus3/log/nexus.log

# Reiniciar:
sudo systemctl restart nexus
```

### SonarQube não inicia
```bash
# Causa mais comum: vm.max_map_count muito baixo
sudo sysctl vm.max_map_count
# Deve ser >= 524288. Se não for:
sudo sysctl -w vm.max_map_count=524288

# Verificar se PostgreSQL está rodando:
sudo systemctl status postgresql

# Verificar logs:
sudo tail -50 /opt/sonarqube/logs/sonar.log
sudo tail -50 /opt/sonarqube/logs/es.log
sudo tail -50 /opt/sonarqube/logs/web.log
```

### Pipeline falha no estágio "SonarQube Analysis"
- Verifique se o token do SonarQube está correto nas credenciais do Jenkins
- Verifique se o SonarQube está acessível a partir do Jenkins:
  ```bash
  # No servidor Jenkins, testar conectividade:
  curl http://<IP_SONARQUBE>:9000/api/system/status
  ```

### Pipeline falha no estágio "Upload to Nexus"
- Verifique se as credenciais do Nexus estão corretas no Jenkins
- Verifique se o repositório `labflow-release` foi criado no Nexus
- Verifique se os JARs foram gerados: `ls */target/*.jar` no workspace do Jenkins

### Pipeline falha no estágio "Deploy to App Server"
- Verifique se a chave SSH (`app-server-ssh`) foi configurada corretamente
- Teste a conectividade manualmente a partir do Jenkins:
  ```bash
  # No servidor Jenkins:
  ssh -i /path/to/key.pem ubuntu@<IP_APP_SERVER> 'echo OK'
  ```
- Verifique se o Security Group do App Server permite SSH vindo do IP do Jenkins

### Docker compose falha no App Server
```bash
# Verificar se Docker está rodando:
sudo systemctl status docker

# Verificar espaço em disco (imagens Docker consomem bastante):
df -h

# Limpar imagens/containers não utilizados:
sudo docker system prune -f

# Reconstruir do zero:
cd /home/ubuntu/LabFlow
sudo docker compose down -v
sudo docker compose up -d --build
```

---

## Encerramento do Lab

**IMPORTANTE: Ao finalizar o laboratório, pare ou termine as instâncias EC2 para evitar cobranças!**

1. No Console AWS → EC2 → Instances
2. Selecione as 4 instâncias (Jenkins, Nexus, SonarQube, App Server)
3. **Instance State → Stop instance** (para pausar) ou **Terminate instance** (para encerrar)

---

## Referências

- [Jenkins Documentation](https://www.jenkins.io/doc/)
- [Nexus Repository Manager](https://help.sonatype.com/en/sonatype-nexus-repository.html)
- [SonarQube Documentation](https://docs.sonarsource.com/sonarqube/latest/)
