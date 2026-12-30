# Registro de aplicações pelo celular

O trabalhador anota a aplicação no celular logo depois do serviço, no lugar do
papelzinho. O lançamento fica **pendente** até o administrador aprovar. Só a
aprovação grava em `aplicacao`, `aplicacao_talhao` e `aplicacao_insumo`, que
são as tabelas lidas pelo estoque, pelo desperdício e pelo BI. Pendente e
recusado não contam em nada.

## Testar no computador (sem banco)

```bash
dart run bin/campo.dart --exemplo
```

- Celular do trabalhador: <http://127.0.0.1:8090/> (entre como
  "Trabalhador de teste", PIN `123456`).
- Aprovações: <http://127.0.0.1:8090/aprovacoes> ("Administrador de teste",
  senha `admin1234`).

Para abrir no celular, no mesmo Wi-Fi do computador:

```bash
dart run bin/campo.dart --exemplo --endereco=0.0.0.0
```

e no celular abra `http://IP-DO-COMPUTADOR:8090/` (o IP aparece com
`ip addr`). Sem HTTPS, o navegador não deixa a página abrir sem sinal na
primeira vez; isso fica resolvido quando o servidor estiver na AWS com HTTPS.

## Usar com o MySQL

1. Crie as tabelas (uma vez): `dart run tool/aplicar_sql.dart banco/lancamentos_campo.sql`.
   Se você já tinha rodado a versão antiga desse arquivo (antes de 12/12/2026),
   tire um snapshot do RDS e rode só
   `dart run tool/aplicar_sql.dart banco/lancamentos_campo_atualizar.sql`
   (acrescenta "Outros", área, quem aplicou e vários equipamentos sem apagar
   nada). `dart run bin/testar_conexao.dart` diz se falta alguma das duas.
2. No `.env`, preencha `CAMPO_CHAVE_SESSAO` (gere com `openssl rand -base64 32`).
3. Cadastre o administrador e os trabalhadores:
   `dart run bin/campo.dart --mysql --novo-usuario` (repita para cada pessoa).
4. Suba o servidor: `dart run bin/campo.dart --mysql`.

Para desativar alguém (celular perdido, saiu da fazenda) ou trocar PIN:
`dart run bin/campo.dart --mysql --usuarios`. Desativar derruba a sessão na hora.

## Como funciona

| Parte | Arquivo |
| --- | --- |
| Tabelas | `banco/lancamentos_campo.sql` |
| Lançamento e situação (pendente, aprovado, recusado) | `lib/campo/lancamento_campo.dart` |
| Usuário e papel (trabalhador com PIN, administrador com senha) | `lib/campo/usuario_campo.dart` |
| Login, bloqueio após 5 erros, sessão assinada | `lib/campo/autenticacao.dart`, `lib/campo/segredo.dart` |
| Aprovar, corrigir e recusar | `lib/campo/aprovacao_service.dart` |
| Memória e MySQL | `lib/campo/campo_repository.dart`, `lib/campo/campo_repository_mysql.dart` |
| Servidor e API JSON | `lib/campo/servidor_campo.dart`, `bin/campo.dart` |
| Telas (HTML, CSS e JavaScript) | `lib/campo/web/` |

### Regras da fazenda

1. **A Área contém os Talhões.** No celular, o trabalhador escolhe a área e só
   os talhões dela aparecem. Trocar de área desmarca os talhões da anterior, e
   o servidor recusa talhão que não é da área escolhida. Um lançamento é de
   uma área só; para duas áreas, são dois lançamentos.
2. **Uma aplicação pode ter mais de um aplicador.** O celular aceita vários
   **equipamentos** (no domínio do projeto, "aplicador" é o equipamento:
   trator, drone, bomba costal) e várias **pessoas** em "Quem aplicou" (quem
   enviou sempre conta). Ficam em `lancamento_campo_aplicador` e
   `lancamento_campo_trabalhador`. A tabela `aplicacao` ainda tem uma coluna
   `id_aplicador` só: a aprovação cria **uma** aplicação (o estoque baixa uma
   vez), usa o primeiro equipamento como principal e escreve os outros
   equipamentos e as pessoas na `observacao`.
