# Colocar no ar

Este guia leva o **registro pelo celular** para a internet, com HTTPS, gravando
no MySQL da AWS (RDS). O painel do escritório e o Caderno continuam no seu
computador e usam o mesmo banco.

```
celular ──HTTPS──> EC2 [ Caddy :443 ──> campo :8090 ] ──TLS──> RDS (MySQL)
                                                                  ^
seu computador [ painel :8080, caderno ] ─────────────TLS─────────┘
```

- O **Caddy** pede e renova o certificado HTTPS sozinho.
- O **campo** é um programa só (as telas vão dentro dele), rodando como
  serviço do Linux: volta sozinho se cair e quando a EC2 reinicia.
- O **RDS** só aceita conexão da EC2 (e do seu IP, se você quiser rodar o
  painel e o Caderno com `--mysql` de casa).
- O **painel não vai para a internet**: ele não tem login.

Os passos 1.3, 4, 5 e 6 foram ensaiados num Ubuntu 24.04 com MySQL 8 e TLS: o
programa compilado rodando como usuário restrito, com o mesmo comando do
serviço, atrás do Caddy com HTTPS (entrar com PIN, enviar, aprovar, PIN
errado, pedido de outro site, desligar com SIGTERM). O arquivo do serviço foi
conferido com `systemd-analyze verify`. O que não dá para ensaiar fora da AWS:
o console (passos 1.1, 1.2 e 2), o DuckDNS e o certificado do Let's Encrypt.

Você vai precisar de: acesso ao console da AWS, o `.env` que já usa com o RDS,
a senha do administrador do RDS (para rodar os scripts) e o Dart no seu
computador.

---

## 1. RDS: proteger e atualizar o banco

No console da AWS, em **RDS > Bancos de dados**, escolha o banco.

1. **Backup automático e proteção contra exclusão.** Clique em **Modificar**
   (Modify):
   - **Período de retenção de backup** (Backup retention period): 7 dias.
   - Marque **Ativar proteção contra exclusão** (Enable deletion protection).
   - Continuar > **Aplicar imediatamente** (Apply immediately).
2. **Snapshot antes dos scripts.** **Ações > Tirar snapshot** (Take
   snapshot), com um nome como `antes-agrogestor-2026-12`.
3. **Rodar os scripts novos.** No seu computador, na pasta do agrogestor, com o
   `.env` do RDS e o `global-bundle.pem` na raiz:

   ```bash
   dart run bin/testar_conexao.dart
   ```

   Ele lista o que falta e o script que cria cada coisa. Num banco que veio
   do Projeto Integrador, a ordem é:

   ```bash
   dart run tool/aplicar_sql.dart banco/notas_fiscais.sql
   dart run tool/aplicar_sql.dart banco/despesas.sql
   dart run tool/aplicar_sql.dart banco/lancamentos_campo.sql
   dart run bin/testar_conexao.dart        # tem que terminar com "OK"
   ```

   - O `aplicar_sql` entra como administrador do RDS (`admin`, ou o que
     estiver em `DB_ADMIN_USER`) e pede a senha no terminal.
   - Todos esses scripts podem rodar de novo sem estragar nada.
   - Se o `testar_conexao` pedir `alter_aplicacao_reaplicacao.sql` ou
     `lancamentos_campo_atualizar.sql`, rode também (só aparecem se o banco
     estiver numa versão antiga).
   - **Folha** (opcional): `banco/folha.sql` e o usuário só da folha, como
     está em [`docs/folha/LEIA-ME.md`](../folha/LEIA-ME.md).

## 2. EC2: o servidor

No console, em **EC2 > Executar instância** (Launch instance):

| Campo | O que escolher |
|---|---|
| Nome | `agrogestor` |
| Imagem | **Ubuntu Server 24.04 LTS**, arquitetura **64 bits (x86)** |
| Tipo | `t3.micro` basta |
| Par de chaves | crie um (`agrogestor.pem`) e guarde bem: é a chave para entrar no servidor |
| Rede | a mesma VPC do RDS |
| Grupo de segurança | crie um com: **SSH (22)** só do **Meu IP**; **HTTP (80)** e **HTTPS (443)** de qualquer lugar |

Depois:

