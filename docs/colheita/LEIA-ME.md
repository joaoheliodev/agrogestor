# Colheita do café

Quanto cada pessoa colheu, quanto isso vale e o que já foi pago. A secretária
usa a tela **Colheita** do painel; na lavoura, a anotação é feita no celular e
passa pela aprovação, como os outros serviços.

O passo a passo de cada tela está no manual do administrador
([`docs/ajuda/manual_admin.md`](../ajuda/manual_admin.md), "Colheita do café") e
no do trabalhador ([`docs/ajuda/manual_trabalhador.md`](../ajuda/manual_trabalhador.md)).

## Testar no computador (sem banco)

```bash
dart run test/navegador/colheita_servidor.dart     # http://127.0.0.1:8087/
```

Abre com dados inventados: "Administradora Teste" (senha `senha-forte-1`) e, em
`/campo/`, "Fulano Teste" (PIN `123456`).

## As regras

1. **O alqueire é de cada talhão.** Em **Peso e valor** fica quanto pesa e
   quanto vale 1 alqueire de cada talhão. Um talhão pode ter 30 kg e o do lado,
   34 kg. Por isso um lançamento é de um talhão só.
2. **Alqueires ou quilos.** Quem mede em alqueires escreve alqueires. Quem usa a
   balança escreve os quilos, e o sistema passa para alqueires com o peso do
   talhão, com duas casas. Quem traz o arquivo da balança em **Balança** não
   escreve nada: a conta sai de cada pesagem ([`balanca.md`](balanca.md)).
3. **O preço vale a partir de um dia.** Mudar o peso ou o valor no meio da
   colheita não muda o que foi colhido antes desse dia.
4. **O que já foi pago não muda.** Nem quando o peso ou o valor muda, nem por
   correção: para mexer num dia pago, desfaz o acerto primeiro.
5. **Falta de peso ou valor não trava.** Dá para lançar e aprovar; a conta sai
   quando a medida é preenchida, e a tela avisa o que falta.
6. **Acerto por dias escolhidos.** A mesma pessoa pode ter vários acertos na
   safra. A secretária marca os dias, seguidos ou não, vê quanto a pessoa colheu
   e quanto pagar, e o recibo sai com esses dias. Funcionário fixo também recebe
   por alqueire, igual aos temporários, menos quem **recebe só CLT** (marcado em
   **Equipe**): o que ele colhe conta em alqueires, com valor zero, e não aparece
   no acerto ([`docs/equipe/LEIA-ME.md`](../equipe/LEIA-ME.md)).
7. **A turma toda de uma vez.** Em **Acerto > Acertar a turma toda** a secretária
   escolhe os dias e a forma de pagamento, deixa marcado quem vai receber e fecha
   tudo com um botão. Cada pessoa recebe o que colheu nesses dias, já sem o
   adiantamento, e fica com o seu recibo. A chave Pix e o número do cheque são de
   cada uma. Fecham todos, ou nenhum: se a conta de alguém mudou depois que a
   tela abriu, nada é salvo e o recado diz de quem. Quem tem dia sem o peso ou o
   valor do alqueire não pode ser marcado.
8. **Adiantamento** fica guardado e é descontado, todo ou em parte, num acerto.
   Em **Acerto** e em **Temporários**, o que falta pagar já vem sem ele. Em
   **Colhido** o valor é o do período, com o adiantamento escrito embaixo.
9. **Cada pagamento vira um gasto** do tipo Colheita, com a pessoa, a forma e o
   cheque. Desfazer tira dos gastos. O sistema só anota: não faz o Pix.
10. **O recibo leva o nome da fazenda**, que fica em **Parâmetros**. Sem ele, sai
    uma linha para escrever à mão.
11. **Temporário** é o vínculo de quem veio para a colheita. Entra vários de uma
    vez em **Equipe > Temporários**; o nome novo que vem do celular entra na
    equipe quando a colheita é aprovada.
12. **Chave Pix é dado pessoal.** Fica no cadastro da pessoa e no recibo. Não vai
    para o celular do funcionário, para o histórico de alterações, para os logs
    nem para a descrição do gasto. Vai na cópia dos dados.
