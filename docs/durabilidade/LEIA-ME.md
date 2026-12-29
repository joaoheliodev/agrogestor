# Durabilidade: o sistema aguenta anos de uso?

## O que fazer todo mês e todo ano

| Quando | O quê |
|---|---|
| Todo mês | **Ajustes > Cópia dos dados > Baixar cópia**, e guardar o arquivo fora do sistema (Google Drive ou pendrive). A tela Início lembra depois de 35 dias. As fotos dos recibos não vão nela: guardar os recibos de papel. |
| Todo mês | Em **Gastos > Banco**, trazer o extrato do mês e resolver o que ninguém lançou. |
| Todo ano, em janeiro | Domínio: ver o vencimento no Registro.br e pagar. Dá para pagar vários anos de uma vez. Vencido, ele para depois de duas semanas. |
| Todo ano, em janeiro | Publicar de novo, mesmo sem novidade: o instalador atualiza o certificado do RDS, as faixas da Cloudflare e o Caddyfile. |
| Todo ano, em janeiro | Depois de publicar, `aws login` e `bash deploy/so_pela_cloudflare.sh fechar SEU-DOMINIO`: troca no firewall da AWS as faixas de IP que a Cloudflare mudou. Publicar não faz isso, e quem chega por uma faixa que falta vê o erro 522. |
| Todo ano, em janeiro | No console do RDS, ver se há manutenção pendente e conferir o backup automático (7 dias ou mais) e a proteção contra exclusão. |
| Todo ano, em janeiro | Testar uma cópia: `banco/systemagro.sql` num banco vazio e `dart run tool/voltar_copia.dart arquivo.zip`. Cópia que ninguém testou não é cópia. |
| Todo ano, em janeiro | Em **Equipe**, desativar quem saiu da fazenda. |
| No fim da colheita | Em **Equipe > Temporários**, dar a saída de quem foi embora: a lista do celular fica curta. |

Datas que já se sabe:

