# Folha de pagamento (abas "Folha 2026" e "Folha 2025" dentro do Caderno)

Consulta da folha que vem da contabilidade: quanto pagar a cada funcionário no
fechamento, quando pagar, guias de INSS e FGTS, custo do mês e o histórico de cada pessoa.

> **Atenção: a folha tem salário dos funcionários (dado pessoal, LGPD).**
> - Nunca coloque CSV, planilha, holerite ou print da folha no repositório. O `.gitignore`
>   bloqueia `dados/`, `*folha*.csv` e `*holerite*`, mas confira antes de cada commit.
> - Testes e exemplos usam só pessoas e valores inventados
>   (`test/folha/arquivos/aba_exemplo.csv`).
> - Depois de trazer a folha, apague o CSV baixado da pasta Downloads.
> - No computador, o menu do terminal; online, a aba **Folha** do painel, só para o dono.

## Como abrir

- No computador: `dart run bin/caderno.dart` e a opção **14** ("Folha de pagamento").
- Online: aba **Folha** do painel, que só aparece para o administrador cujo nome está em
  `SYSTEMAGRO_DONO` no `.env` do servidor. Ela pede a senha dele de novo e fecha sozinha
  depois de 10 minutos parada, ao clicar em **Fechar a folha** ou ao sair. Tem tudo o que o
  menu tem (resumo do mês, quanto pagar a cada um, ano mês a mês, ano por funcionário,
  histórico, ocorrências, conferir erros e trazer o CSV, com conferência antes de gravar).
  Online, a folha só usa o banco `fazenda_folha`: sem `DB_FOLHA_USER` e
  `DB_FOLHA_PASSWORD` no servidor, a aba explica o que falta (nunca grava num arquivo do
  servidor). Nenhum valor nem nome da folha vai para os logs.
- O painel aberto no computador não mostra a folha.

## Onde a folha fica guardada

| Situação | Onde fica |
|---|---|
| Sem `--mysql` | `dados/folha/folha_de_pagamento.csv`, só neste computador (fora do git). |
| Com `--mysql` e o usuário da folha no `.env` | MySQL da AWS, no banco **separado** `fazenda_folha`, com o usuário próprio da folha. |
| Com `--mysql` sem o usuário da folha, ou banco fora do ar | O arquivo local, com um aviso no topo do menu. |

O Caderno **nunca** usa o usuário do aplicativo (`DB_USER`) para a folha. O banco
`fazenda_folha` fica fora do `caderno_fazenda` porque o usuário do aplicativo tem acesso a
`caderno_fazenda.*`.

### Preparar o banco da folha (uma vez)

1. Criar o banco e as tabelas, como administrador:
   `dart run tool/aplicar_sql.dart banco/folha.sql`
2. Criar o usuário da folha: `dart run tool/aplicar_sql.dart banco/folha_usuario.sql`.
   O script pede a senha nova no terminal (duas vezes, sem mostrar); ela não fica em
   arquivo nenhum. Use uma senha diferente da do usuário do aplicativo.
3. No `.env`: `DB_FOLHA_USER=folha_fazenda` e `DB_FOLHA_PASSWORD=<a senha>`
   (e `DB_FOLHA_NAME` se o banco tiver outro nome). Para a aba online, as mesmas duas
   linhas vão no `.env` do servidor, e o usuário da folha precisa poder entrar a partir da
   EC2 (o script usa `'%'`, e o grupo de segurança do RDS só deixa a EC2 chegar).
4. `dart run bin/caderno.dart --mysql`. O topo do menu da folha diz onde ela está.

### Salário no perfil da pessoa

O salário bruto e o líquido de quem é fixo, com o ganho por dia, são digitados no perfil da
pessoa, na tela **Equipe**, e ficam aqui, na tabela `folha_salario`. É uma anotação do dono:
não muda os lançamentos da planilha. Quem criou o banco antes de 30/12/2026 roda o
`banco/folha.sql` de novo, que só acrescenta a tabela. As regras estão em
[`docs/equipe/LEIA-ME.md`](../equipe/LEIA-ME.md).

## Trazer a folha da planilha

1. Na planilha, aba "Folha 2026": Arquivo > Fazer download > Valores separados por vírgula.
2. Menu da folha, opção **8**, e o caminho do arquivo.
3. O programa lê três das seis tabelas da aba: a 6 (lançamentos por funcionário e mês),
   a 5 (ocorrências) e, da 1, só as guias do mês (INSS total, FGTS, FGTS rescisório). As
   outras são resumos e o Caderno calcula de novo.
4. Os meses que vierem no arquivo substituem os mesmos meses que já estavam; os outros
   ficam. Dá para trazer a "Folha 2025" e a "Folha 2026", uma de cada vez.

## As opções do menu

1. **Resumo do mês**: bruto, adiantamentos, líquido, rescisões, **a pagar no fechamento**,
   prazo do salário (5º dia útil do mês seguinte, sábado conta), guias, INSS da empresa
   (guia - INSS descontado), vencimento de INSS e FGTS (dia 20, antes se cair no fim de
   semana) e custo total. Feriados não são descontados das datas.
2. **Quanto pagar a cada funcionário no fechamento** (líquido + rescisão).
3. **Adiantamentos já pagos no mês** (vale + adiantamento de férias).
4. **Resumo do ano, mês a mês**.
5. **Resumo do ano por funcionário**: total recebido, custo e faltas.
6. **Histórico de um funcionário**: procura por parte do nome.
7. **Ocorrências**: férias, afastamentos, licenças e demissões.
8. **Trazer a folha da planilha**.
9. **Conferir erros**: líquido diferente de bruto - descontos, funcionário repetido no
   mês, mês sem as guias.

As contas: "a pagar no fechamento" = líquido + rescisão; "total recebido" = adiantamentos
+ líquido + rescisão; custo do funcionário = bruto - afastamento pago pelo INSS + FGTS;
custo do mês = soma disso + FGTS rescisório + INSS da empresa.

## Arquivos

- `lib/folha/modelos_folha.dart`, `consultas_folha.dart`, `planilha_folha_csv.dart`
- `lib/folha/folha_repository.dart` (memória e arquivo) e `folha_repository_mysql.dart`
  (MySQL com o usuário da folha e a escolha de onde guardar)
- `lib/cli/menu_folha.dart`
- `banco/folha.sql`
- Testes em `test/folha/` e `test/cli/menu_folha_test.dart`