13. **Um não desfaz o que o outro corrigiu.** A tela de corrigir manda de volta
    um resumo do que mostrou (`lib/logica/retrato.dart`). Se o lançamento mudou
    depois que ela abriu, nada é salvo, e ela passa a mostrar os números de
    agora. O cadastro da pessoa, em **Equipe**, faz igual.

O recado de uma tela vai no endereço da página (`?erro=`), que fica no log de
acesso do servidor. Por isso, a lista de temporários com telefone ou documento
colado é recusada dizendo a linha e o nome, sem repetir o número.

Número fora do comum pede confirmação, sem proibir: mais de 60 alqueires de uma
pessoa num dia, alguém com mais do triplo da turma, alqueires escritos como
quilos (a turma nem chega a 1 alqueire), a mesma pessoa duas vezes no mesmo
talhão e dia, peso fora de 15 a 60 kg, valor fora de R$ 5 a R$ 200,
adiantamento acima de R$ 3.000 e dia com mais de 200 dias. Os limites ficam em
[`lib/logica/limites_de_bom_senso.dart`](../../lib/logica/limites_de_bom_senso.dart).

Nem com a confirmação passa o que só pode ser engano: alqueire com menos de 1
quilo, mais de 1.000.000 de alqueires ou quilos de uma pessoa, e data antes de
2000 ou mais de um ano à frente, também no "bom para" do cheque.

No pagamento, tudo o que parece engano vem em uma pergunta só, antes de gravar.
Isso vale também para a folha de cheque repetida, na turma ou nos gastos.

## Onde está cada coisa

| Parte | Arquivo |
|---|---|
| Tabelas e colunas | `banco/colheita.sql` e `banco/balanca.sql` (já estão no `banco/systemagro.sql`) |
| Regras: lançar, medidas, acerto, turma, adiantamento, recibo | `lib/colheita/colheita_service.dart` |
| Contas em centésimos inteiros | `lib/colheita/contas_colheita.dart` |
| Peso e valor por data | `lib/colheita/medida_alqueire.dart` |
| Memória e MySQL | `lib/colheita/colheita_repository.dart`, `lib/colheita/colheita_repository_mysql.dart` |
| O arquivo da balança | `lib/balanca/` e [`balanca.md`](balanca.md) |
| Ligação com os gastos | `lib/colheita/gastos_da_colheita.dart`, `lib/colheita/gastos_da_colheita_despesas.dart` |
| Telas do painel | `lib/painel_web/telas/colheita/`, `lib/painel_web/acoes/acoes_colheita.dart` |
| Temporários | `lib/equipe/temporarios.dart`, `lib/painel_web/telas/tela_equipe_pessoas.dart` |
| Celular | `lib/campo/web/script_celular.dart` (anotar), `lib/campo/web/script_aprovacoes.dart` (aprovar) |
| Aprovação do que veio do celular | `lib/campo/aprovacao_service.dart` |

Um serviço é colheita quando é contado em `alqueires`. Assim, serviço novo
cadastrado com essa medida já aparece na tela Colheita e no celular do mesmo
jeito. Até dezembro de 2026 os serviços da colheita contavam em `medidas`: a
troca é feita na leitura (`operacao_repository_mysql.dart`), para o site antigo
continuar abrindo depois de rodar o `colheita.sql`.

## Testes

- `dart test test/colheita`: as regras, as mesmas na memória e no MySQL, e o
  caminho do celular até o recibo.
- `dart test -t mysql -j 1 test/colheita` num MySQL de teste, com
  `CADERNO_TESTE_PODE_APAGAR=sim`.
- `test/navegador/colheita.mjs`: 41 passos num navegador de verdade, do celular
  do funcionário até o recibo impresso. Como rodar está no começo do arquivo.
- `test/navegador/balanca.mjs`: 32 passos com o arquivo da balança.

## O que falta

- **A resposta da fazenda sobre o arquivo da balança**, antes de ele ir para o
  site: se o pagamento sai de cada pesagem. Está em [`balanca.md`](balanca.md).