1. **IP fixo.** **EC2 > IPs elásticos > Alocar** e depois **Associar** à
   instância. Sem isso, o IP muda quando a EC2 reinicia. A AWS cobra cerca de
   US$ 0,005 por hora por IP público (uns US$ 3,60 por mês).
2. **Deixar a EC2 falar com o RDS.** No grupo de segurança **do RDS**, regra de
   entrada **MYSQL/Aurora (3306)** com origem = o grupo de segurança **da
   EC2** (comece a digitar `sg-` e escolha o dela). Deixe também a regra do seu
   IP, se você usa o painel com `--mysql` de casa.

## 3. DuckDNS: o endereço

1. Entre em <https://www.duckdns.org> (com a conta do Google ou do GitHub).
2. Crie um subdomínio, por exemplo `fazenda-cafe` (fica
   `fazenda-cafe.duckdns.org`).
3. Em **current ip**, coloque o **IP elástico** da EC2 e clique em **update
   ip**.

Como o IP é fixo, não precisa de mais nada no DuckDNS.

## 4. No seu computador: compilar e copiar

```bash
cd agrogestor
git pull
dart pub get
dart compile exe bin/campo.dart -o campo
dart compile exe bin/testar_conexao.dart -o testar_conexao

scp -i ~/agrogestor.pem campo testar_conexao global-bundle.pem \
    deploy/agrogestor-campo.service deploy/Caddyfile \
    ubuntu@IP-ELASTICO:~
```

O programa compilado roda em qualquer Linux 64 bits (x86) recente, então dá
para compilar no Arch e rodar no Ubuntu da EC2.

## 5. No servidor: instalar

Entre no servidor:

```bash
ssh -i ~/agrogestor.pem ubuntu@IP-ELASTICO
```

### 5.1 Usuário e pasta do programa

```bash
sudo useradd --system --home /opt/agrogestor --shell /usr/sbin/nologin agrogestor
sudo mkdir -p /opt/agrogestor/logs
sudo install -m 755 ~/campo ~/testar_conexao /opt/agrogestor/
sudo install -m 644 ~/global-bundle.pem /opt/agrogestor/
sudo chown -R agrogestor:agrogestor /opt/agrogestor
```

### 5.2 O `.env` do servidor

Gere a chave das sessões do celular:

```bash
openssl rand -base64 32
```

Crie o arquivo (`sudo nano /opt/agrogestor/.env`) com os dados do RDS e a chave
gerada:

```bash
DB_HOST=ENDERECO-DO-RDS.sa-east-1.rds.amazonaws.com
DB_PORT=3306
DB_NAME=caderno_fazenda
DB_USER=agrogestor_app
DB_PASSWORD=SENHA-DO-USUARIO-DO-APP
DB_SSL_ENABLED=true
DB_SSL_CA=/opt/agrogestor/global-bundle.pem
APP_ENV=producao
CAMPO_CHAVE_SESSAO=A-CHAVE-QUE-O-OPENSSL-GEROU
```

Use o usuário do programa (`agrogestor_app`), **nunca** o `admin`. Feche o
arquivo para os outros usuários do servidor e confira a conexão:

```bash
sudo chown agrogestor:agrogestor /opt/agrogestor/.env
sudo chmod 600 /opt/agrogestor/.env
cd /opt/agrogestor && sudo -u agrogestor ./testar_conexao
```

Tem que terminar com `OK: tudo certo com a conexão.`

### 5.3 O serviço

```bash
sudo install -m 644 ~/agrogestor-campo.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now agrogestor-campo
systemctl status agrogestor-campo          # tem que estar "active (running)"
```

O serviço já vem com o fuso de São Paulo (a EC2 vem em UTC; sem isso, depois
das 21h o "dia de hoje" sairia errado) e com `--exigir-mysql`: sem o banco ele
não abre, em vez de abrir em memória e perder lançamentos. Se o RDS estiver
fora quando o serviço abrir, o systemd tenta de novo a cada 5 segundos; se
cair com o serviço no ar, a conexão se refaz sozinha no próximo pedido.

### 5.4 O Caddy (HTTPS)

Instalação oficial para Ubuntu:

```bash
sudo apt install --yes debian-keyring debian-archive-keyring apt-transport-https curl
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
sudo chmod o+r /usr/share/keyrings/caddy-stable-archive-keyring.gpg
sudo chmod o+r /etc/apt/sources.list.d/caddy-stable.list
sudo apt update
sudo apt install caddy
```

