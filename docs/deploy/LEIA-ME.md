# Colocar no ar

Este guia põe o **SystemAgro inteiro na internet**, com HTTPS, gravando no
MySQL da AWS (RDS): o caderno do campo (PIN) e o painel do escritório (senha
de administrador), abertos no PC e no celular como app instalável. Ninguém
precisa de terminal no dia a dia.

```
celular / PC ──HTTPS──> EC2 [ Caddy :443 ──> SystemAgro :8080 ] ──TLS──> RDS (MySQL)
                              painel com senha, /campo com PIN, /compras
```

- O **Caddy** pede e renova o certificado HTTPS sozinho.
- O **SystemAgro** é um programa só (`painel`, com o caderno do campo dentro),
  rodando como serviço do Linux: volta sozinho se cair e quando a EC2
  reinicia. Com `SYSTEMAGRO_DOMINIO` no `.env` ele fica no **modo online**:
  pede senha de administrador no painel, o cookie só viaja no HTTPS, só abre
  com o MySQL e recusa pedidos de outro endereço.
- O **RDS** só aceita conexão da EC2.
- No PC e no celular, a pessoa abre o endereço e toca em **Instalar** (veja
  [App instalável e APK](#app-instalável-e-apk)).

Os testes do modo online (senha, porta de entrada, app instalável, caderno
abrindo sem sinal) estão em `test/painel_web/painel_online_test.dart` e
`test/navegador/app_online.mjs`. O que não dá para ensaiar fora da AWS: o
console (passos 1 e 2), o DuckDNS e o certificado do Let's Encrypt. A
sequência do banco novo (passo 1) foi ensaiada num MySQL 8 com log binário
ligado e um administrador sem `SUPER`, como o `admin` do RDS.

Você vai precisar de: acesso ao console da AWS, o `.env` com o endereço do RDS,
a senha do administrador do RDS (para rodar os scripts) e, no seu computador
(Arch), o Dart, o `ssh` e a chave `.pem` da EC2.

---

## 1. RDS: o banco

Duas situações: um **banco novo** (você acabou de criar o RDS e ele está
vazio) ou um **banco que já existe** (o que veio do Projeto Integrador).

### Banco novo do zero

**a) Grupo de parâmetros, antes de criar o banco.** Com o backup ligado, o RDS
grava o log binário, e aí o MySQL só deixa criar os triggers de auditoria se
`log_bin_trust_function_creators` estiver em 1 (o `admin` do RDS não tem
`SUPER`). Em **RDS > Grupos de parâmetros > Criar** (Parameter groups >
Create): tipo de mecanismo **MySQL Community**, família **mysql8.4**, tipo
**DB Parameter Group**, nome `systemagro-mysql84`. Depois abra o grupo,
**Editar**, procure `log_bin_trust_function_creators`, ponha **1** e salve.
Sem isso, o primeiro script para com o erro 1419 (o `aplicar_sql` avisa).

**b) Criar o banco.** **RDS > Bancos de dados > Criar banco de dados**:

| Campo | O que escolher |
|---|---|
| Mecanismo | **MySQL**. Não use Aurora: a "Express configuration" cria um Aurora **PostgreSQL** com login só por IAM, que o SystemAgro não usa |
| Método | **Full configuration** (configuração completa) |
| Versão | a 8.4 mais nova |
| Modelo | Free tier (nível gratuito) |
| Identificador | `systemagro-db` |
| Usuário mestre | `admin`, credenciais **Self managed** (o Secrets Manager troca a senha sozinho e o `.env` pararia de funcionar). A senha você digita e guarda |
| Classe | `db.t4g.micro` (ou `db.t3.micro`), 20 GB gp3 |
| Conectividade | acesso público **Sim**, grupo de segurança novo com 3306 só do **Meu IP** (para rodar os scripts do seu computador) |
| Configuração adicional | nome do banco inicial **`systemagro`**; grupo de parâmetros `systemagro-mysql84`; backup automático ligado (7 dias, ou o que o plano deixar); proteção contra exclusão ligada |

> **Conta no plano gratuito (Free plan) da AWS:** ela fecha sozinha depois de 6
> meses ou quando os créditos acabam, e aí o site e o banco param. Antes da data
> que aparece no painel de custos, clique em **Upgrade plan**; os créditos que
> sobrarem continuam valendo.

**c) Rodar os scripts.** No seu computador, na raiz do systemagro, com o
`global-bundle.pem` na raiz e um `.env` com o endereço do banco novo:
`DB_HOST=` (o endpoint que aparece no RDS), `DB_PORT=3306`,
`DB_NAME=systemagro` e `DB_SSL_CA=global-bundle.pem`. `DB_USER` e
`DB_PASSWORD` ficam para o fim (o usuário do programa ainda não existe).
Se quiser outro nome para o banco da folha (opcional, ex.: `systemagro_folha`),
ponha `DB_FOLHA_NAME=` no `.env` **antes** de rodar o `folha.sql`.
Cada comando pede a senha do `admin`:

```bash
dart run tool/aplicar_sql.dart banco/systemagro.sql
dart run tool/aplicar_sql.dart banco/dados_da_fazenda_pi.sql   # opcional: os cadastros do PI
dart run tool/aplicar_sql.dart banco/roles.sql                 # pede a senha nova do systemagro_app
dart run tool/aplicar_sql.dart banco/folha.sql                 # folha (opcional)
dart run tool/aplicar_sql.dart banco/folha_usuario.sql         # pede a senha nova do folha_fazenda
dart run bin/testar_conexao.dart                               # tem que terminar com "OK"
```