3. **Toda lista tem "Outro".** Área, talhão, trabalho, equipamento, pessoa e
   produto têm a opção "Outro (não está na lista)" com um campo de texto. O
   lançamento chega com etiqueta "fora do cadastro" e caixas amarelas na tela
   de aprovação. Para cada uma, o administrador **cadastra na hora** ("Cadastrar
   e usar", já marca o item novo) ou marca o item certo e confirma "Já escolhi
   o certo". O servidor não aprova enquanto sobrar algum "Outro" sem resolver.
   O nome de pessoa sem cadastro não precisa ser resolvido: vai para a
   observação.

4. **Colheita é um talhão por vez.** O serviço contado em `alqueires` é
   colheita: a pessoa escolhe entre **Alqueires** e **Quilos da balança**, toca
   em cada nome e escreve quanto colheu. O celular recebe o peso do alqueire de
   cada talhão para mostrar perto de quantos alqueires dá, e nunca o valor em
   reais nem a chave Pix. Na aprovação, nome que não está na equipe entra como
   temporário. As regras estão em
   [`docs/colheita/LEIA-ME.md`](../colheita/LEIA-ME.md).

### Pensado para quem se perde

- Antes de enviar, a tela **Confira antes de enviar** mostra tudo por extenso
  e avisa o que parece errado (mais de 50 L ou kg por hectare, ou mais de
  1.000 kg por hectare de adubo e corretivo sólidos; data de mais de um mês; o
  que vai como "Outro"). Nada sai antes de "Está certo, enviar". Enquanto a
  pessoa digita, cada produto já mostra quanto dá por hectare nos talhões
  marcados, com o mesmo aviso.
- O que está sendo anotado fica guardado no celular (rascunho): fechar a
  página, a bateria acabar ou apertar Voltar não perde nada. O botão Voltar do
  celular volta de tela em vez de sair do site.
- Campo faltando ou errado: a mensagem diz o que fazer e o bloco fica marcado
  em vermelho. Números aceitam vírgula ou ponto (`1,5`, `1.000,5`).
- Toque duplo em enviar, aprovar ou recusar não manda duas vezes.
- Lançamento que o servidor não aceitou (lista velha no celular, por exemplo)
  fica em "Meus" com **Abrir para corrigir** (volta para o formulário) e
  **Descartar** (pede um segundo toque).
- Lançamento recusado pelo administrador tem **Corrigir e enviar de novo**:
  copia tudo (até tanques, chuva e observação) para o formulário. Se já tinha
  uma anotação começada, o primeiro toque só avisa e o segundo troca.
- O sinal só aparece na tela quando falta: uma faixa diz "Sem sinal" e quantas
  anotações estão guardadas. Vale também quando o celular tem rede mas o envio
  não chega ao servidor.
- Duas pessoas no mesmo celular: cada uma só envia o que ela anotou.
- Valor fora do comum na aprovação (calda alta, dose dez vezes maior,
  aplicação igual no mesmo dia) não é proibido: a tela mostra o aviso e o
  botão vira **Aprovar mesmo assim**.
- Na tela `/aprovacoes`, **Cadastros** cadastra áreas, talhões (dentro de uma
  área), equipamentos, trabalhos, produtos e trabalhadores (PIN de 6 números),
  e troca o PIN de quem esqueceu ou ficou travado.

### Contas da aprovação

- O trabalhador informa a **quantidade total gasta** de cada produto (L, mL,
  kg ou g). Na aprovação, o sistema divide pela área dos talhões e chega na
  dose por hectare que o Caderno usa.
- O administrador informa a calda por hectare. Se o trabalhador disse quantos
  tanques usou e todos os equipamentos selecionados têm a mesma capacidade em
  litros cadastrada, a tela já sugere.
- A dose pedida pelo agrônomo é opcional; sem ela, fica igual à aplicada.
- O administrador pode corrigir talhões, trabalho, equipamentos, produtos e
  quantidades antes de aprovar. A correção vale para a aplicação criada; o que
  o trabalhador mandou fica guardado como veio.
- Aprovar ou recusar primeiro "reserva" o lançamento com
  `UPDATE ... WHERE situacao = 'pendente'`: duplo clique ou duas abas não criam
  duas aplicações. Se o registro da aplicação falhar, ele volta a pendente.

## Testes

- `dart test test/campo` testa as regras pela API (incluindo
  `regras_campo_test.dart`: área/talhão, vários aplicadores, "Outros", "Aprovar
  mesmo assim", troca de PIN, dados com formato errado) e os abusos.
- `dart test -t mysql test/campo` grava e aprova num MySQL de verdade (só
  num banco de teste, com `CADERNO_TESTE_PODE_APAGAR=sim`).
- `test/navegador/usuario_perdido.mjs`: 81 cenários num navegador de verdade
  simulando um trabalhador perdido (campos em branco, ordem errada, Voltar,
  área e talhão trocados, "Outro" em tudo, toque duplo, sinal caindo no meio
  do envio, servidor fora do ar, lista velha, sessão vencida, duas pessoas no
  mesmo celular, Mostrar PIN, Hoje/Ontem, dica de dose por hectare, aviso de
  chuva, filtros de Meus, "Corrigir e enviar de novo") e o administrador
  (resolver "Outros", aprovar mesmo assim, duplo clique, recusar, busca na
  fila, motivos rápidos). Como rodar está no começo do arquivo.
- `test/navegador/painel_no_navegador.mjs`: 28 cenários do painel do
  escritório (aprovações vindas do celular, calculadora, rascunho, estoque,
  impressão, troca de PIN e página de outro site tentando mexer no painel).
- `test/navegador/colheita.mjs`: 30 passos da colheita, do celular do
  funcionário até o recibo.

## Sem sinal

Tudo que o trabalhador anota vai primeiro para uma fila guardada no celular e
sai sozinho quando a conexão volta (ou no botão "Enviar agora"). Cada
lançamento leva um código gerado no celular, e o servidor não grava duas vezes
o mesmo código. As listas de talhão, produto e equipamento ficam guardadas no
celular depois da primeira abertura com sinal.

## Segurança

- PIN e senha só como hash PBKDF2-SHA256 com sal; nunca em texto.
- PIN de 6 números. 5 erros seguidos bloqueiam o usuário; cada bloqueio
  seguido dura o dobro (15 min, 30 min, 1 h, 2 h). No 3º bloqueio, a tela de
  aprovações avisa o administrador; no 5º, o usuário fica travado até o
  administrador trocar o PIN (aba Cadastros ou `--usuarios`). 20 erros do mesmo endereço
  bloqueiam o endereço.
- Trocar o PIN ou desativar o usuário derruba todas as sessões dele.
- Datas impossíveis (30/02) ou antes de 2000 são recusadas, e números e
  textos têm o mesmo limite das colunas do banco.
- Cookie `HttpOnly` e `SameSite=Strict` (e `Secure` com `--https`); a API só
  aceita JSON e recusa pedido de outro site.
- Cabeçalhos de proteção (CSP, `X-Frame-Options`, `nosniff`); texto do usuário
  sempre entra na página como texto, nunca como HTML.
## No ar (AWS)

Online, quem vai para a internet é o painel (`bin/painel.dart --dominio=...`),
que serve esta tela em `/campo/` com o mesmo login por PIN, cookie `Secure` e
o app instalável. Servidor na EC2 com Caddy (HTTPS) e DuckDNS, gravando no
RDS: passo a passo em [`docs/deploy/LEIA-ME.md`](../deploy/LEIA-ME.md). O
serviço do systemd (`deploy/systemagro.service`) já vem com
`TZ=America/Sao_Paulo`, e o modo online sempre exige o MySQL.

- Banco fora do ar: o servidor responde 503 e o celular guarda o lançamento
  na fila e manda sozinho depois (com 400 ele marcaria como recusado).
- Atrás do Caddy, o bloqueio por endereço usa o IP que o Caddy viu. Quem fala
  direto com o servidor não consegue trocar o IP pelo cabeçalho
  `X-Forwarded-For`.

## No painel do escritório

O painel (`bin/painel.dart`) também mostra os lançamentos em **Aprovações** e
a tela do celular em `/campo/` (para testar no computador). Quando um valor
sai do comum, a tela volta com o que foi digitado e uma caixa **Conferi**, que
só aparece nessa hora. No computador, sem `--dominio`, o painel não tem login:
fica só em `127.0.0.1`.

## Fotos opcionais

- Cada anotação aceita até **3 fotos** (`banco/fotos_campo.sql`, tabelas
  `lancamento_campo_foto` e `lancamento_campo_foto_conteudo`). O conteúdo fica
  numa tabela à parte e não entra na cópia CSV (`copia_banco.dart`).
- No celular, as fotos ficam em **IndexedDB** (nunca no `localStorage`),
  isoladas por usuário, reduzidas no `<canvas>` para até 1600 px em JPEG 0.8
  (o que também remove metadados GPS/EXIF).
- A anotação vai sempre primeiro (`POST /api/lancamentos` com os códigos em
  `fotos`); só depois de aceita (`200`) o celular envia cada foto por
  `POST /api/lancamentos/foto?codigo=...` (até 3 MB, conferindo assinatura
  JPEG/PNG/WebP).
- Nas aprovações (`/aprovacoes` e `/?aba=aprovacoes`), as fotos aparecem como
  miniaturas clicáveis (`/aprovacoes/foto?id=...` no painel e
  `api/admin/fotos/<id>` no celular do admin). Foto ainda no celular do
  trabalhador gera aviso, mas nunca impede aprovar.

## O que falta

- Nada pendente do fluxo básico do registro pelo celular.
