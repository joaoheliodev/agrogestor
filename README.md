<img src="lib/painel_web/assets/icones/icone-192.png" width="88" alt="Logo do SystemAgro: a letra A desenhada em listras verdes">

# SystemAgro · Caderno de Campo da fazenda

Sistema da fazenda de café para controlar o que se gasta em insumos: aplicações
por talhão, estoque no galpão, compras e notas fiscais e folha de pagamento. A
secretária lança cada gasto e cada cheque, confere com o banco e tira um PDF
simples para a dona da fazenda. Na colheita, controla quanto cada pessoa colheu
e o que já recebeu. O trabalhador anota a aplicação ou a colheita no celular e o
administrador aprova antes de entrar no sistema.

Começou como Projeto Integrador (Ciência da Computação, UNIFEOB, 2026/2) e
continua aqui. A documentação da faculdade está em
[`docs/historico/`](docs/historico/).

---

## O que tem

| Programa | Para quê | Onde roda |
|---|---|---|
| **Caderno** (`bin/caderno.dart`) | Menu no terminal: cadastros, registrar aplicação, consultas, desperdício, calculadora, corrigir e excluir, registro rápido, painel em texto, notas fiscais e compras, despesas e cheques, folha de pagamento. | Computador do escritório |
| **Painel web** (`bin/painel.dart`) | O menu fica do lado esquerdo, por assunto: Início e Aprovações; **Campo** (Nova aplicação, Serviços, Colheita, Histórico); **Galpão** (Estoque, Compras e notas); **Relatórios** (Talhão e safra, Preço, Desperdício); **Dinheiro** (Gastos e, para o dono, Folha); **Ajustes** (Cadastros, Equipe, Correções, Parâmetros, Cópia dos dados); e Ajuda. Serve também a tela do celular em `/campo/`. | **Online** (servidor na AWS, com HTTPS e login de administrador) ou no computador, em `http://127.0.0.1:8080/`, com a mesma senha de administrador |
| **Registro pelo celular** (`/campo/` do painel, ou `bin/campo.dart` sozinho) | O trabalhador anota a aplicação no celular, mesmo sem sinal (envia quando volta). O administrador aprova, corrige ou recusa. Só a aprovação grava a aplicação. | Junto com o painel online; abre no navegador ou como app instalado |
| **Notas fiscais** (`bin/notas.dart`) | Lê o XML da NF-e e a planilha "Nf 2026", confere e consulta gastos. Também é a opção 12 do Caderno. | Computador do escritório |

Todos usam o mesmo banco MySQL (RDS na AWS). Sem banco, abrem em memória para
testar.

### Online: site no PC e app no celular

Com `--dominio=fazenda.duckdns.org` (ou `SYSTEMAGRO_DOMINIO` no `.env`), o
painel vira o sistema online:

- a página inicial diz **"Bem-vindo ao sistema AgroGestor"** e tem um botão,
  **Iniciar**, que abre o login. No alto do login dá para trocar entre
  **Funcionário** (nome e PIN) e **Administrador** (nome e senha). O nome
  AgroGestor só aparece ali; no resto o sistema se chama SystemAgro;
- sem login, nada do painel abre; a sessão do administrador dura 12 horas;
- o dono (`SYSTEMAGRO_DONO`) cuida dos administradores em **Equipe** e é
  o único que vê a **Folha**, com a senha pedida de novo;
- o celular e o painel podem ser **instalados** como app (Android, iPhone e
  PC), e a tela do celular abre sem sinal depois da primeira vez;
- o APK do Android sai do próprio site (`deploy/apk/gerar_apk.sh`).

Online ele exige o MySQL e a `CAMPO_CHAVE_SESSAO`, e recusa `--exemplo`. Para
ver no computador como fica: `dart run test/navegador/painel_online_servidor.dart`
(dados de teste, em memória) e abra `http://127.0.0.1:8085/`.

### Regras da fazenda

