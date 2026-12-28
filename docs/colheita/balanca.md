# O arquivo da balança

A balança da colheita grava uma linha para cada pesagem e exporta tudo num
`.csv`. Este guia diz como o arquivo é e como a conta tem de ser feita. A
leitura dele ainda não existe no sistema: é o que falta na
[colheita](LEIA-ME.md).

Aqui e nos testes os nomes, os talhões e os pesos são inventados. O arquivo de
verdade tem o nome e a produção de cada pessoa e **não entra no repositório**.

## Como o arquivo é

- Texto em ISO-8859-1 (Latin-1), linhas com CRLF, sem BOM.
- Sem cabeçalho: a primeira linha já é uma pesagem.
- Separado por ponto e vírgula, com 12 colunas.

```
10/08/2026;07:43:55;2;Beltrano;248;245,5;2.5;kg;102;Usuario 3;BOA VISTA JABUT;32
```

| Nº | Coluna | Exemplo | Como vem |
|---|---|---|---|
| 1 | Dia | `10/08/2026` | dd/mm/aaaa |
| 2 | Hora | `07:43:55` | hora local da balança |
| 3 | Código da pessoa | `2` | número |
| 4 | Nome da pessoa | `Beltrano` | muitas vezes só o primeiro nome |
| 5 | Peso bruto | `248` | decimal com **vírgula** |
| 6 | Peso líquido | `245,5` | decimal com **vírgula** |
| 7 | Tara | `2.5` | decimal com **ponto** |
| 8 | Unidade | `kg` | sempre `kg` |
| 9 | Número da pesagem | `102` | sobe de 1 em 1 |
| 10 | Usuário | `Usuario 3` | no arquivo visto, um para cada talhão |
| 11 | Talhão | `BOA VISTA JABUT` | cortado em 15 letras |
| 12 | Peso de 1 alqueire | `32` | quilos, muda ao longo do dia |

## O que já foi conferido e o que não foi

Num arquivo de verdade, com 38 pesagens de dois dias:

- bruto menos tara dá o líquido em todas as linhas;
- o número da pesagem não pula nem repete;
- cada código tem sempre o mesmo nome, e cada "Usuario" tem sempre o mesmo
  talhão;
- a última coluna vai de 26 a 33, não acompanha o peso líquido e **muda no mesmo
  talhão e no mesmo dia**, em blocos de pesagens seguidas.

Falta quem usa a balança confirmar:

- que a última coluna é o peso de 1 alqueire em quilos (e não o preço);
- que "Usuario" é o número do talhão;
- como sai um peso de mil quilos ou mais (`1012,5` ou `1.012,5`): nenhum
  apareceu.

## A conta é de cada pesagem

O peso do alqueire muda durante o dia. Por isso os alqueires saem de **cada
pesagem**, com o peso do alqueire que está na linha dela, e depois são somados:

| Pesagem de Beltrano em 10/08 | Quilos | 1 alqueire pesa | Alqueires |
|---|---|---|---|
| 07:43 | 245,5 | 32 | 7,67 |
| 10:18 | 260 | 26 | 10,00 |
| **Soma do dia** | **505,5** | | **17,67** |

Somar os quilos e dividir por um peso só (o de **Peso e valor**, 32) daria
15,80: quase 2 alqueires a menos para a mesma pessoa.

Hoje `medirColheita` faz isso com tudo o que veio em quilos e ainda não foi
pago, cada vez que alguém muda o preço do alqueire. O que vier da balança
precisa ficar de fora dessa parte: só o valor em reais acompanha o preço.

Cada pesagem é arredondada em duas casas com `alqueiresDosQuilos`, e a soma é a
das pesagens arredondadas. Fulano, com três de 110 kg a 32, tem 3,44 + 3,44 +
3,44 = 10,32. É o que ele consegue conferir na lista.

## O exemplo dos testes

[`test/balanca/exemplo_balanca.csv`](../../test/balanca/exemplo_balanca.csv) tem
16 pesagens de 7 pessoas: 3.968 kg e 131,70 alqueires.

| Dia | Talhão na balança | Pesagens | Pessoas | Quilos | Alqueires |
|---|---|---|---|---|---|
| 10/08 | Usuario 3, BOA VISTA JABUT | 8 | 4 | 1.431,5 | 46,82 |
| 10/08 | Usuario 4, BOA VISTA 7 (SE | 1 | 1 | 187,5 | 6,47 |
| 10/08 | Usuario 5, BOA VISTA 7 (SE | 1 | 1 | 187,5 | 6,05 |
| 10/08 | Usuario 12, MORRO 12 | 1 | 1 | 402 | 13,86 |
| 11/08 | Usuario 12, MORRO 12 | 4 | 3 | 1.149 | 40,00 |
| 11/08 | Usuario 20, SEDE LARANJEIRA | 1 | 1 | 610,5 | 18,50 |

Dois talhões têm o mesmo nome cortado ("7 (sete) Cima" e "7 (sete) Baixo"): só o
"Usuario" diz qual é qual.

[`test/balanca/exemplo_balanca_2.csv`](../../test/balanca/exemplo_balanca_2.csv)
é o mesmo arquivo exportado mais tarde. Tem 8 pesagens: as 4 últimas do primeiro
(113 a 116), que não podem entrar de novo, e 4 novas (117 a 120), com 1.169 kg e
36,86 alqueires.
