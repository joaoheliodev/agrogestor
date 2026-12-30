# O arquivo da balança

A balança da colheita grava uma linha para cada pesagem e exporta tudo num
`.csv`. Em **Colheita > Balança** a secretária traz esse arquivo, diz quem é
cada um e guarda: a colheita do período entra de uma vez. O passo a passo dela
está no manual do administrador
([`docs/ajuda/manual_admin.md`](../ajuda/manual_admin.md), "Com o arquivo da
balança"). Este guia diz como o arquivo é, como a conta é feita e o que não pode
mudar.

Aqui e nos testes os nomes, os talhões e os pesos são inventados. O arquivo de
verdade tem o nome e a produção de cada pessoa e **não entra no repositório**.

## Testar no computador (sem banco)

```bash
dart run test/navegador/balanca_servidor.dart     # http://127.0.0.1:8091/
```

Abre com uma fazenda inventada. Os arquivos para trazer são os de
[`test/balanca/`](../../test/balanca/): os dias deles são de 10 a 12/08/2026.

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

A leitura também aceita UTF-8, cabeçalho e outro fim de linha. Linha que não dá
para ler é recusada com o número dela e o motivo, sem repetir o que está escrito,
e o resto só é guardado se a pessoa marcar que é sem essas linhas.

## O que a fazenda já respondeu

- A última coluna é quantos quilos pesa 1 alqueire (29/12/2026).
- "Usuario" **não** é o número do talhão. Ele serve para reconhecer o mesmo nome
  da balança outra vez, e não para dizer sozinho qual talhão é.
- A varrição não passa na balança.
- O peso do alqueire usado no pagamento **varia**: às vezes usam o último peso
  medido, até de outro talhão (30/12/2026). Combina com o arquivo visto, em que o
  peso muda de uma linha para outra no mesmo talhão. Por isso a conta é de cada
  pesagem, com o peso escrito nela, e a secretária pode trocar o peso das que
  foram pagas com outro.
- A fazenda não sabe dizer, pelo arquivo, qual pesagem é do 7 (sete) Cima e qual
  é do 7 (sete) Baixo. A tela pergunta em todo arquivo.

Sem resposta, e nada depende dela:

- se o repasse passa na balança: a secretária não sabe, e a tela pergunta de qual
  serviço é o arquivo;
- como sai um peso de mil quilos ou mais (`1012,5` ou `1.012,5`): nenhum
  apareceu. Os dois são lidos como 1.012,5.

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

Cada pesagem é arredondada em duas casas com `alqueiresDosQuilos`, e a soma é a
das pesagens arredondadas. Fulano, com três de 110 kg a 32, tem 3,44 + 3,44 +
3,44 = 10,32. É o que ele consegue conferir na lista.

**Se pagaram com outro peso**, a secretária marca as pesagens no arquivo guardado
e escreve o "Peso certo de 1 alqueire". Os alqueires e o valor delas são
refeitos. O que a balança escreveu continua guardado (`peso_alqueire_kg`) e
aparece embaixo do peso da conta (`peso_na_conta_kg`), e o mesmo arquivo, mandado
de novo, continua sendo reconhecido.

Quando alguém muda **Peso e valor**, `medirColheita` refaz a conta do que ainda
não foi pago. No que veio da balança ela só refaz o **valor em reais**: os
alqueires continuam os da pesagem.

## As regras

1. **A mesma pesagem não entra duas vezes.** Ela é a mesma quando tem a mesma
   hora e o mesmo número. Se voltar com outros dados, a tela mostra as duas e não
   troca sozinha.
2. **Quem é cada um se responde uma vez.** O par código e nome da balança fica
   ligado à pessoa da equipe, e o par usuário e nome, ao talhão. O sistema põe os
   nomes parecidos primeiro, mas nunca escolhe sozinho.
3. **Talhões que ficam iguais quando a balança corta o nome** são perguntados em
   todo arquivo: o da outra vez pode não ser o de agora.
4. **Deixar de fora** uma pessoa ou um talhão não impede o resto. O mesmo arquivo,
   mandado de novo, traz só o que faltou.
5. **Colheita que já estava anotada** à mão ou pelo celular, da mesma pessoa, no
   mesmo dia e talhão: a tela pergunta se é a mesma. Nenhuma resposta vem marcada.
   Se for a mesma, a pesagem fica guardada, fora da conta.
6. **Fora do comum** pede "Conferi": mais de 60 alqueires de uma pessoa num dia,
   alqueire fora de 15 a 60 kg (também quando alguém troca o peso), dia com mais
   de 200 dias. Dia que ainda não chegou é recusado.
7. **O que veio da balança só muda em Balança**, com o motivo. Lançar e Colhido
   mostram e levam para o arquivo.
8. **Quem já recebeu não muda.** Nem corrigir, nem desfazer o arquivo: primeiro
   desfaz o acerto.
9. **Tudo ou nada.** O arquivo, as pesagens, as pessoas novas e os serviços entram
   juntos. Se algo falhar no meio, nada fica.
10. **Desfazer tira da colheita, e não da lista.** O arquivo continua lá, como
    desfeito, com quem desfez e quando.
11. **Nome não vai no endereço da página** nem no log, porque o recado de uma
    tela (`?ok=`, `?erro=`) fica no log de acesso do servidor.

## Onde está cada coisa

| Parte | Arquivo |
|---|---|
| Tabelas e colunas | `banco/balanca.sql` (já está no `banco/systemagro.sql`) |
| Ler o arquivo | `lib/balanca/arquivo_balanca.dart` |
| A conta de cada pesagem | `lib/balanca/contas_balanca.dart` |
| O que perguntar antes de guardar | `lib/balanca/previa_balanca.dart` |
| Guardar, corrigir e desfazer | `lib/balanca/balanca_service.dart` |
| Memória e MySQL | `lib/balanca/balanca_repository.dart`, `lib/balanca/balanca_repository_mysql.dart` |
| O que a tela manda | `lib/painel_web/acoes/acoes_balanca.dart` |
| Telas | `lib/painel_web/telas/colheita/`: `balanca_colheita.dart`, `conferir_balanca.dart` e `arquivo_da_balanca.dart` |

Cada arquivo guardado vira **um serviço por dia e talhão**, marcado em
`servico.id_importacao_balanca`. Daí para a frente é a colheita de sempre:
Colhido, Acerto, recibo e gastos não sabem de onde ela veio.

O arquivo que alguém está conferindo fica na memória do servidor por uma hora, no
máximo cinco de cada vez. Se o site for atualizado no meio, a pessoa escolhe o
arquivo de novo.

## Testes

- `dart test test/balanca test/painel_web/balanca_test.dart`: a leitura, as regras
  na memória e a tela pelo servidor.
- `dart test -t mysql -j 1 test/balanca` num MySQL de teste, com
  `CADERNO_TESTE_PODE_APAGAR=sim`: as mesmas regras no banco, e a falha no meio.
- `test/navegador/balanca.mjs`: 32 passos num navegador de verdade, também sem
  JavaScript e no celular. Como rodar está no começo do arquivo.

### O exemplo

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

Dois talhões têm o mesmo nome cortado: "7 (sete) Cima" e "7 (sete) Baixo".

[`test/balanca/exemplo_balanca_2.csv`](../../test/balanca/exemplo_balanca_2.csv)
é o mesmo arquivo exportado mais tarde. Tem 8 pesagens: as 4 últimas do primeiro
(113 a 116), que não podem entrar de novo, e 4 novas (117 a 120), com 1.169 kg e
36,86 alqueires.