1. **A área contém os talhões.** Escolhe a área e só os talhões dela aparecem.
   Um lançamento do celular é de uma área só.
2. **Uma aplicação pode ter mais de um aplicador**: vários equipamentos e
   várias pessoas em "Quem aplicou".
3. **Toda lista do celular tem "Outro"** com texto livre. O administrador
   resolve na aprovação (cadastra na hora ou escolhe o certo).
4. **Valor fora do comum** (calda acima de 1000 L/ha, dose 10 vezes a
   prevista, talhão acima de 500 ha, aplicação igual no mesmo dia) não é
   proibido, mas pede confirmação antes de gravar.
5. **Insumo com o mesmo nome e o mesmo tipo** não é cadastrado duas vezes.
6. **Na colheita, cada talhão tem o seu alqueire** (peso e valor), e mudar o
   preço não muda o que já foi colhido. As outras regras da colheita estão em
   [`docs/colheita/LEIA-ME.md`](docs/colheita/LEIA-ME.md).

Os limites ficam em [`lib/logica/limites_de_bom_senso.dart`](lib/logica/limites_de_bom_senso.dart).

---

## Começar no computador

Precisa do Dart 3.13 ou mais novo. No Arch Linux:

```bash
sudo pacman -S dart git
git clone https://github.com/joaoheliodev/systemagro.git
cd systemagro
dart pub get

dart run bin/caderno.dart              # menu no terminal (memória)
dart run bin/painel.dart --exemplo     # painel: http://127.0.0.1:8080/
dart run bin/campo.dart --exemplo      # celular: http://127.0.0.1:8090/  aprovações: /aprovacoes
```

Com `--exemplo`, o celular tem o "Trabalhador de teste" (PIN `123456`) e o
"Administrador de teste" (senha `admin1234`). Esses usuários só existem em
memória: com o banco, `--exemplo` é recusado.

Para abrir no celular, no mesmo Wi-Fi: `dart run bin/campo.dart --exemplo
--endereco=0.0.0.0` e, no celular, `http://IP-DO-COMPUTADOR:8090/`.

---

## Banco de dados (MySQL na AWS)

1. Copie `.env.example` para `.env` e preencha (o `.env` nunca vai para o Git).
   O programa lê o `.env` da pasta onde é aberto.
2. Baixe o certificado da AWS na raiz do projeto:
   `curl -O https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem`
3. Confira: `dart run bin/testar_conexao.dart`. Ele diz se falta alguma tabela e
   qual script rodar.
4. Rode com o banco:
   - `--mysql`: tenta o banco e, se ele estiver fora, abre em memória com aviso
     (o que for anotado assim se perde ao fechar).
   - `--exigir-mysql`: sem banco, não abre. É o que o servidor usa.

Qual script SQL rodar e em que ordem: [`banco/README.md`](banco/README.md) e o
passo 1 de [`docs/deploy/LEIA-ME.md`](docs/deploy/LEIA-ME.md).

A folha de pagamento tem salários: fica num banco separado (`fazenda_folha`),
com um usuário só dela, e **nunca** entra no repositório (o `.gitignore`
bloqueia os CSV da folha). Veja [`docs/folha/LEIA-ME.md`](docs/folha/LEIA-ME.md).

---

## Colocar no ar

O passo a passo completo (RDS, EC2, DuckDNS, Caddy, systemd, primeiro
administrador e APK) está em **[`docs/deploy/LEIA-ME.md`](docs/deploy/LEIA-ME.md)**.
Em resumo:

1. No RDS: ligar o backup automático e a proteção contra exclusão, tirar um
   snapshot e rodar os scripts novos.
2. Criar a EC2, um IP fixo e um endereço no DuckDNS.
3. No computador: `deploy/publicar.sh` compila, copia para a EC2 e instala o
   serviço (`deploy/systemagro.service`) e o Caddy (HTTPS) de uma vez. O mesmo
   comando atualiza depois.
