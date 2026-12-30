# Aba Preço

Em **Relatórios > Preço**, no painel, a secretária escreve quanto custa 1 litro
ou 1 quilo de cada produto, e a tela mostra quanto cada talhão gastou, em reais.
Pedido do João em 30/12/2026: uma aba **opcional** e **temporária**. Ela não existe
no celular do funcionário, e nada mais no sistema usa esses preços.

## Regras

- A conta é a quantidade aplicada no talhão vezes o preço. A quantidade é a mesma
  de **Talhão e safra**: dose aplicada por hectare vezes os hectares do talhão. Dose
  só planejada não é gasto.
- **Cada produto tem um preço só, o de agora.** Mudar o preço muda a conta das
  aplicações antigas também. Não há preço por data nem por safra.
- Por litro e por quilo são preços à parte: não dá para passar de um para o outro
  sem a densidade. O produto que ainda não entrou no galpão nem foi aplicado não tem
  medida, e a pessoa escolhe.
- Produto sem preço fica fora da soma, e a tela diz quais faltam. Campo apagado tira
  o preço.
- Cada produto é arredondado para centavos antes de somar: a soma do que aparece na
  tela é o total que aparece na tela.
- Acima de R$ 3.000 por litro ou quilo, pede para conferir a vírgula. O limite está em
  `lib/logica/limites_de_bom_senso.dart`.
- Só é gravado o campo em que a pessoa mexeu. Se outra pessoa mudou o mesmo preço no
  meio, a tela avisa e não grava nada.

## Onde está cada coisa

| O quê | Onde |
|---|---|
| A conta do gasto | `lib/preco/gasto_por_talhao.dart` |
| O preço guardado (memória e MySQL) | `lib/preco/` |
| A tela | `lib/painel_web/telas/tela_preco.dart` |
| Salvar os preços | `lib/painel_web/acoes/acoes_preco.dart` |
| A tabela `preco_insumo` | `banco/preco_insumo.sql` |

## Para tirar a aba

1. Apague os arquivos da tabela acima e os testes, e o que `git grep -iE "preco_insumo|aba=preco|AcoesPreco|TelaPreco|PrecoInsumo"`
   ainda achar.
2. Publique a versão sem a aba.
3. Só depois, com o admin do banco: `DROP TABLE preco_insumo;`. Os preços escritos se
   perdem. Nenhuma outra tabela muda.

## Testes

- `dart test test/preco test/painel_web/preco_test.dart`: a conta, as regras na memória
  e a tela.
- `dart test -t mysql -j 1 test/preco`: as mesmas regras num MySQL de teste, com
  `CADERNO_TESTE_PODE_APAGAR=sim`.
- `test/navegador/painel_no_navegador.mjs` escreve um preço num navegador de verdade.
