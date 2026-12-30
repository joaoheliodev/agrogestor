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
| Fotos da anotação | `lib/campo/fotos_campo.dart`, `lib/campo/fotos_campo_repository_mysql.dart` |
| Servidor e API JSON | `lib/campo/servidor_campo.dart`, `bin/campo.dart` |
| Telas (HTML, CSS e JavaScript) | `lib/campo/web/` |

### Regras da fazenda

1. **A Área contém os Talhões.** No celular, o trabalhador escolhe a área e só
   os talhões dela aparecem. Trocar de área guarda os já marcados: uma
   anotação pode pegar talhões de várias áreas, e aí `id_area` fica vazia,
   porque cada talhão já diz a sua. Quando ela vem escrita, o servidor recusa
   talhão que não é dela, a não ser que haja um talhão escrito à mão: aí ela
   diz onde ele fica. Na colheita é um talhão por vez, e área fora da lista
   vai sozinha.
2. **Uma aplicação pode ter mais de um aplicador.** O celular aceita vários
   **equipamentos** (no domínio do projeto, "aplicador" é o equipamento:
   trator, drone, bomba costal) e várias **pessoas** em "Quem aplicou" (quem
   enviou sempre conta). Ficam em `lancamento_campo_aplicador` e
   `lancamento_campo_trabalhador`. A aprovação cria **uma** aplicação (o
   estoque baixa uma vez) e pergunta quantos hectares e que calda cada
   equipamento fez: vai para `aplicacao_aplicador`, e o desperdício conta cada
   um com a sua parte. Quem não sabe a divisão marca "Não sei", e a conta fica
   toda no primeiro equipamento. As pessoas vão para a `observacao`.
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

5. **Quem não trabalha no campo não vai para o celular do funcionário.** É uma
   caixa do cadastro, em **Equipe**. O servidor nem manda o nome: a lista fica
   curta. O administrador, no celular dele, vê todo mundo.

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
- Valor fora do comum na aprovação (calda alta ou menor que o produto, dose
  dez vezes maior, aplicação igual no mesmo dia) não é proibido: a tela mostra
  o aviso e o botão vira **Aprovar mesmo assim**.
- Na tela `/aprovacoes`, **Cadastros** cadastra áreas, talhões (dentro de uma
  área), equipamentos, trabalhos, produtos e trabalhadores (PIN de 6 números),
  e troca o PIN de quem esqueceu ou ficou travado.

### Contas da aprovação

- O trabalhador informa a **quantidade total gasta** de cada produto (L, mL,
  kg ou g). Na aprovação, o sistema divide pela área dos talhões e chega na
  dose por hectare que o Caderno usa.
- O administrador escreve o **total de calda**, água mais produto, e o sistema
  divide pela área dos talhões marcados. A tela mostra quanto dá por hectare
  enquanto ele digita, e o servidor faz a conta de novo ao gravar. Com vários
  equipamentos, cada um tem os seus litros. O total que o trabalhador escreveu
  (`lancamento_campo.calda_total_l`) já vem no campo. Se ele só disse quantos
  tanques usou e todos os equipamentos selecionados têm a mesma capacidade em
  litros cadastrada, a tela já sugere o total. A calda por hectare (`taxa`)
  ainda é aceita, para a tela que ficou aberta desde antes da mudança. O total
  fica em `aplicacao.calda_total_l` e aparece no Histórico do painel.
- A **receita** de cada produto é quanto dele vai a cada 1.000 ou 100 litros de
  calda (`lib/campo/receita.dart`; colunas `receita` e `receita_medida` de
  `lancamento_campo_item`). O celular multiplica pela calda e preenche quanto
  gastou; a aprovação mostra a mesma conta ao lado do que foi gasto.
- Um produto **vai em calda** se é líquido ou se tem receita. Só com produto
  sólido e sem receita, a aprovação não pede nem guarda a calda.
- A dose pedida por hectare é opcional; sem ela, sai da receita e da calda. Sem
  receita, fica igual à aplicada.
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
- `test/navegador/usuario_perdido.mjs`: 83 cenários num navegador de verdade
  simulando um trabalhador perdido (campos em branco, ordem errada, Voltar,
  área e talhão trocados, "Outro" em tudo, toque duplo, sinal caindo no meio
  do envio, servidor fora do ar, lista velha, sessão vencida, duas pessoas no
  mesmo celular, Mostrar PIN, Hoje/Ontem, dica de dose por hectare, aviso de
  chuva, filtros de Meus, "Corrigir e enviar de novo") e o administrador
  (resolver "Outros", aprovar mesmo assim, duplo clique, recusar, busca na
  fila, motivos rápidos). Como rodar está no começo do arquivo.
- `test/navegador/fotos.mjs`: 17 cenários das fotos (sem sinal, sinal ruim,
  celular cheio, anotação passando na frente, trocar de pessoa no meio).
- `test/navegador/painel_no_navegador.mjs`: 36 cenários do painel do
  escritório (aprovações vindas do celular, calculadora, rascunho, estoque,
  impressão, troca de PIN e página de outro site tentando mexer no painel).
- `test/navegador/colheita.mjs`: 41 passos da colheita, do celular do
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
só aparece nessa hora. No computador, sem `--dominio`, o painel fica só em
`127.0.0.1` e, com o MySQL, pede a senha do administrador.

## Fotos

O trabalhador pode tirar até três fotos junto com a anotação (a praga, o rótulo
do produto, o que quebrou). **A foto nunca segura a anotação:** o que falha com
ela não trava nem atrasa o resto.

| Passo | Onde |
| --- | --- |
| O celular diminui a foto para 1.600 pixels, em JPEG. Isso também desvira a imagem e tira dela o lugar em que foi feita | `diminuirFoto` em `web/script_celular.dart` |
| A imagem espera no IndexedDB do celular (banco `campo-fotos`). O rascunho, a fila e a lista `campo.fotos` guardam só o código dela | `nasFotos`, `fotosNaVez` |
| A anotação vai primeiro, com o código de cada foto | `POST /api/lancamentos`, campo `fotos` |
| Depois vão as fotos, uma por vez, até 3 MB cada | `POST /api/lancamentos/foto?codigo=...` |
| O administrador vê as miniaturas e abre a foto grande | `/aprovacoes/foto?id=...` no painel, `/api/admin/fotos/<id>` no celular |

- Se aparece uma anotação nova enquanto uma foto sobe, a foto para e a anotação
  passa na frente.
- Foto que não foi é tentada de novo depois de cinco minutos, quando o sinal
  volta, quando outra anotação chega ou no botão "Enviar agora". Assim o sinal
  ruim não gasta a internet da pessoa à toa.
- Se o celular não consegue guardar a foto (cheio, por exemplo), a tela avisa e
  a anotação vai sem ela.
- Com foto ainda no celular, a aprovação mostra "Falta chegar 1 foto do celular
  de quem anotou.", e dá para aprovar mesmo assim.
- O servidor só aceita foto de quem fez a anotação, confere o formato pelos
  primeiros bytes (JPEG, PNG ou WebP) e olha o login antes de receber a imagem.
- "Corrigir" uma anotação que o servidor não aceitou leva as fotos junto.
  "Corrigir e enviar de novo", de uma que o administrador recusou, e "outro
  talhão" começam sem foto.
- As imagens ficam em `lancamento_campo_foto_conteudo`
  (`banco/contagem_equipamentos_fotos.sql`), **fora da "Cópia dos dados"**: só o
  backup do RDS guarda. Cada foto ocupa menos de 0,5 MB. Quem volta os dados de
  uma cópia vê "1 foto não veio na cópia dos dados.".