4. Criar o primeiro administrador no servidor (`campo --mysql --novo-usuario`),
   com a senha digitada por você.
5. Os trabalhadores são cadastrados pelo painel online.

---

## Testes

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test                      # os testes de banco são pulados sem DB_HOST
```

O CI do GitHub roda esses três em todo push e pull request para a `main`.

- **Com MySQL de verdade:** `dart test -t mysql -j 1` com as variáveis `DB_*`
  exportadas (`-j 1`: um arquivo por vez, porque todos usam o mesmo banco).
  Alguns testes trocam a tabela inteira de despesas e folha: só rodam com
  `CADERNO_TESTE_PODE_APAGAR=sim`, **nunca** no banco da fazenda. Use um MySQL
  de teste no seu computador. Rode também com o usuário do site
  (`banco/roles.sql`), e não só com o `root`: o banco pode responder diferente
  para ele. Só não passa o teste que cria a própria tabela, porque esse usuário
  não pode.
- **No navegador**, com Node e Playwright e cada servidor recém-aberto:

  | Bateria | Passos | O que faz |
  |---|---|---|
  | `usuario_perdido` | 90 | um trabalhador perdido no celular, e o administrador aprovando |
  | `fotos` | 17 | foto no celular: sem sinal, sinal ruim, celular cheio, trocar de pessoa |
  | `painel_no_navegador` | 49 | o painel do escritório: menu, calculadora, rascunho, contagem do galpão, preço dos produtos, vários equipamentos, impressão, tela de 360 px, página de outro site |
  | `computador` | 13 | o painel aberto no computador: a senha e mandar o que ficou guardado |
  | `app_online` | 22 | o site: tela inicial, login, sessão, equipe, folha, app instalável, sem sinal |
  | `colheita` | 41 | do celular ao recibo: aprovação, peso e valor, acerto, temporários |
  | `balanca` | 31 | o arquivo da balança: conferir, dizer quem é quem, guardar, corrigir, desfazer |
  | `gastos` | 31 | lançar com foto, cheque, extrato do banco, funcionários, PDFs |
  | `equipe` | 61 | cadastro, nome igual e sem sobrenome, PIN para vários, perfil, faltas, atestado, salário, só CLT |

  ```bash
  dart run bin/campo.dart --exemplo &
  node test/navegador/usuario_perdido.mjs   # feche, abra de novo e rode o fotos.mjs

  dart run bin/painel.dart --exemplo &
  node test/navegador/painel_no_navegador.mjs

  dart run test/navegador/computador_servidor.dart &
  node test/navegador/computador.mjs

  dart run test/navegador/painel_online_servidor.dart &
  node test/navegador/app_online.mjs

  dart run test/navegador/colheita_servidor.dart &
  node test/navegador/colheita.mjs

  dart run test/navegador/balanca_servidor.dart &
  node test/navegador/balanca.mjs

  dart run test/navegador/gastos_servidor.dart &
  node test/navegador/gastos.mjs

  dart run test/navegador/equipe_servidor.dart &
  node test/navegador/equipe.mjs
  ```

---

## Estrutura

```
bin/            caderno, painel, campo (celular), notas, testar_conexao, main (demonstração)
lib/
  models/       área, talhão, insumo, aplicador (trator, drone, bomba costal), aplicação
  logica/       contas e regras: dose, calda, chuva, sobredose, desperdício, estoque, safra
  services/     casos de uso: registrar aplicação, cadastros, consultas do painel
  repositories/ memória e MySQL (conexão que se reconecta sozinha)
  campo/        registro pelo celular: login por PIN, lançamentos, aprovação, telas
  painel_web/   painel, tela inicial, login e app instalável; assets/ tem a logo, a letra e o CSS (nada vem de fora)
  notas/        NF-e XML, planilha de notas, compras
  equipe/       cadastro das pessoas, dias, faltas, atestados e quem entra no celular
  colheita/     quanto cada um colheu, peso e valor do alqueire, acerto e recibo
  balanca/      o arquivo que a balança exporta: leitura, prévia e guardar na colheita
  galpao/       contagem do galpão
  preco/        preço dos produtos e gasto de cada talhão em reais (aba temporária)
  guardado/     o que ficou guardado no computador quando o banco caiu, para mandar ao sistema
  despesas/     gastos, cheques, o que vem todo mês, recibos e extrato do banco
  extrato_pdf/  os PDFs dos gastos: o da dona da fazenda e o da lista filtrada
  folha/        folha de pagamento e salários (banco separado)
  copia/        cópia dos dados em .zip e a volta dela para um banco novo
  cli/          menus do terminal
