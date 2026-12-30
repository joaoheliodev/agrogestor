# Estoque e contagem do galpão

O saldo de cada produto é o que entrou menos o que foi aplicado. Com o tempo ele
se afasta do galpão: dose maior que a anotada, produto que vazou, serviço que
ninguém anotou. Na tela **Estoque**, **Contar** acerta o saldo com o que tem de
verdade, e o que faltou aparece em **Desperdício**.

## As regras

- Depois de uma contagem, o saldo é o que foi contado, mais o que entrou, menos
  o que foi aplicado **depois dela**. Sem contagem, vale tudo desde o começo.
- O que foi aplicado conta pelo **dia do serviço**, e não pelo dia em que a
  anotação chegou. A que o celular mandou atrasada não sai duas vezes. No dia da
  contagem, a pessoa diz se contou antes ou depois do serviço.
- A entrada do mesmo dia conta pela ordem em que foi anotada
  (`contagem_galpao.ultima_entrada`): o caminhão que chegou depois da contagem
  soma.
- Produto que se mede em litros e em quilos tem uma contagem para cada medida.
  Contar zero vale: quer dizer que acabou.
- **Quanto faltou não fica gravado.** A conta é refeita em toda leitura: quando
  chega a anotação atrasada que explica a falta, ela some do Desperdício sozinha.
- A tela mostra o que muda antes de guardar. Contagem muito longe do saldo (mais
  da metade), ou de mais de 31 dias atrás, pede para conferir. Os limites estão em
  `lib/logica/limites_de_bom_senso.dart`.
- Contagem com dia anterior à que está valendo é recusada. **Desfazer** apaga a
  contagem, e vale a de antes. O Histórico guarda quem contou e quem desfez.

## Onde está cada coisa

| O quê | Onde |
|---|---|
| As contas da contagem | `lib/galpao/contagem_galpao.dart` |
| Conferir, guardar e desfazer | `lib/galpao/contagem_service.dart` |
| O formulário e as contagens do produto | `lib/painel_web/telas/contagem_do_galpao.dart` |
| O saldo e a situação de cada produto | `lib/logica/calculo_estoque.dart` |
| A tabela `contagem_galpao` | `banco/contagem_equipamentos_fotos.sql` |

## Testes

- `dart test test/galpao test/painel_web/contagem_test.dart`: as regras, na
  memória, e a tela.
- `dart test -t mysql -j 1 test/galpao`: as mesmas regras num MySQL de teste, com
  `CADERNO_TESTE_PODE_APAGAR=sim`.
- `test/navegador/painel_no_navegador.mjs` conta um produto num navegador de
  verdade.