- O `systemagro.sql` cria todas as tabelas, os 14 gatilhos e as 14 operações
  (as aplicações `Pulverização`, `Adubação` e `Formicida` e os serviços do
  café, como `Desbrota` e `Colheita manual`) no banco do `DB_NAME`, sem apagar
  nada. O
  `dados_da_fazenda_pi.sql` é opcional e carrega os cadastros do Projeto
  Integrador (4 áreas, 5 talhões, 11 aplicadores, 43 insumos e 18 compras).
- `roles.sql` e `folha_usuario.sql` têm só marcadores no lugar da senha e do
  nome do banco: o script troca `<NOME_DO_BANCO>` (`DB_NAME`) e
  `<NOME_DO_BANCO_DA_FOLHA>` (`DB_FOLHA_NAME`, ou `fazenda_folha`) e pede a
  senha no terminal, duas vezes e sem mostrar, sem gravar em arquivo nenhum.
  Pelo menos 12 caracteres, sem espaço, aspas nem barra invertida. Use senhas
  diferentes para os dois usuários e para o `admin`.
- No fim, ponha no `.env` `DB_NAME=systemagro`, `DB_USER=systemagro_app` e
  `DB_PASSWORD=` com a senha que você escolheu (e, se criou a folha,
  `DB_FOLHA_USER=folha_fazenda` e `DB_FOLHA_PASSWORD=`), e rode
  `dart run bin/testar_conexao.dart`: tem que terminar com "OK". Esse é o
  `.env` que vai para o servidor no passo 4.

### Limpar os dados para começar do zero