Coloque o seu endereço no `Caddyfile` e ative (troque `fazenda-cafe` pelo nome
que você criou no DuckDNS):

```bash
sed -i 's/SEU-NOME/fazenda-cafe/' ~/Caddyfile
sudo cp ~/Caddyfile /etc/caddy/Caddyfile
sudo systemctl reload caddy
```

Em menos de um minuto, `https://fazenda-cafe.duckdns.org/` abre com cadeado.

## 6. Cadastrar as pessoas

No servidor, uma vez para cada pessoa:

```bash
cd /opt/agrogestor && sudo -u agrogestor ./campo --exigir-mysql --novo-usuario
```

- Primeiro você, como **administrador** (opção 2, senha com pelo menos 8
  letras).
- Depois cada trabalhador (opção 1, **PIN de 6 números**).

Também dá para cadastrar trabalhadores depois pela tela de aprovações, na aba
**Cadastros do trabalhador**.

Para desativar alguém (celular perdido, saiu da fazenda) ou trocar um PIN:

```bash
cd /opt/agrogestor && sudo -u agrogestor ./campo --exigir-mysql --usuarios
```

## 7. Usar

- **Trabalhador:** abre `https://fazenda-cafe.duckdns.org/` no celular, toca no
  nome e digita o PIN. Vale pôr na tela inicial (no Chrome: menu ⋮ >
  **Adicionar à tela inicial**).
- **Administrador:** `https://fazenda-cafe.duckdns.org/aprovacoes`, no
  celular ou no computador.
- **Escritório:** o painel continua no seu computador com
  `dart run bin/painel.dart --mysql`. A aba **Aprovações** mostra os mesmos
  lançamentos.

---

## Atualizar para uma versão nova

No seu computador:

```bash
git pull && dart pub get
dart compile exe bin/campo.dart -o campo
scp -i ~/agrogestor.pem campo ubuntu@IP-ELASTICO:~
```

No servidor:

```bash
sudo install -m 755 -o agrogestor -g agrogestor ~/campo /opt/agrogestor/campo
sudo systemctl restart agrogestor-campo
```

Se a versão nova trouxer script SQL, rode antes (passo 1.3, com snapshot).
Como a chave das sessões está no `.env`, ninguém precisa entrar de novo.

## Ver o que está acontecendo

```bash
systemctl status agrogestor-campo                # está rodando?
journalctl -u agrogestor-campo -n 100            # o que ele escreveu
sudo cat /opt/agrogestor/logs/erros.log          # erros com detalhe
journalctl -u caddy -n 50                        # HTTPS e certificado
```

## Quando algo dá errado

| O que aparece | O que fazer |
|---|---|
| `FALHOU: Banco de dados na AWS está offline` no `testar_conexao` ou no `journalctl` | Falta a regra do passo 2.2 no grupo de segurança do RDS, ou o `DB_HOST` está errado. |
| `Access denied` | Usuário ou senha do `.env` errados. |
| `O banco está atrasado em relação ao programa` | Rode os scripts que ele listar (passo 1.3). |
| O site não abre ou dá erro de certificado | Portas 80 e 443 fechadas no grupo de segurança da EC2, ou o DuckDNS com outro IP. Veja `journalctl -u caddy`. |
| Todo mundo precisa entrar de novo depois de reiniciar | Falta `CAMPO_CHAVE_SESSAO` no `/opt/agrogestor/.env`. |
| Trabalhador travado depois de errar o PIN | Troque o PIN dele (`--usuarios` ou aba Cadastros). |
| Horário dos lançamentos 3 horas adiantado | O serviço foi instalado sem a linha `Environment=TZ=America/Sao_Paulo`. |

## Segurança, em resumo

- O `.env` do servidor só é lido pelo usuário `agrogestor` (`chmod 600`), e o
  serviço só consegue escrever na pasta `logs/`.
- O programa só escuta em `127.0.0.1`: de fora, só o Caddy chega nele.
- PIN e senha ficam só como hash; 5 erros bloqueiam o usuário, 20 erros do
  mesmo endereço bloqueiam o endereço.
- Cookie `Secure`, `HttpOnly` e `SameSite=Strict`; pedido vindo de outro site
  é recusado.