| Data | O que acontece | O que fazer |
|---|---|---|
| Fim do plano gratuito da AWS (6 meses da criação da conta, ou quando os créditos acabarem) | A conta fecha sozinha, e em 90 dias a AWS apaga tudo ([AWS](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html)) | **Upgrade plan** no console, antes |
| 10/02/2027 | O certificado do site passa a durar 64 dias, e 45 dias em 2028 ([Let's Encrypt](https://letsencrypt.org/2026/10/07/64-day-certs.html)) | Nada: o Caddy renova quando falta um terço do prazo |
| 2027 | O Google deve passar a exigir desenvolvedor registrado também para APK mandado como arquivo ([Android](https://android-developers.googleblog.com/2026/03/android-developer-verification-rolling-out-to-all-developers.html)) | Registrar o app na conta gratuita de distribuição limitada (até 20 aparelhos), ou usar o app instalado pelo Chrome (**Instalar neste celular**), que não é APK de fora |
| 31/05/2029 | Acabam as atualizações gratuitas do Ubuntu 24.04 ([Ubuntu](https://documentation.ubuntu.com/release-notes/24.04/)) | Criar uma EC2 com o Ubuntu novo e publicar nela, ou ligar o [Ubuntu Pro](https://ubuntu.com/pro) |
| 31/07/2029 | O RDS começa a cobrar suporte estendido do MySQL 8.4 ([AWS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/MySQL.Concepts.VersionMgmt.html)) | Atualizar para o MySQL 9.7, com snapshot antes |

## Dez anos de dados (revisão de 22 e 23/12/2026)

Um MySQL 8.4 de teste foi cheio com dez anos de fazenda inventada: 299.518
linhas em 28 tabelas, 20.000 linhas de compras. Cada tela foi medida antes e
depois das mudanças, no mesmo computador:

| Tela | Antes | Depois |
|---|---|---|
| Início | 0,78 s | 0,12 s |
| Aprovações, todas | 0,26 s, 723 KB | 0,03 s, 16 KB |
| Estoque | 0,49 s, 128 KB | 0,07 s, 66 KB |
| Talhão e safra | 0,58 s, 801 KB | 0,11 s, 50 KB |
| Histórico | 0,62 s, 5.927 KB | 0,10 s, 50 KB |
| Correções | 0,53 s, 2.707 KB | 0,09 s, 31 KB |
| Despesas | 4,48 s, 869 KB | 0,45 s, 116 KB |
| Compras, notas | 0,70 s, 7.105 KB | 0,29 s, 19 KB |
| Salvar uma conta | 8,23 s | 0,91 s |

Em 24/12/2026 a tela Despesas virou **Gastos**, com uma linha para cada gasto, e
foi medida de novo com 36.000 gastos, 36.000 pagamentos e 32.400 linhas do banco
(dez anos com 300 gastos por mês):

- Cada parte da tela: de 3,0 a 3,9 s para 0,19 a 0,40 s.
- A primeira vez depois de ligar o servidor, ou de mudar o banco por fora,
  continua lenta: 2,6 a 3,0 s.
- Salvar um gasto leva 0,95 s (não foi medido antes da mudança).

Lá a leitura inteira fica na memória do servidor, e só é refeita quando a soma
das tabelas (`CHECKSUM TABLE`) muda no banco. A memória do painel foi a 128 MB.

O que mudou para isso:

- As listas que crescem vêm em páginas, e as somas são feitas pelo banco.
  Aprovações mostrava só 25 pendentes mesmo com 40; agora mostra todos, do mais
  antigo para o mais novo.
- Despesas, folha e compras gravam só a diferença entre a tela e o banco
  (`lib/repositories/mysql/gravar_diferenca.dart`).
- "Estoque baixo" compara com o que entrou e saiu nos últimos 12 meses. Antes
  comparava com tudo o que já entrou: em dez anos, até um galpão cheio parecia
  vazio. Produto parado há mais de dois anos aparece como "Sem uso", e não como
  falta.
- O que confere e depois grava passa por uma fila (`lib/util/um_por_vez.dart`):
  duas abas abertas não cadastram o mesmo talhão duas vezes.
- CSS e JavaScript têm a versão no endereço: o navegador guarda por um ano e
  troca na hora quando o sistema é atualizado.
- **Cópia dos dados**: um `.zip` com todas as tabelas (5,8 s para os dez anos) e
  `tool/voltar_copia.dart`, que põe tudo num banco vazio (8,2 s). A ida e a volta
  foram conferidas tabela por tabela. Senha, PIN e folha ficam de fora.
- No servidor: o Caddy corta conexão parada (o 2.6.2 do Ubuntu esperava para
  sempre), o certificado do RDS é baixado de novo a cada publicação e o servidor
  reinicia às 3h30 quando uma atualização de segurança precisar.

Memória do painel com os dez anos: 58 MB parado e 120 MB no pico, durante a
cópia. Cabe com folga na `t3.micro`.

## O que foi corrigido na revisão de 12/12/2026

Todos os scripts de `banco/` foram rodados num MySQL 8.0.46 de verdade, e o
programa gravou e leu de volta em cada tabela nova.

| Problema | O que acontecia | O que mudou |
|---|---|---|
| Conexão que cai | O RDS derruba a conexão parada depois de 8 horas. O painel web e o servidor do celular ficam ligados por dias: a partir daí, todo pedido dava "Erro de persistência" até reiniciar o programa. | `ConexaoMysql` testa a conexão antes de usar e reconecta sozinha. Um comando que falhou no meio não é repetido (poderia gravar duas vezes). |
| Dois pedidos ao mesmo tempo | O painel atende vários pedidos juntos, mas a conexão é uma só. Dois salvamentos ao mesmo tempo davam "Already in transaction", ou os comandos de um entravam na transação do outro. | Os pedidos entram numa fila (um por vez). |
| Entrada no galpão sumia | "Registrar entrada no galpão" guardava só na memória, mesmo com o MySQL. Ao fechar o programa, a entrada sumia e o estoque voltava a mostrar "Falta repor". | Com o MySQL, a entrada vira uma `compra` + `item_compra` (marcada "Entrada no galpão") e conta no estoque para sempre. |
| Estoque errado sem aviso | Se a leitura das entradas falhasse, o programa fingia que não havia entrada nenhuma. | Agora aparece o erro. |
| Acentos nos scripts SQL | Rodando um script por um cliente em latin1 (o `mysql` no terminal de um Linux sem UTF-8), "Variável" e "galão" ficavam corrompidos nos ENUM, e gravar uma conta "Variável" falhava. | `SET NAMES utf8mb4;` no começo dos scripts. |
| Erro sem rastro | O erro técnico do MySQL era escondido e não ia para lugar nenhum. | Vai para `logs/erros.log`, com data e hora. O arquivo troca sozinho em 1 MB, então nunca cresce. |
| Banco atrasado | Se faltava rodar um script (ex.: `despesas.sql`), o menu só dizia "Erro de persistência". | `dart run bin/testar_conexao.dart` diz qual tabela falta e qual script rodar. |
| Sem cópia fora da AWS | Não havia. | **Cópia dos dados** no painel, ou `dart run tool/copia_de_seguranca.dart` no computador: um `.zip` com um CSV por tabela (abre no Excel). A folha não entra, de propósito. |
| CI não rodava no `nao-mexer` | O CI só rodava em PR para a `main`. | Roda também no `nao-mexer`. |

## Conferido e está bem

- Todos os scripts (`schema`, `triggers`, `alter_aplicacao_reaplicacao`,
  `notas_fiscais`, `despesas`, `folha`, `lancamentos_campo`) rodam limpos no
  MySQL 8, e os que dizem "pode rodar mais de uma vez" rodam mesmo.
- Dinheiro: é `double` no Dart, mas `DECIMAL` no banco, e as contas arredondam
  para centavos com tolerância de meio centavo. Para o tamanho da fazenda não
  dá diferença; trocar tudo para centavos inteiros não compensa o risco.
- Safra que atravessa o ano (julho a junho), datas `dd/mm/aa`, 31/02 recusado.
- Trazer a mesma planilha de novo não duplica: notas usam a chave da compra;
  folha e despesas trocam só os meses que vieram no arquivo.
- Arquivos CSV locais são gravados por um arquivo temporário (uma queda de luz
  no meio não estraga o arquivo).
- `pubspec.lock` está no Git, então as versões das bibliotecas não mudam
  sozinhas.

## O que fica para depois (e por quê)

1. **Modo offline do Caderno perde o que foi digitado.** Com `--mysql` e a AWS
   fora do ar, o programa abre em memória: aplicações cadastradas ali somem ao
   fechar. O aviso aparece, mas é fácil não ler. Sugestão: no modo offline,
   não deixar cadastrar aplicação (só consultar), ou guardar numa fila local
   que sobe quando o banco voltar.
2. **Notas, gastos e folha gravados em arquivo com o banco fora do ar não sobem
   sozinhos** para o MySQL quando ele volta. Hoje é preciso lançar de novo, ou
   trazer a planilha (notas e folha).
3. **Painel e terminal salvando gastos no mesmo instante** ainda podem se
   atropelar. Pelo painel, que faz uma coisa de cada vez, não acontece.
4. **Estoque sem "ajuste de inventário".** O saldo é tudo o que entrou menos
   tudo o que foi aplicado, desde sempre. Com os anos, vazamento e perda fazem
   o número do sistema se afastar do galpão. Sugestão: uma contagem por safra
   que acerta o saldo.
5. **Área corrigida muda o passado.** A quantidade gasta é dose × hectares do
   talhão: corrigir os hectares muda também as aplicações antigas dele.
6. **Sem número de versão do banco.** O `testar_conexao` já diz o que falta;
   ao criar tabela ou coluna nova, acrescente em
   `lib/repositories/mysql/conferencia_esquema.dart`.
7. **Fuso horário.** O RDS e a EC2 vêm em UTC: o `data_hora` do histórico fica
   3 horas à frente, e um servidor na EC2 sem `TZ=America/Sao_Paulo` troca o
   dia depois das 21h.

## O que o joao precisa fazer

- **Ligar o backup automático do RDS** (console da AWS > RDS > o banco >
  Modificar > Backup: retenção de 7 dias ou mais) e a **proteção contra
  exclusão**. É o único backup que cobre o banco da folha também.
- Tirar um **snapshot manual** antes de rodar qualquer script no RDS.
- Depois de atualizar o programa: `dart run bin/testar_conexao.dart` e rodar
  os scripts que ele mandar (`dart run tool/aplicar_sql.dart banco/<arquivo>`).
- Se algo parar de funcionar, olhar `logs/erros.log`.

## Testes contra o MySQL

```
DB_HOST=127.0.0.1 DB_PORT=3306 DB_NAME=caderno_fazenda DB_USER=... \
DB_PASSWORD=... DB_SSL_ENABLED=false dart test -t mysql -j 1
```

Os testes de despesas e folha trocam a tabela inteira: só rodam com
`CADERNO_TESTE_PODE_APAGAR=sim`, e isso **nunca** no banco de verdade.
