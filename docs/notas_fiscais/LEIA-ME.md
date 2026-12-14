# Notas fiscais e compras (planilha "Nf 2026" dentro do Caderno)

A planilha de notas fiscais da fazenda agora faz parte do Caderno de Campo. Tudo o
que o importador em Apps Script fazia foi portado para Dart, e o app ganhou consultas
de gastos simples de usar.

## Como abrir

| Comando | O que abre |
|---|---|
| `dart run bin/painel.dart` | **Painel no navegador** (recomendado). Abra `http://127.0.0.1:8080/`; as compras ficam na aba **7. Compras e Notas** (`http://127.0.0.1:8080/compras/`). |
| `dart run bin/caderno.dart` | Menu completo do Caderno. A opção **12** é "Notas fiscais e compras". |
| `dart run bin/caderno.dart --web` | O mesmo painel do navegador, aberto pelo Caderno. |
| `dart run bin/notas.dart` | Só o menu de notas, direto no terminal. |
| `... --mysql` | Em `caderno.dart` e `painel.dart`: lê e grava no MySQL da AWS (configurado no `.env`). |

Sem `--mysql`, ou com o banco fora do ar, as compras ficam em `dados/notas_fiscais.csv` (mesmas colunas da
planilha; abre no Excel). A pasta `dados/` não vai para o git.

### Primeira vez

1. Na planilha "Nf 2026": Arquivo > Fazer download > Valores separados por vírgula (.csv).
2. `dart run bin/painel.dart`, aba **Importar** > "Planilha do Google (CSV)".
   (No terminal: menu de notas, opção 4.)
3. As linhas vazias são puladas e as repetidas ficam de fora (ele mostra quantas).

## O painel (abas)

- **Resumo**: gasto total do período em destaque, média por mês, maior compra, gráfico
  dos meses, onde mais se gastou e últimas compras.
- **Mês a mês**, **Por tipo** (espécie e espécie › descrição), **Por loja**, **Produtos**.
- **Preço de um produto**: histórico de preço com menor, maior, médio e quanto subiu.
- **Notas fiscais**: uma linha por nota; clique para ver os produtos e o link da nota.
- **Procurar**: produto, loja, tipo ou número da nota, várias palavras juntas.
- **Importar**: XML de NF-e (vários de uma vez, com prévia editável), CSV da planilha
  e o botão para baixar o CSV de volta para o Google Sheets.
- **Conferir erros**: compras lançadas duas vezes, mesma nota com datas diferentes,
  sem valor, sem data, conta que não fecha, sem loja, sem tipo. Apaga as cópias
  repetidas com dois cliques.

Todas as abas obedecem ao **Período** lá em cima (tudo, este ano, ano passado, últimos
12 meses, este mês, ou duas datas). O servidor só escuta no próprio computador.

## Por que CSV e não a API do Google Sheets

- Funciona sem internet e sem credencial do Google (não há chave para vazar no git).
- A planilha continua sendo a mesma: baixar CSV e importar CSV são dois cliques no Sheets.
- O importador em Apps Script continua valendo dentro da planilha para quem prefere
  importar o XML direto lá. As regras são as mesmas nos dois lados.
- Se um dia quiserem sincronizar automático, basta criar um `ComprasRepository` novo
  (ex.: `ComprasRepositoryGoogleSheets`) com conta de serviço: menu, painel e
  consultas não mudam.

## Regras (iguais às do Apps Script, com uma correção)

- Valores vêm do XML, nunca de chute. Valor total = vProd − vDesc (desconto abatido);
  valor unidade = total ÷ quantidade da NF. Frete/IPI/ST aparecem como aviso.
- Embalagem com medida no nome ("20L", "25 KG"): quantidade vira litros/kg e o valor
  unidade fica o preço da embalagem (convenção da planilha).
- **Correção**: tonelada (`TON`/`T`) agora vira kg (2 t = 2.000 kg). O Apps Script
  deixava "2 Kg".
- Metro não existe no dropdown da planilha: vira "Unidade" com observação.
- Nome curto, Espécie e Descrição: 1) produto igual já na planilha; 2) regra por NCM;
  3) o tipo mais comprado naquela loja. Tudo editável na prévia.
- Nota já lançada (mesma loja + número) é marcada e, por padrão, não é gravada.
- Nota de devolução (finNFe = 4) aparece com aviso.
- Histórico de preço compara **total ÷ quantidade** (por L, kg ou unidade), que vale
  para qualquer tamanho de embalagem. O "Valor unidade" da planilha não serve para isso
  porque às vezes é o preço da embalagem.

## Ligação com o Caderno de Campo

No menu do Caderno, opção 12 > 8 "Insumos comprados x cadastro do Caderno": lista as
compras com espécie "Insumos", mostra qual insumo cadastrado corresponde a cada uma e
cadastra os que faltam (tipo = Descrição da planilha, ex.: Herbicida). Assim os insumos
comprados já aparecem ao registrar uma aplicação.

## Banco (MySQL na AWS)

Tabela nova `nota_fiscal_item` (`banco/notas_fiscais.sql`), com as colunas da planilha.
Não mexe em `compra`/`item_compra`: aquelas são o recorte de insumos de aplicação; esta
guarda todas as compras (gasolina, peças, EPI...).

```bash
# com o .env preenchido e o global-bundle.pem na raiz (ver docs/historico/RESUMO_ANTIGRAVITY.md)
dart run tool/aplicar_sql.dart banco/notas_fiscais.sql
dart run bin/painel.dart --mysql
```

Para levar ao banco o que já está no arquivo: abra o painel com `--mysql`, aba
Importar > CSV, e escolha `dados/notas_fiscais.csv`.

## Onde está o código

| Arquivo | Papel |
|---|---|
| `lib/notas/item_nota.dart` | `ItemNota`: uma linha da planilha. |
| `lib/notas/nfe_xml.dart` | Lê o XML da NF-e e monta as linhas (porta do `Nfe.html`). |
| `lib/notas/planilha_csv.dart` | Lê e escreve o CSV da planilha (vírgula ou ponto e vírgula). |
| `lib/notas/conferencia_notas.dart` | Acha os erros conhecidos da planilha. |
| `lib/notas/consultas_compras.dart` | Período, resumo, agrupamentos, mês a mês, preço, notas. |
| `lib/notas/ligacao_insumos.dart` | Compras de insumo x cadastro de insumos do Caderno. |
| `lib/notas/compras_repository*.dart` | Onde as compras ficam: memória, arquivo CSV, MySQL. |
| `lib/notas/painel/` | Painel de compras (servidor e página). Fica dentro do painel da fazenda (`lib/painel_web/`) no endereço `/compras/`. |
| `lib/cli/menu_notas.dart` | O menu de notas no terminal. |
| `test/notas/`, `test/cli/menu_notas_test.dart` | Testes (rodam sem banco). |

Os dados de teste em `test/notas/arquivos/` são fictícios.