- `--exemplo` (usuários de teste com PIN conhecido) é recusado com o banco.
- Backup: o automático do RDS (passo 1.1) e, de vez em quando, uma cópia em
  CSV no seu computador com `dart run tool/copia_de_seguranca.dart` (sai sem
  o hash dos PINs e sem a folha).

---

## Monitoramento pelo Iosephus

O AgroGestor manda dois logs para o CloudWatch da AWS, sem abrir nenhuma porta
nova: a auditoria do MySQL (RDS) e o log de segurança do login do celular
(`seguranca.log`). O `erros.log` **não** vai para a AWS porque pode conter
nomes e valores.

### 1. Auditoria do RDS (MySQL)

1. No console da AWS, em **RDS > Grupos de opções** (Option groups), crie um
   grupo com motor `mysql` e a mesma versão principal do seu banco (por
   exemplo, `8.0` ou `8.4`).
2. Dentro do grupo, adicione a opção **`MARIADB_AUDIT_PLUGIN`** com estas
   configurações:
   - `SERVER_AUDIT_EVENTS`: `CONNECT,QUERY_DDL,QUERY_DCL`
   - `SERVER_AUDIT_EXCL_USERS`: `rdsadmin`
   - **Não** ligue `QUERY` nem `QUERY_DML`: isso gravaria toda consulta do
     app, com os valores, e aumentaria muito o custo do CloudWatch.
3. Em **RDS > Bancos de dados > Modificar**, associe esse grupo de opções ao
   banco (de preferência na janela de manutenção: ligar o plugin não reinicia
   o banco, mas tirá-lo depois reinicia).
4. Ainda em **Modificar**, na seção **Exportações de log** (Log exports),
   marque **Log de auditoria** (Audit log). Os registros passam a aparecer no
   grupo `/aws/rds/instance/<nome-do-banco>/audit`.

Documentação oficial da AWS:
<https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Appendix.MySQL.Options.AuditPlugin.html>

### 2. Agente do CloudWatch na EC2 do celular (Ubuntu 24.04 x86)

1. **Permissão da instância.** Associe um papel IAM (IAM Role) à EC2 do
   celular. Para dar o mínimo necessário, crie uma política só para o grupo
   `/agrogestor/campo/seguranca` (troque `REGIAO` e `CONTA` pelos seus):

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Action": [
           "logs:CreateLogGroup",
           "logs:PutRetentionPolicy"
         ],
         "Resource": "arn:aws:logs:REGIAO:CONTA:log-group:/agrogestor/campo/seguranca"
       },
       {
         "Effect": "Allow",
         "Action": [
           "logs:CreateLogStream",
           "logs:DescribeLogStreams",
           "logs:PutLogEvents"
         ],
         "Resource": "arn:aws:logs:REGIAO:CONTA:log-group:/agrogestor/campo/seguranca:*"
       }
     ]
   }
   ```

   Como alternativa mais simples, você pode anexar a política gerenciada
   `CloudWatchAgentServerPolicy`.
2. **Copiar a configuração.** No seu computador:

   ```bash
   scp -i ~/agrogestor.pem deploy/amazon-cloudwatch-agent.json ubuntu@IP-ELASTICO:~
   ```

   Esse arquivo manda apenas `/opt/agrogestor/logs/seguranca.log` para o grupo
   `/agrogestor/campo/seguranca` (stream `{instance_id}`, retenção de 30 dias)
   e roda o agente como o usuário `cwagent`, sem acesso ao `.env`.
3. **Instalar e ligar o agente.** No servidor:

   ```bash
   wget https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb
   sudo dpkg -i -E ./amazon-cloudwatch-agent.deb
   sudo chmod o+rx /opt/agrogestor /opt/agrogestor/logs
   sudo install -m 644 ~/amazon-cloudwatch-agent.json /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
   sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
   sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -m ec2 -a status
   ```

   Se o `seguranca.log` já existir, o usuário `cwagent` só precisa de leitura
   nele (`logs/` não contém o `.env`, que continua fechado com `chmod 600` para
   o usuário `agrogestor`).

Documentação oficial da AWS:
<https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/install-CloudWatch-Agent-on-EC2-commandline.html>

### 3. Lado do Iosephus

O cadastro do lado do Iosephus (organização, ativos e chave do coletor) fica no
guia do próprio Iosephus.