Para apagar áreas, talhões, insumos, aplicadores, compras, aplicações,
lançamentos do celular, notas e despesas, e manter o resto (tabelas,
gatilhos, usuários do MySQL, contas de administrador, configurações, as 14
operações que vêm com o SystemAgro e o banco da folha). Num banco que veio de
uma versão antiga, rode antes o `banco/servicos_campo.sql` (veja "Atualizar
para uma versão nova"): assim os serviços do café ficam com o perfil certo e
os trabalhadores que ficarem voltam para a equipe:

1. No console do RDS, tire um snapshot manual do `systemagro-db`
   (Actions > Take snapshot). É o único jeito de voltar atrás.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   dart run tool/limpar_dados.dart
   ```

   Ele pede a senha do `admin`, mostra quantas linhas de cada tabela vão sair,
   pergunta se as contas de trabalhador saem também e só apaga depois que
   você digita o nome do banco. Apaga tudo numa transação (com erro, nada
   sai), zera o histórico de alterações e a numeração (o próximo talhão volta
   a ser o nº 1). Recusa o banco `caderno_fazenda` do Projeto Integrador.

### Banco que já existe (veio do Projeto Integrador)

No console da AWS, em **RDS > Bancos de dados**, escolha o banco.

1. **Backup automático e proteção contra exclusão.** Clique em **Modificar**
   (Modify):
   - **Período de retenção de backup** (Backup retention period): 7 dias.
   - Marque **Ativar proteção contra exclusão** (Enable deletion protection).
   - Continuar > **Aplicar imediatamente** (Apply immediately).
2. **Snapshot antes dos scripts.** **Ações > Tirar snapshot** (Take
   snapshot), com um nome como `antes-systemagro-2026-12`.
3. **Rodar os scripts novos.** No seu computador, na pasta do systemagro, com o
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
   dart run tool/aplicar_sql.dart banco/parametros.sql
   dart run tool/aplicar_sql.dart banco/servicos_campo.sql
   dart run tool/aplicar_sql.dart banco/anos_de_uso.sql
   dart run tool/aplicar_sql.dart banco/gastos.sql
   dart run tool/aplicar_sql.dart banco/colheita.sql
   dart run tool/aplicar_sql.dart banco/dose_precisa.sql
   dart run tool/aplicar_sql.dart banco/balanca.sql
   dart run tool/aplicar_sql.dart banco/contagem_equipamentos_fotos.sql
   dart run tool/aplicar_sql.dart banco/calda_total.sql
   dart run tool/aplicar_sql.dart banco/receita_celular.sql
   dart run tool/aplicar_sql.dart banco/preco_insumo.sql
   dart run tool/aplicar_sql.dart banco/equipe_perfil.sql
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
| Nome | `systemagro` |
| Imagem | **Ubuntu Server 24.04 LTS**, arquitetura **64 bits (x86)** |
| Tipo | `t3.micro` basta |
| Par de chaves | crie um (`systemagro.pem`) e guarde bem: é a chave para entrar no servidor |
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

### Domínio próprio pela Cloudflare (opcional)

Um domínio comprado (por exemplo no Registro.br) pode ficar atrás do proxy da
Cloudflare, que esconde o IP do servidor e segura ataques. O SystemAgro aceita
vários endereços ao mesmo tempo, então o do DuckDNS continua funcionando
enquanto os celulares mudam.

1. **Cloudflare:** crie a conta grátis, adicione o domínio e crie dois
   registros **A**, `@` e `www`, com o **IP elástico**, por enquanto com a
   nuvem **cinza** (só DNS).
2. **Registro.br:** troque os servidores DNS do domínio pelos dois que a
   Cloudflare mostrar. Espere a Cloudflare dizer que o domínio está ativo.
3. **Publicar com os endereços**, separados por vírgula. O primeiro é o
   principal; o `www.` manda para o endereço sem www. O SSH continua pelo IP
   (ou pelo DuckDNS): pelo proxy da Cloudflare só passa o site.

   ```bash
   PATH=~/dart-oficial/dart-sdk/bin:$PATH bash deploy/publicar.sh ubuntu@IP-ELASTICO \
     meudominio.com.br,www.meudominio.com.br,fazenda-cafe.duckdns.org ~/systemagro.pem
   ```

   Mande a lista inteira em toda publicação. Se faltar um endereço que abre o
   site hoje, a instalação para e nada muda: o app instalado nos celulares
   abre um endereço só e pararia. Para tirar um de propósito, ponha
   `TIRAR_ENDERECO=fazenda-cafe.duckdns.org` na frente do comando.

   Com a nuvem cinza, o Caddy tira o certificado do domínio novo direto com o
   Let's Encrypt. No fim, o instalador diz se cada endereço já abre com
   cadeado. Só passe para o próximo passo com o "OK" do domínio novo.
4. **Na Cloudflare, antes de ligar o proxy:**
   - **SSL/TLS > Overview > Configure:** modo **Full (strict)**, escolhido à
     mão (vem no automático). No modo Flexible o site fica dando voltas entre
     http e https e não abre.
   - **SSL/TLS > Edge Certificates:** o certificado do domínio precisa estar
     **Active** (a Cloudflare leva de 15 minutos a 24 horas depois de ativar o
     domínio). Com a nuvem laranja antes disso, o site pode sair do ar.
   - Na mesma tela, **Always Use HTTPS** desligado. O Caddy já manda para o
     HTTPS, e a renovação do certificado passa pela porta 80.
   - **Caching > Configuration > Browser Cache TTL:** **Respect Existing
     Headers**. Sem isso, a Cloudflare pode mandar o celular guardar o CSS e
     o JavaScript por horas, e a tela fica antiga depois de publicar.
   - **Agent Readiness > Overview:** desligue **Share site and page
     insights**. Vem ligado e conta a buscadores e IAs quais páginas o site
     tem e quanto são acessadas (o conteúdo não vai).
   - Não ligue **Bot Fight Mode**, **Under Attack Mode** nem **Rocket
     Loader** (atrapalham o envio do celular em segundo plano e as telas),
     nem crie regra de "Cache Everything".
5. Ligue a nuvem **laranja** (proxy) nos dois registros, espere uns 5 minutos,
   entre no site e confira se passa pela Cloudflare e se o IP do login é o da
   sua internet:

   ```bash
   curl -s -o /dev/null -D - https://meudominio.com.br/entrar | grep -iE '^(server|cache-control)'
   ssh -i ~/systemagro.pem ubuntu@IP-ELASTICO 'sudo grep login_ok /opt/systemagro/logs/seguranca.log | tail -n 1'
   ```

   O primeiro mostra `server: cloudflare` e `no-store`. Se algo der errado,
   voltar a nuvem para cinza põe tudo como antes.

O que a Cloudflare guarda: ela decide pela extensão do endereço (`.csv`,
`.css`, `.js`, `.png`...), sem olhar se a pessoa tem login. Por isso toda
resposta do SystemAgro sai com `Cache-Control: no-store`, menos os arquivos
fixos (CSS, ícones, service worker), que não têm dado da fazenda.

O IP de quem usa: pela Cloudflare, a conexão chega de uma faixa dela e o IP
verdadeiro vem no `CF-Connecting-IP`. O Caddy só passa esse IP para o
SystemAgro quando a conexão vem mesmo de uma faixa da Cloudflare
(`deploy/cloudflare-faixas.txt`, atualizada pelo instalador a cada
publicação). Assim o limite de PINs errados e o log de segurança continuam
vendo cada pessoa, e ninguém inventa um IP mandando o cabeçalho direto. Pela
Cloudflare o site também atende IPv6: lá o limite de 20 erros conta a rede da
pessoa (`/64`), porque trocar de IP dentro dela é de graça. No log do Caddy
(`/var/log/caddy/acesso.log`), o `remote_ip` passa a ser o da Cloudflare e o IP
verdadeiro fica em `request.headers.Cf-Connecting-Ip`.

**APK e celulares:** o APK abre um endereço só. Gere outro para o domínio novo
com a mesma chave e um número maior (`APK_CODIGO=2 bash deploy/apk/gerar_apk.sh
meudominio.com.br`); ele instala por cima do antigo. O `APK_SHA256` não muda.
**Antes** de instalar, abra o app antigo em cada celular e confira que não
ficou nada esperando sinal: o que fica guardado sem sinal pertence ao endereço
antigo. Depois do novo, cada pessoa entra de novo.

**Depois que todos mudarem:** feche as portas 80 e 443 da EC2 para tudo que
não for da Cloudflare, para ninguém contornar o proxy pelo IP. No PC, com a
AWS CLI:

```bash
aws login
bash deploy/so_pela_cloudflare.sh conferir meudominio.com.br
bash deploy/so_pela_cloudflare.sh fechar meudominio.com.br
```

O `conferir` só olha. O `fechar` libera as faixas da Cloudflare, tira a regra
aberta para todo mundo, confere de fora e, se o site parar de abrir, reabre
sozinho. Para desfazer, use `abrir` no lugar de `fechar`. O endereço do
DuckDNS para de abrir o site: na publicação seguinte, tire-o da lista com
`TIRAR_ENDERECO=fazenda-cafe.duckdns.org`. O SSH não muda.

Uma vez por ano, rode o `fechar` de novo: ele troca no grupo de segurança as
faixas de IP que a Cloudflare mudou, sem perguntar nada. Publicar atualiza
essas faixas só no Caddy.

**Renovação do certificado:** com a nuvem laranja, o Let's Encrypt chega no
Caddy pela porta 80, por dentro da Cloudflare (testado no Caddy 2.6.2 atrás de
um proxy que abre o TLS). Por isso o `fechar` deixa a porta 80 aberta para a
Cloudflare, e o `conferir` olha esse caminho.

## 4. Publicar (um comando, do seu computador)

Da raiz do repositório, no seu computador:

```bash
git pull
ENV_SERVIDOR=~/caminho/do/.env bash deploy/publicar.sh ubuntu@IP-ELASTICO fazenda-cafe.duckdns.org ~/systemagro.pem
```

**Dart oficial.** O `publicar.sh` precisa do Dart oficial do Google, que gera
programas que abrem em qualquer Linux. O `dart` do pacman (Arch) é compilado
para o glibc do Arch, mais novo que o do Ubuntu do servidor, e lá o programa
para com `GLIBC_2.xx not found`. No Arch, baixe o oficial numa pasta à parte
(não precisa desinstalar o do pacman) e use só para publicar:

```bash
curl -LO https://storage.googleapis.com/dart-archive/channels/stable/release/3.13.7/sdk/dartsdk-linux-x64-release.zip
unzip -q -o dartsdk-linux-x64-release.zip -d ~/dart-oficial && rm dartsdk-linux-x64-release.zip
PATH=~/dart-oficial/dart-sdk/bin:$PATH ENV_SERVIDOR=.env bash deploy/publicar.sh ubuntu@IP-ELASTICO fazenda-cafe.duckdns.org ~/systemagro.pem
```

O `deploy/publicar.sh` compila o programa no seu computador (roda em
qualquer Linux 64 bits x86 recente), copia para a EC2 e roda lá o
`deploy/instalar_no_servidor.sh`, que:

1. instala o Caddy (se faltar) e cria o usuário restrito `systemagro`;
2. põe o programa e as telas em `/opt/systemagro` (as telas ficam em
   `/opt/systemagro/assets`);
3. na primeira vez, instala o `.env` que você mandou (`chmod 600`) e acerta
   sozinho `SYSTEMAGRO_DOMINIO`, `DB_SSL_CA` (baixa o certificado do RDS),
   `APP_ENV=producao` e `CAMPO_CHAVE_SESSAO` (gerada com `openssl`); apaga as
   linhas `DB_ADMIN_*`, porque a senha de administrador do banco não fica no
   servidor. Nas atualizações, o `.env` de lá não é trocado;
4. confere a conexão com o RDS (`testar_conexao`) e para se falhar;
5. instala e liga o serviço `systemagro` (`deploy/systemagro.service`) e
   desliga o antigo `agrogestor-campo`, se existir;
6. põe o seu endereço no Caddy e espera o SystemAgro responder.

O `.env` que você manda precisa ter pelo menos `DB_HOST`, `DB_PORT`,
`DB_NAME`, `DB_USER=systemagro_app` e `DB_PASSWORD`. Use o usuário do
programa, **nunca** o `admin`. Coloque também:

- `SYSTEMAGRO_DONO=` com o nome que você vai dar ao seu administrador no
  passo 5 (ex.: `SYSTEMAGRO_DONO=João`). Só o dono cria administradores pelo
  site e vê a folha.
- Para a folha online (opcional): `DB_FOLHA_USER` e `DB_FOLHA_PASSWORD`, o
  usuário só da folha ([`docs/folha/LEIA-ME.md`](../folha/LEIA-ME.md)), com
  permissão para entrar a partir da EC2. Sem eles, a tela Folha explica o que
  falta e o resto funciona normal. A folha nunca é guardada em arquivo no
  servidor.

O serviço já vem com o fuso de São Paulo (a EC2 vem em UTC; sem isso, depois
das 21h o "dia de hoje" sairia errado). Sem o banco ele não abre, em vez de
abrir em memória e perder lançamentos; o systemd tenta de novo a cada 5
segundos.

Em menos de um minuto, `https://fazenda-cafe.duckdns.org/` abre com cadeado.

### Sem o PC de casa: pelo navegador, no CloudShell da AWS

Quando o computador com o Dart, o `.env` e a chave SSH não está por perto, dá
para publicar de qualquer outro, só com o navegador. Precisa da entrada na conta
da AWS e da senha do administrador do banco.

1. Entre em <https://us-east-2.console.aws.amazon.com/cloudshell/home?region=us-east-2>.
   É o terminal da própria AWS, e abre na página.
2. Quando aparecer uma linha terminando em `$`, cole e aperte Enter:

   ```bash
   bash <(curl -fsSL https://raw.githubusercontent.com/joaoheliodev/agrogestor/main/deploy/pela_aws.sh)
   ```
3. Em uns 5 minutos ele pede a senha do administrador do banco. Ela não aparece
   enquanto se digita. No fim, tem que aparecer **PRONTO**.

O `deploy/pela_aws.sh` publica o que está na `main` do GitHub:

- baixa o Dart oficial e compila ali mesmo (cabe na memória do CloudShell);
- abre a porta 22 da EC2 só para o endereço daquele CloudShell, com a descrição
  "publicar pela AWS (sai sozinha)", e tira a regra no fim, mesmo se parar no
  meio. Se a página fechar de repente e a regra ficar, a próxima vez tira;
- entra com o EC2 Instance Connect, que já vem no Ubuntu da AWS, com uma chave
  feita na hora. A `systemagro.pem` não sai do computador de casa;
- muda o banco a partir do servidor, que já alcança o RDS. A senha vai pela
  conexão cifrada direto para o programa, sem ficar em arquivo nenhum. A lista
  dos scripts da versão está em `BANCO`, no começo do arquivo: **quem criar um
  script novo em `banco/` atualiza essa lista**, com o `banco/folha.sql` sempre por
  último, porque ele passa para o banco da folha;
- instala com o mesmo `deploy/instalar_no_servidor.sh`: se o banco não estiver
  pronto, o site continua na versão antiga.

## 5. Primeiro administrador

Na primeira vez, o instalador avisa que falta administrador. Crie o seu (a
senha só passa pelo seu teclado):

```bash
ssh -t -i ~/systemagro.pem ubuntu@IP-ELASTICO 'cd /opt/systemagro && sudo -u systemagro ./campo --mysql --novo-usuario'
```

Escolha **administrador**, o mesmo nome que está em `SYSTEMAGRO_DONO` e uma
senha com pelo menos 8 letras. Depois disso, tudo é pelo site:

- outros administradores: em **Equipe** (só você cria, troca a senha deles e
  desativa; cada ação pede a sua senha de novo);
- trabalhadores: em **Cadastros** (nome e PIN de 6 números); quem sair da
  fazenda você desativa em **Equipe**.

Se esqueceu o `SYSTEMAGRO_DONO`, o instalador avisa e mostra o comando para
acrescentar.

## 6. Usar

- **Todo mundo** abre `https://fazenda-cafe.duckdns.org/`, vê "Bem-vindo ao
  sistema AgroGestor" e toca em **Iniciar**. No celular abre o login do
  funcionário; no computador, o do administrador. No alto do login dá para
  trocar:
  - **Funcionário:** toca no nome e digita o PIN. Funciona sem sinal: o que
    for anotado fica no celular e vai sozinho quando o sinal voltar.
  - **Administrador:** escolhe o nome e digita a senha. Abre o painel, com o
    menu do lado esquerdo (no celular, no botão **Menu**). A sessão dura 12
    horas; **Sair** fica no fim do menu.
- **Folha** (só você): aparece no menu só para o dono. Pede a sua senha de
  novo, fecha sozinha depois de 10 minutos parada e ao sair. Mostra quanto
  pagar e quando, os resumos do ano, o histórico de cada funcionário e traz
  a aba da folha do ano (CSV), com conferência antes de gravar.
- **Minha senha:** cada administrador troca a própria em **Equipe**.
- Quem já entrou e abre o endereço vai direto para a tela dele.

## App instalável e APK

- **Android (Chrome) e PC (Chrome ou Edge):** no login aparece o botão
  **Instalar neste celular** ou **Instalar neste aparelho** (ou o ícone de
  instalar na barra de endereço). O app fica com ícone próprio e abre em tela
  cheia.
- **iPhone (Safari):** **Compartilhar** > **Adicionar à Tela de Início**.
- O app se atualiza sozinho quando o servidor é atualizado.
- **APK (opcional):** com o site no ar, rode no seu computador
  `bash deploy/apk/gerar_apk.sh fazenda-cafe.duckdns.org`. Ele baixa o
  Android SDK, cria a chave que assina o APK em `~/systemagro-apk` (guarde
  cópia da chave e do arquivo da senha: sem eles não dá para atualizar o app)
  e mostra duas linhas, `APK_PACOTE=...` e `APK_SHA256=...`, para pôr no
  `/opt/systemagro/.env` (depois `sudo systemctl restart systemagro`). Elas
  ligam o `https://SEU-ENDERECO/.well-known/assetlinks.json`; sem ele o APK
  abre com a barra do navegador em cima. Mande o APK por WhatsApp ou cabo.
  O APK copia o ícone do site: mudou o ícone, publique antes de gerar outro (o
  script confere) e use um número maior (`APK_VERSAO=1.2.0 APK_CODIGO=3`).
- Desde 30/09/2026, no Brasil, apps instalados pelas lojas (Play Store
  inclusive) precisam de desenvolvedor verificado. APK mandado como arquivo
  ainda não entra nessa regra, mas o Google planeja estender em 2027.

---

## Atualizar para uma versão nova

O mesmo comando do passo 4, sem o `ENV_SERVIDOR`:

```bash
git pull
bash deploy/publicar.sh ubuntu@IP-ELASTICO fazenda-cafe.duckdns.org ~/systemagro.pem
```

Se a versão nova trouxer script SQL, rode antes (com snapshot). Se esquecer,
o publicar para sem trocar nada: o servidor confere o banco com a versão nova
antes de desligar a antiga, e o site continua no ar na versão anterior.
Como a chave das sessões está no `.env`, ninguém precisa entrar de novo.

### Cadastro e perfil da equipe (dezembro de 2026)

Esta versão precisa do `banco/equipe_perfil.sql`, que acrescenta ao cadastro da
equipe o que faltava e cria as tabelas dos dias, das faltas e dos atestados. Ele só
acrescenta, pode rodar de novo, e quem já está cadastrado continua valendo. O site
que está no ar continua funcionando depois dele.

O salário fica no banco da folha: para usar **Salário bruto e líquido**, rode
também o `banco/folha.sql`, mesmo que ele já tenha sido rodado antes. Sem ele, o
resto da tela funciona, e só o salário avisa que falta.

Pelo navegador, o `deploy/pela_aws.sh` já leva os dois arquivos: depois do passo 1,
é só rodar ele e pular para o passo 4. Pelo computador:

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/equipe_perfil.sql   # pede a senha do admin
   dart run tool/aplicar_sql.dart banco/folha.sql           # pede a senha do admin
   dart run bin/testar_conexao.dart                         # tem que terminar com "OK"
   ```
3. Publique com o Dart oficial, como no passo 4.
4. Em **Equipe > Equipe toda**, olhe quem ficou com **Falta o sobrenome** e marque
   quem não é do campo.

### Dose com mais precisão (dezembro de 2026)

Esta versão precisa do `banco/dose_precisa.sql`, que guarda a dose da aplicação
com seis casas em vez de três. Nenhuma dose muda, pode rodar de novo, e o site
que está no ar continua funcionando depois dele.

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/dose_precisa.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                        # tem que terminar com "OK"
   ```
3. Publique com o Dart oficial, como no passo 4.

### Colheita do café (dezembro de 2026)

Esta versão precisa de dois scripts no banco que já está no ar, em qualquer
ordem: o `banco/gastos.sql`, da tela Gastos, e o `banco/colheita.sql`, que
acrescenta o peso e o valor do alqueire de cada talhão, os temporários (dia em
que chegaram e saíram), a chave Pix da equipe, os quilos da balança e os
pagamentos da colheita. Nenhum dos dois apaga nada, podem rodar de novo, e o
site que está no ar continua funcionando depois deles.

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/gastos.sql     # pede a senha do admin
   dart run tool/aplicar_sql.dart banco/colheita.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                    # tem que terminar com "OK"
   ```

   Se o `testar_conexao` pedir outro script, rode também.
3. Publique com o Dart oficial, como no passo 4.
4. No painel, preencha **Colheita > Peso e valor** e cadastre a turma em
   **Equipe > Temporários**.

O celular dos funcionários pega a tela nova sozinho na próxima vez que abrir com
sinal. Os serviços da colheita passam a contar em `alqueires`.

### Arquivo da balança (dezembro de 2026)

Esta versão precisa do `banco/balanca.sql`, que guarda os arquivos da balança e
quem é quem neles. Ele vem depois do `banco/colheita.sql`, só acrescenta, pode
rodar de novo, e o site que está no ar continua funcionando depois dele.

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/balanca.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                   # tem que terminar com "OK"
   ```
3. Publique com o Dart oficial, como no passo 4.
4. Confira os talhões em **Cadastros** antes do primeiro arquivo: a tela pergunta
   qual é cada talhão da balança, e ele precisa estar na lista.

### Contagem do galpão, vários equipamentos e fotos do celular (dezembro de 2026)

Esta versão precisa do `banco/contagem_equipamentos_fotos.sql`, que cria quatro
tabelas: a das contagens, a de quanto cada equipamento fez e as duas das fotos.
Ele só acrescenta, pode rodar de novo, em qualquer ordem com o da balança, e o
site que está no ar continua funcionando depois dele.

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/contagem_equipamentos_fotos.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                                       # tem que terminar com "OK"
   ```
3. Publique com o Dart oficial, como no passo 4.

O celular dos funcionários pega a tela nova, com as fotos, na próxima vez que
abrir com sinal. O painel aberto no computador (`--mysql`) passa a pedir a senha
do administrador: veja "Abrir o painel no computador", no fim deste guia.

### Aba Preço (dezembro de 2026)

Esta versão precisa do `banco/preco_insumo.sql`, que cria a tabela do preço de
cada produto. Ele só acrescenta e pode rodar de novo, e o site que está no ar
continua funcionando depois dele.

Pelo navegador, o `deploy/pela_aws.sh` já leva o arquivo. Pelo computador:

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/preco_insumo.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                        # tem que terminar com "OK"
   ```
3. Publique com o Dart oficial, como no passo 4.

A aba é temporária. Para tirar, veja [`docs/preco/LEIA-ME.md`](../preco/LEIA-ME.md).

### Receita no celular (dezembro de 2026)

Esta versão precisa do `banco/receita_celular.sql`, que acrescenta à anotação do
celular o total de calda e a receita de cada produto. Ele só acrescenta e pode
rodar de novo, e o site que está no ar continua funcionando depois dele.

Pelo navegador, o `deploy/pela_aws.sh` já leva o arquivo. Pelo computador:

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/receita_celular.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                           # tem que terminar com "OK"
   ```
3. Publique com o Dart oficial, como no passo 4.

### Total de calda (dezembro de 2026)

Esta versão precisa do `banco/calda_total.sql`, que acrescenta à aplicação os
litros de calda ao todo. Ele só acrescenta e pode rodar de novo, e o site que está
no ar continua funcionando depois dele. As aplicações antigas ficam sem o total,
que dá para escrever em **Correções**.

Pelo navegador, o `deploy/pela_aws.sh` já leva o arquivo. Pelo computador:

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/calda_total.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                       # tem que terminar com "OK"
   ```
3. Publique com o Dart oficial, como no passo 4.

### Menu do lado esquerdo, tela inicial e cópia dos dados (23/12/2026)

Esta versão precisa do `banco/anos_de_uso.sql` no banco que já está no ar. Ele
só cria a tabela `copia_dados`, que guarda quando foi baixada a última cópia
(o painel lembra de baixar outra depois de 35 dias). Não mexe em nenhum dado e
pode rodar de novo.

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco:

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/anos_de_uso.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                       # tem que terminar com "OK"
   ```

3. Publique com o Dart oficial, como no passo 4.

Quem já está com o sistema aberto continua dentro; o celular troca de tela
sozinho na próxima vez que abrir com sinal. O instalador também passa a baixar
de novo o certificado do RDS, a cortar conexão parada no Caddy e a reiniciar o
servidor às 3h30 quando uma atualização de segurança do Ubuntu precisar (veja
[`docs/durabilidade/LEIA-ME.md`](../durabilidade/LEIA-ME.md)).

### Serviços do café (dezembro de 2026)

Esta versão precisa do `banco/servicos_campo.sql` no banco que já está no ar.
Ele acrescenta o perfil das operações, as plantas do talhão, a equipe (com e
sem celular, sem salário), a produção por pessoa e os serviços aprovados, e
cria os 12 serviços do café que faltam. Não apaga nada e pode rodar de novo.

1. No console do RDS, tire um snapshot manual do `systemagro-db`.
2. Na raiz do repositório, com o `.env` do banco (o mesmo do passo 1):

   ```bash
   git checkout main && git pull
   dart run tool/aplicar_sql.dart banco/servicos_campo.sql   # pede a senha do admin
   dart run bin/testar_conexao.dart                          # tem que terminar com "OK"
   ```

3. Se for limpar os dados para começar do zero, é agora
   (`dart run tool/limpar_dados.dart`, veja acima).
4. Publique com o Dart oficial, como no passo 4:

   ```bash
   PATH=~/dart-oficial/dart-sdk/bin:$PATH bash deploy/publicar.sh ubuntu@IP-ELASTICO fazenda-cafe.duckdns.org ~/systemagro.pem
   ```

Os trabalhadores que já existiam entram sozinhos na equipe. Quem for
cadastrado depois entra na hora do cadastro.

## Ver o que está acontecendo

```bash
systemctl status systemagro                      # está rodando?
journalctl -u systemagro -n 100                  # o que ele escreveu
sudo cat /opt/systemagro/logs/erros.log          # erros com detalhe
sudo tail /opt/systemagro/logs/seguranca.log     # logins e bloqueios
sudo tail /var/log/caddy/acesso.log              # acessos HTTPS em JSON (rotação 10 MiB, até 5 arquivos)
journalctl -u caddy -n 50                        # HTTPS e certificado
```

O `deploy/amazon-cloudwatch-agent.json` envia também o log JSON do Caddy
(`/var/log/caddy/acesso.log`) para o grupo `/systemagro/caddy/acesso` no
CloudWatch (retenção de 30 dias), para registrar varreduras de caminhos (como
`/.env` e `/wp-admin`) e erros 401/403.

Esse log não guarda o que as telas dizem. O recado depois de salvar vai no
endereço da página e pode ter nome de funcionário ou valor: o `deploy/Caddyfile`
troca o recado, o texto procurado e a pessoa da Folha por `oculto` e tira o
`Referer` e o `Location`, que repetem o endereço. Parâmetro novo com nome,
documento ou valor entra na mesma lista.

## Quando algo dá errado

| O que aparece | O que fazer |
|---|---|
| `FALHOU: Banco de dados na AWS está offline` no `testar_conexao` ou no `journalctl` | Falta a regra do passo 2.2 no grupo de segurança do RDS, ou o `DB_HOST` está errado. |
| `Access denied` | Usuário ou senha do `.env` errados. Para não errar a senha, gere uma com `openssl rand -hex 16`, ponha no `.env` e cole a mesma (Ctrl+Shift+V) quando o `roles.sql` pedir. |
| `GLIBC_2.xx not found` ou "não abre neste servidor" | O programa foi compilado com o Dart do pacman. Publique com o Dart oficial (veja "Dart oficial" no passo 4). |
| `O banco está atrasado em relação ao programa` | Rode os scripts que ele listar (passo 1.3). |
| O site não abre ou dá erro de certificado | Portas 80 e 443 fechadas no grupo de segurança da EC2, ou o DuckDNS com outro IP. Veja `journalctl -u caddy`. |
| Um endereço parou de abrir e os outros abrem | Ele ficou fora da lista na última publicação. Publique de novo com a lista inteira. |
| Pela Cloudflare: "muitos redirecionamentos" (`ERR_TOO_MANY_REDIRECTS`) | O modo de SSL/TLS da Cloudflare está em Flexible. Troque para **Full (strict)**. |
| Pela Cloudflare: erro 525 ou 526 | O Caddy ainda não tem o certificado do domínio. Volte a nuvem para cinza, espere `https://` abrir com cadeado e ligue de novo. |
| Pela Cloudflare: erro 521 ou 522 | O servidor não respondeu: EC2 parada, Caddy parado ou grupo de segurança sem uma faixa da Cloudflare. |
| Depois de publicar, a tela continua antiga | Cloudflare > Caching > Configuration: **Browser Cache TTL** em **Respect Existing Headers** e **Purge Everything** uma vez. |
| Todo mundo precisa entrar de novo depois de reiniciar | Falta `CAMPO_CHAVE_SESSAO` no `/opt/systemagro/.env`. |
| Trabalhador travado depois de errar o PIN | Troque o PIN dele em Cadastros. |
| Administrador travado depois de errar a senha | Outro administrador troca a senha, ou no servidor: `cd /opt/systemagro && sudo -u systemagro ./campo --mysql --usuarios`. |
| `Pedido recusado` ao abrir o site | O `SYSTEMAGRO_DOMINIO` do `.env` não é o endereço que o navegador usou. Rode o `publicar.sh` com o endereço certo. |
| O APK abre com a barra de endereço em cima | Faltam `APK_PACOTE` e `APK_SHA256` no `.env` do servidor (veja App instalável e APK). |
| Horário dos lançamentos 3 horas adiantado | O serviço foi instalado sem a linha `Environment=TZ=America/Sao_Paulo`. |

## Segurança, em resumo

- O `.env` do servidor só é lido pelo usuário `systemagro` (`chmod 600`), e o
  serviço só consegue escrever na pasta `logs/`.
- O programa só escuta em `127.0.0.1`: de fora, só o Caddy chega nele.
- PIN e senha ficam só como hash; 5 erros bloqueiam o usuário, 20 erros do
  mesmo endereço bloqueiam o endereço.
- O painel só abre com senha de administrador (sessão de 12 horas); o
  trabalhador só entra no caderno do campo, com PIN (sessão de 30 dias).
- No computador com `--mysql`, assim que existe um administrador ativo no
  banco, o painel local também passa a pedir a senha dele. Os cookies continuam
  `HttpOnly` e `SameSite=Strict`, mas sem `Secure` (porque no computador o
  endereço é `http://127.0.0.1`). A folha e a gestão de administradores
  continuam só no site na internet.
- Criar, desativar ou trocar a senha de administrador: só o dono
  (`SYSTEMAGRO_DONO`), com a senha dele digitada de novo. Senha errada nessa
  hora conta como erro de login.
- Folha: só o dono, só online, com a senha de novo; fecha em 10 minutos
  parada. Nenhum valor nem nome da folha vai para os logs, e o nome do
  funcionário não aparece no endereço da página.
- Cookie `Secure`, `HttpOnly` e `SameSite=Strict` (online); pedido vindo de
  outro site ou para outro endereço é recusado.
- Telas com dados da fazenda não ficam guardadas no navegador; o aparelho só
  guarda a tela do caderno do campo (sem dados) para abrir sem sinal.
- `--exemplo` (usuários de teste com PIN conhecido) é recusado com o banco e
  no modo online.
- Backup: o automático do RDS (passo 1) e, uma vez por mês, **Ajustes > Cópia
  dos dados** no painel (ou `dart run tool/copia_de_seguranca.dart` no
  computador): um `.zip` com todas as tabelas, sem senha, PIN nem folha. Para
  voltar num banco novo e vazio, `dart run tool/voltar_copia.dart arquivo.zip`.

### Abrir o painel no computador

- **Em memória** (`dart run bin/painel.dart` ou `dart run bin/caderno.dart --web`,
  sem `--mysql`): continua aberto sem senha, mesmo se houver usuários criados no
  teste.
- **Com o MySQL** (`dart run bin/painel.dart --mysql` ou
  `dart run bin/caderno.dart --mysql --web`):
  - Enquanto não existir nenhum administrador ativo no banco, o painel abre sem
    senha para o primeiro uso (e o aviso no terminal mostra que a senha está
    desligada).
  - Assim que o primeiro administrador ativo for criado (por exemplo com
    `dart run bin/campo.dart --mysql --usuarios`), o painel local passa a pedir
    a senha dele no próximo acesso — sem precisar reiniciar — e continua pedindo
    daí em diante.
  - Se o banco cair durante o uso, o painel responde `503` ("O sistema está sem
    o banco de dados") e nunca abre sem conferir a senha.
  - A opção **Minha senha** aparece em **Equipe** para o administrador logado;
    criar, desativar ou trocar a senha de outros administradores continua pelo
    terminal (`bin/campo.dart --mysql --usuarios`) ou pelo site online (dono),
    e a **Folha** continua só no site online.
  - Para manter a sessão entre reinícios no computador, defina
    `CAMPO_CHAVE_SESSAO` (pelo menos 16 letras) no `.env` ou no ambiente; se
    não estiver definida, uma chave nova é gerada ao abrir.

---

## Monitoramento pelo Iosephus

O SystemAgro manda dois logs para o CloudWatch da AWS, sem abrir nenhuma porta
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
   `/systemagro/campo/seguranca` (troque `REGIAO` e `CONTA` pelos seus):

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
         "Resource": "arn:aws:logs:REGIAO:CONTA:log-group:/systemagro/campo/seguranca"
       },
       {
         "Effect": "Allow",
         "Action": [
           "logs:CreateLogStream",
           "logs:DescribeLogStreams",
           "logs:PutLogEvents"
         ],
         "Resource": "arn:aws:logs:REGIAO:CONTA:log-group:/systemagro/campo/seguranca:*"
       }
     ]
   }
   ```

   Como alternativa mais simples, você pode anexar a política gerenciada
   `CloudWatchAgentServerPolicy`.
2. **Copiar a configuração.** No seu computador:

   ```bash
   scp -i ~/systemagro.pem deploy/amazon-cloudwatch-agent.json ubuntu@IP-ELASTICO:~
   ```

   Esse arquivo manda apenas `/opt/systemagro/logs/seguranca.log` para o grupo
   `/systemagro/campo/seguranca` (stream `{instance_id}`, retenção de 30 dias)
   e roda o agente como o usuário `cwagent`, sem acesso ao `.env`.
3. **Instalar e ligar o agente.** No servidor:

   ```bash
   wget https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb
   sudo dpkg -i -E ./amazon-cloudwatch-agent.deb
   sudo chmod o+rx /opt/systemagro /opt/systemagro/logs
   sudo install -m 644 ~/amazon-cloudwatch-agent.json /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
   sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
   sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -m ec2 -a status
   ```

   Se o `seguranca.log` já existir, o usuário `cwagent` só precisa de leitura
   nele (`logs/` não contém o `.env`, que continua fechado com `chmod 600` para
   o usuário `systemagro`).

Documentação oficial da AWS:
<https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/install-CloudWatch-Agent-on-EC2-commandline.html>

### 3. Lado do Iosephus

O cadastro do lado do Iosephus (organização, ativos e chave do coletor) fica no
guia do próprio Iosephus.
