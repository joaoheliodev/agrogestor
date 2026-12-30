# Gastos, cheques e banco

Tudo o que a fazenda gasta: o que foi, de quem é, como foi pago e a foto do
recibo. A secretária usa a tela **Gastos** do painel (`/?aba=despesas`), e a
dona da fazenda recebe um PDF simples. O sistema só anota: não paga conta, não
faz Pix e não entra no banco.

O passo a passo de cada tela está no manual do administrador
([`docs/ajuda/manual_admin.md`](../ajuda/manual_admin.md), "Gastos, cheques e
banco").

## Testar no computador (sem banco)

```bash
dart run test/navegador/gastos_servidor.dart     # http://127.0.0.1:8088/
```

Abre sem login, com um ano de gastos inventados.

## As regras

1. **Cada gasto é uma linha.** Dois gastos do mesmo tipo no mesmo mês ficam
   separados. Todo gasto diz o que foi; quem não sabe marca **Não sei o que
   foi**, e ele fica avisado na tela e no extrato até alguém explicar.
2. **O dia do gasto e o mês dele são coisas diferentes.** A luz de novembro paga
   em dezembro é de novembro. As contas por mês usam o mês do gasto.
3. **Gasto fixo tem valor combinado com data.** Mudar o valor não muda os meses
   de antes. O aviso aparece quando o mês veio diferente (fora do quanto pode
   variar), foi lançado mais de uma vez, ou passou sem ninguém lançar. Ele sai
   com uma explicação ou com o valor novo, e volta se o mês mudar de novo. Olha
   os últimos 12 meses.
4. **Cheque não tem dia para cair.** É lançado no dia da entrega e fica em
   aberto até alguém marcar que caiu, ou até o extrato do banco mostrar. A mesma
   folha pode pagar vários gastos: caem juntos. Parado há mais de 60 dias, avisa.
5. **Sobra de verdade** é o saldo do banco menos o que foi pago depois dele e
   menos os cheques que ainda vão cair. Com mais de uma conta, soma o último
   saldo de cada uma.
6. **Extrato do banco em OFX.** O que bate com um pagamento lançado se liga
   sozinho: cheque pelo número e valor, o resto pelo valor e até 3 dias de
   diferença. Quando vários têm o mesmo valor, como numa turma da colheita, vale
   o que tem o nome mais parecido com o do banco e depois o dia mais perto. Na
   dúvida, não liga: mostra a sugestão. Trazer o mesmo período de novo não
   duplica, e dá para desfazer um extrato inteiro. Arquivo que veio pela metade
   é recusado.
7. **O que saiu do banco e ninguém lançou** precisa de resposta: é um gasto já
   lançado, um gasto novo, ou não é gasto (foi para a poupança). Uma saída pode
   ser de vários gastos, como a fatura do cartão.
8. **Funcionário.** Um gasto pode ser de uma ou mais pessoas, em partes iguais e
   sem perder centavo. A média por mês não conta o salário, que fica na Folha, e
   mostra à parte o que foi pago pela colheita.
9. **O pagamento da colheita entra sozinho** e só se desfaz pela Colheita.
10. **Parece engano, pergunta.** Gasto igual já lançado, número de cheque
    repetido, valor dez vezes maior que o maior daquele tipo, data longe de hoje:
    a pessoa marca **Conferi** e salva. Ano fora de 1900 a 2100 é recusado.
11. **Tudo fica no Histórico**, com quem fez e como era antes.
12. **Duas pessoas no mesmo registro.** Corrigir e apagar mandam de volta um
    resumo do que a tela mostrou (`exigirComoVisto`). Se alguém mudou no meio,
    nada é feito e a tela mostra como está agora.

## O PDF da dona da fazenda

A primeira página tem poucas frases e um sinal por assunto, sempre com a palavra
junto da cor: verde (tudo certo), amarelo (atenção) e vermelho (para resolver).
Depois vêm os gráficos, os gastos fixos, os funcionários, o que falta pagar, a
colheita (quando teve) e a lista.

O período gastou mais que o normal quando passa em 10% a média dos meses
anteriores, com pelo menos 3 meses para comparar. O que ninguém explicou
aparece escrito, sem disfarce. Período de mais de 12 meses vira um gráfico por
ano.

O **PDF desta lista** é o extrato detalhado do que foi filtrado, com até 5.000
gastos. Para mais do que isso, use a **Planilha**.

## Fotos dos recibos

JPEG, PNG, WebP ou PDF, até 10 por gasto e 10 MB cada. O navegador diminui a
foto antes de mandar (1.600 pixels no lado maior, por volta de 400 KB). Com 100
fotos por mês dá uns 0,5 GB por ano, e o RDS tem 20 GB.

As fotos ficam só no banco de dados. **Não vão na cópia dos dados** (o `.zip`),
que ficaria pesada demais: quem guarda as fotos é o backup do RDS. Os recibos de
papel continuam valendo. Depois de voltar uma cópia, a página do gasto diz que a
foto não veio.

## Colocar no ar

Precisa do `banco/gastos.sql`, depois do `banco/despesas.sql` e do
`banco/servicos_campo.sql`. Ele não apaga nada, pode rodar de novo, e o site
antigo continua funcionando depois dele. O passo a passo está em
[`docs/deploy/LEIA-ME.md`](../deploy/LEIA-ME.md).

As contas que já existiam viram gastos, uma por linha, e o que estava pago
continua pago.

**Para voltar à versão antiga do site**, volte antes de lançar gasto na nova. A
antiga só entende um gasto por tipo em cada mês: com dois, a tela Despesas dela
para de salvar.

## Planilha do Google e menu do terminal

A planilha "Controle de despesas da fazenda" continua entrando por **Tipos e
fixos > Planilha de despesas**, com os três CSVs (Cadastro de contas, Contas do
mês e Pagamentos). Ela manda só no que veio dela: atualiza, põe o que falta e
tira o que saiu de lá. O que foi lançado na tela, ou veio da colheita, não muda.

O menu do terminal (`dart run bin/caderno.dart`, opção **13**, com `--mysql`
para o banco da AWS) usa as mesmas regras. Sem o banco, os dados ficam em
`dados/despesas/`, que não vai para o git.

## Mandar para o sistema o que ficou no computador

Quando o computador trabalhou sem o banco, os gastos ficam em `dados/despesas/`
e as notas de compra em `dados/notas_fiscais.csv`. Ao abrir o painel local
conectado ao MySQL (nunca no site online nem em modo memória), a tela **Início**
mostra um aviso amarelo com o link **Mandar para o sistema** (`/?aba=guardado`).

A tela compara pelo conteúdo (ignorando os números de `id` do arquivo):

- o que é **novo** vai ao clicar em **Mandar**;
- o que já está no sistema com o mesmo pagamento é pulado;
- quando já existe um gasto igual no sistema e aparece outro igual no arquivo,
  ou quando só mudam o dia ou a observação, ele fica em **É o mesmo gasto ou são dois?**, desmarcado por padrão;
- pagamento diferente, pessoa fora da equipe ou categoria diferente ficam em
  **Confira à mão**, sem sobrescrever nada;
- a folha (`dados/folha/folha_de_pagamento.csv`) nunca é aberta nem movida — só
  avisamos que o arquivo existe, para mandar pela tela **Folha** no site.

Depois do envio, os arquivos processados vão para
`dados/enviados/AAAA-MM-DD-HHMM/`. Nada é apagado.

## Velocidade

A leitura dos gastos fica na memória do servidor e só é refeita quando a soma
das tabelas (`CHECKSUM TABLE`) muda no banco, por aqui ou por outro programa. Com
dez anos de dados (36 mil gastos) as telas abrem em 0,2 a 0,4 segundo. Quem
carrega os dados recebe uma leitura que não pode ser mudada: para mudar, use
`copiar()` ou o `GravadorDespesas`.

## Onde está cada coisa

| Parte | Arquivo |
|---|---|
| Tabelas e colunas | `banco/despesas.sql` e `banco/gastos.sql` (já estão no `banco/systemagro.sql`) |
| Lançar, corrigir, pagar, apagar, dar baixa em cheque | `lib/despesas/despesas_service.dart` |
| Por onde passa tudo o que muda | `lib/despesas/gravador_despesas.dart` |
| Valor combinado e avisos do que é fixo | `lib/despesas/fixos_service.dart`, `lib/despesas/gastos_fixos.dart` |
| Ler o OFX e conferir com o banco | `lib/despesas/leitor_extrato.dart`, `lib/despesas/conferencia_banco.dart`, `lib/despesas/banco_service.dart` |
| Quanto sobra e quanto custa cada pessoa | `lib/despesas/saldo_livre.dart`, `lib/despesas/gastos_por_pessoa.dart` |
| O que falta resolver | `lib/despesas/pendencias.dart` |
| Extrato com filtros | `lib/despesas/extrato_de_gastos.dart` |
| Fotos | `lib/despesas/recibos.dart`, `lib/despesas/recibos_repository_mysql.dart` |
| Memória, arquivo e MySQL | `lib/despesas/despesas_repository.dart`, `lib/despesas/despesas_repository_mysql.dart` |
| Planilha do Google | `lib/despesas/planilha_despesas_csv.dart`, `lib/despesas/juntar_planilha.dart` |
| Telas | `lib/painel_web/telas/gastos/`, `lib/painel_web/carregador_gastos.dart`, `lib/painel_web/acoes/acoes_gastos.dart` |
| Os dois PDFs | `lib/extrato_pdf/` (`extrato_da_dona.dart` faz as contas e as frases; `pdf_da_dona.dart` desenha) |
| Menu do terminal | `lib/cli/menu_despesas.dart` |

## Testes

- `dart test test/despesas test/extrato_pdf test/painel_web/gastos_test.dart`:
  as regras, os PDFs e a tela de ponta a ponta.
- `dart test -t mysql -j 1 test/repositories/modulos_mysql_test.dart` num MySQL
  de teste, com `CADERNO_TESTE_PODE_APAGAR=sim`. Troca a tabela inteira de
  gastos: **nunca** no banco da fazenda.
- `test/navegador/gastos.mjs`: 31 passos num navegador de verdade. Como rodar
  está no começo do arquivo.

## O que falta

- **Um extrato de verdade do Banco do Brasil.** A leitura do OFX foi testada com
  arquivos montados a partir das regras do formato, não com um do banco da
  fazenda. O primeiro que a secretária trouxer mostra antes de guardar: se algo
  parecer errado, não guarde e mande o arquivo para quem cuida do sistema.