banco/          scripts SQL (veja banco/README.md)
deploy/         publicar.sh, instalação na EC2, systemd, Caddyfile e apk/ (gerar o APK)
docs/           guias de cada parte; docs/historico/ guarda o material da faculdade
test/           espelha lib/; test/navegador/ tem a bateria no navegador
tool/           aplicar_sql.dart (roda um .sql no RDS), copia_de_seguranca.dart, voltar_copia.dart,
                limpar_dados.dart, exportar_ajuda.dart (manuais da Ajuda) e gerar_icones.mjs (ícones, da logo.svg)
```

## Documentação

| Assunto | Guia |
|---|---|
| Colocar no ar | [`docs/deploy/LEIA-ME.md`](docs/deploy/LEIA-ME.md) |
| Registro pelo celular | [`docs/campo/LEIA-ME.md`](docs/campo/LEIA-ME.md) |
| Colheita do café | [`docs/colheita/LEIA-ME.md`](docs/colheita/LEIA-ME.md) |
| Estoque e contagem do galpão | [`docs/estoque/LEIA-ME.md`](docs/estoque/LEIA-ME.md) |
| Aba Preço (gasto por talhão em reais) | [`docs/preco/LEIA-ME.md`](docs/preco/LEIA-ME.md) |
| Notas fiscais | [`docs/notas_fiscais/LEIA-ME.md`](docs/notas_fiscais/LEIA-ME.md) |
| Gastos, cheques e banco | [`docs/despesas/LEIA-ME.md`](docs/despesas/LEIA-ME.md) |
| Folha de pagamento | [`docs/folha/LEIA-ME.md`](docs/folha/LEIA-ME.md) |
| Banco de dados | [`banco/README.md`](banco/README.md), [`docs/banco/porque_de_cada_script.md`](docs/banco/porque_de_cada_script.md) |
| Anos de uso: o que foi medido e o que fazer todo mês e todo ano | [`docs/durabilidade/LEIA-ME.md`](docs/durabilidade/LEIA-ME.md) |
| Como o dado anda (fluxograma) | [`docs/fluxograma/`](docs/fluxograma/) |
| Classes, POO e apresentação do PI | [`docs/historico/README-projeto-integrador.md`](docs/historico/README-projeto-integrador.md) |

---

## Pendências conhecidas

- **Com o agrônomo:** chuva em exatamente 3 horas (hoje não reaplica),
  tolerância de sobredose, doses sólidas por 1000 L (`g/1000L`, `kg/1000L`) e a
  capacidade do trator.
- **Balança da colheita:** falta a fazenda dizer se paga por pesagem ou por um
  peso só no dia (veja [`docs/colheita/balanca.md`](docs/colheita/balanca.md)).
- **Gastos:** conferir a leitura do extrato com um arquivo OFX de verdade do
  banco da fazenda.
- **Despesas e folha** gravam só o que mudou, e o painel salva uma coisa de
  cada vez. Painel e terminal salvando no mesmo instante ainda podem se
  atropelar.
- **Painel no computador, sem `--dominio`,** pede a senha de administrador assim
  que existe um administrador no banco. Antes disso, e no modo memória, abre sem
  senha: só no próprio computador, e nunca para página de outro site.
