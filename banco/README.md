# Banco de dados do Caderno de Campo (`banco/`)

Scripts SQL do banco `caderno_fazenda` (MySQL 8, hospedado no AWS RDS). Esta pasta reúne **tudo o que a equipe usou no banco**:
o modelo, a carga inicial, a auditoria por triggers, o povoamento de demonstração, os scripts de correção e os testes.

> **Leitura completa, com o porquê de cada script, os testes e as perguntas prováveis da banca:**
> [`docs/banco/porque_de_cada_script.md`](../docs/banco/porque_de_cada_script.md).
> O contrato entre o código Dart e o SQL (nomes, regras, o que ainda falta) está em
> [`RESERVADO_PARA_SQL.md`](RESERVADO_PARA_SQL.md).

## O que há aqui

```
banco/
├── systemagro.sql                    TODO o banco do SystemAgro em um arquivo só (sem nome de banco)
├── dados_da_fazenda_pi.sql           carga opcional dos cadastros do PI (para com PARE: se já houver área)
├── schema.sql                        as 11 tabelas (PI-012). COMEÇA COM DROP DATABASE: apaga o banco
├── triggers.sql                      14 triggers: auditoria + histórico imutável (PI-018)
├── alter_aplicacao_reaplicacao.sql   2 colunas em aplicacao: horas_ate_chuva e motivo_reaplicacao
├── parametros.sql                    parâmetros da fazenda (sobredose, chuva, fator de compra), uma linha só
├── servicos_campo.sql                serviços do café, equipe e produção por pessoa (idempotente, sem SUPER)
├── anos_de_uso.sql                   tabela copia_dados: quando foi baixada a última cópia dos dados (idempotente)
├── gastos.sql                        gastos: cada gasto numa linha, fixo com valor combinado, cheque, foto do recibo e extrato do banco (idempotente, não apaga nada)
├── colheita.sql                      colheita: peso e valor do alqueire, temporários, chave Pix, pagamentos e nome da fazenda (idempotente, só acrescenta)
├── balanca.sql                       arquivo da balança da colheita: cada arquivo, cada pesagem e quem é quem na balança (idempotente, só acrescenta; depois do colheita.sql)
├── contagem_equipamentos_fotos.sql   contagem do galpão, quanto cada equipamento fez na aplicação e fotos do celular (idempotente, só acrescenta)
├── calda_total.sql                   litros de calda ao todo em cada aplicação (idempotente, só acrescenta)
├── receita_celular.sql               receita de cada produto e total de calda na anotação do celular (idempotente, só acrescenta)
├── preco_insumo.sql                  preço por litro ou por quilo de cada produto, da aba Preço (idempotente, só acrescenta)
├── equipe_perfil.sql                 cadastro completo da equipe: sem sobrenome, fora do campo, observação, diária, só CLT, dias, faltas e atestados (idempotente, só acrescenta; depois do colheita.sql)
├── dose_precisa.sql                  dose da aplicação com seis casas: guarda até 0,001 mL ou 0,001 g por hectare (idempotente, não muda dose nenhuma)
├── roles.sql                         usuário do programa no RDS (systemagro_app); a senha é pedida no terminal
├── folha.sql                         banco separado da folha, com os salários do perfil (DB_FOLHA_NAME ou fazenda_folha; idempotente)
├── folha_usuario.sql                 usuário só da folha (folha_fazenda); a senha é pedida no terminal
├── seeds/                            carga inicial, para banco VAZIO (PI-017)
│   ├── 01_base_RECONSTRUIDO.sql      provisório (o 01_base.sql oficial ainda não chegou)
│   ├── 02_areas_operacoes.sql
│   ├── 03_compras.sql
│   └── opcionais/04_aplicacoes_drone_CONFERIR.sql   NÃO rodar no banco que o programa usa
├── recriar_do_zero/tudo_em_um.sql    schema + seeds 01 a 03 + triggers, de uma vez. APAGA o banco
├── povoamento/                       dados reais (mapas e planilha da auditoria) + fictícios, para a demonstração
│   ├── povoamento_caderno_de_campo.sql   versão 7: roda em banco que já tem dados e não duplica
│   ├── corrigir_ids.sql              renumera as aplicações (1, 2, 3…) e acerta os contadores
│   ├── desfazer_dados_ficticios.sql  apaga só o que é fictício
│   ├── apagar_so_os_exemplos.sql     apaga só os 10 exemplos de apresentação ([DEMO #nn])
│   ├── LEIA-ME.txt                   passo a passo original do povoamento
│   └── historico/povoamento_v6_executado_no_rds.sql   o que foi executado no RDS (não rodar de novo)
├── testes/
│   ├── conferencia.sql               8 consultas de só leitura (logo depois do tudo_em_um)
│   ├── auditoria.sql                 prova dos triggers (termina em ROLLBACK)
│   └── usuario_app_LOCAL.sql         modelo do usuário da aplicação, só para teste local
└── validacao/
    ├── validar_cadeia.sh             roda tudo num MySQL local descartável e confere 87 resultados
    ├── LEIAME_VALIDACAO.md           o que foi provado, o que não, e como repetir
    └── resultado_2026-11-10.txt      87 de 87 conferências OK (MySQL 8.0.46)
```

O programa em Dart que usa o banco está em `lib/repositories/mysql/`, e `tool/aplicar_sql.dart` aplica um arquivo `.sql` no RDS
pelo terminal (usado para os triggers).

## Qual script rodar

| Situação | O que rodar, nesta ordem | Cuidado |
|---|---|---|
| **A. Banco novo no seu computador** (MySQL 8.0.16 ou mais novo) | `recriar_do_zero/tudo_em_um.sql` → `testes/conferencia.sql` → `alter_aplicacao_reaplicacao.sql` → (opcional) `povoamento/povoamento_caderno_de_campo.sql` | `tudo_em_um.sql` **apaga** o banco `caderno_fazenda`. No Workbench, abrir o arquivo e clicar no raio **sem selecionar nenhuma linha**. |
| **B. O banco que já está no ar (RDS da equipe)** | **Nunca** `schema.sql` nem `tudo_em_um.sql`. Para carregar dados: `povoamento/povoamento_caderno_de_campo.sql`. Se as aplicações estiverem com números pulados: `povoamento/corrigir_ids.sql` (usuário do DBA). Triggers: `dart run tool/aplicar_sql.dart banco/triggers.sql` | Qualquer arquivo com `DROP DATABASE` apaga os dados da equipe. |
| **D. Atualizar o RDS para o SystemAgro** (notas, despesas, celular, serviços, cópia dos dados, colheita, contagem do galpão, perfil da equipe) | `dart run bin/testar_conexao.dart` diz o que falta. Num banco do PI: `notas_fiscais.sql` → `despesas.sql` → `lancamentos_campo.sql` → `parametros.sql` → `servicos_campo.sql` → `anos_de_uso.sql` → `gastos.sql` → `colheita.sql` → `dose_precisa.sql` → `balanca.sql` → `contagem_equipamentos_fotos.sql` → `calda_total.sql` → `receita_celular.sql` → `preco_insumo.sql` → `equipe_perfil.sql` (cada um com `dart run tool/aplicar_sql.dart banco/<arquivo>`). Folha e salários, se for usar: `folha.sql` (quem já usa a folha roda de novo, por causa da tabela dos salários). Passo a passo em [`docs/deploy/LEIA-ME.md`](../docs/deploy/LEIA-ME.md). | Snapshot do RDS antes. Todos podem rodar de novo sem estragar nada; `lancamentos_campo_atualizar.sql` só para quem rodou a versão antiga do celular. |
| **E. Banco novo no RDS** (acabou de criar, vazio) | Grupo de parâmetros com `log_bin_trust_function_creators = 1` e nome do banco inicial `systemagro` na criação. Depois, com `dart run tool/aplicar_sql.dart`: `systemagro.sql` → (opcional) `dados_da_fazenda_pi.sql` → `roles.sql` → (folha) `folha.sql` → `folha_usuario.sql` → `dart run bin/testar_conexao.dart`. Passo a passo em [`docs/deploy/LEIA-ME.md`](../docs/deploy/LEIA-ME.md). | Sem o parâmetro, os triggers param no erro 1419 (backup ligado = log binário, e o `admin` do RDS não tem `SUPER`). |
| **F. Voltar uma cópia dos dados** (o `.zip` do painel) num banco novo e vazio | `dart run tool/aplicar_sql.dart banco/systemagro.sql` → `dart run tool/voltar_copia.dart caminho/do/arquivo.zip` → senha e PINs de novo com `dart run bin/campo.dart --mysql --usuarios`. | Recusa banco que já tem dado da fazenda. A folha não está na cópia: traga pela planilha. |
| **C. Ensaio e apresentação** | ensaiar no terminal → `povoamento/apagar_so_os_exemplos.sql` → `povoamento/corrigir_ids.sql` (antes de apresentar, para a numeração não pular) → apresentar → `povoamento/desfazer_dados_ficticios.sql` | O número de uma linha apagada não volta sozinho. |

**Regra de ouro:** só `povoamento/` e `alter_aplicacao_reaplicacao.sql` foram escritos para rodar **num banco que já tem dados**.
`schema.sql`, `recriar_do_zero/` e `seeds/` são para banco **vazio**.

## Avisos

- **Senhas nunca vão para o Git, para o chat nem para um arquivo `.sql`.** Os scripts de teste geram a senha ao acaso; o
  `aplicar_sql.dart` pede a senha do administrador no terminal, e também a de usuário novo (o marcador
  `'<SENHA_...>'` de `roles.sql` e `folha_usuario.sql`); o programa lê `DB_*` do ambiente. Veja `.env.example`.
- O usuário do programa (`systemagro_app`; no banco antigo do PI, `agrogestor_app`) só tem `SELECT`, `INSERT`, `UPDATE` e `DELETE`. Criar tabela, alterar estrutura e
  trigger é com o **administrador** (o DBA).
- **"PARE" não é bug.** O povoamento e o `corrigir_ids` terminam com o erro 1064 e a mensagem `PARE: …` quando acham algo fora do
  esperado, **antes de gravar qualquer coisa**.
- **Depois do povoamento o banco tem 12 tabelas**: ele cria a tabela de controle `registro_dados_ficticios` (não faz parte do
  `schema.sql`), que guarda quais registros são fictícios.
- Os dados fictícios são **sintéticos e declarados** (decisão D4): servem para demonstrar o sistema, não são recomendação
  agronômica nem medição.

## O que foi verificado e o que não foi

Toda a cadeia (schema → seeds → triggers → `ALTER` → povoamento → correção → desfazer) foi executada em **MySQL 8.0.46** local
e descartável, com **87 conferências automáticas, todas OK**. Não foram verificados: a execução no **MySQL 8.4 do RDS**, o
código Dart (não compilado nessa validação), concorrência e volume. A lista completa está na seção 7 do documento
`docs/banco/porque_de_cada_script.md`.

## O que ainda falta

- Decisão `ON DELETE CASCADE` × `RESTRICT` (PI-012 e PI-018 pedem `RESTRICT`) e inclusão das colunas de reaplicação nos
  triggers de `aplicacao`: seção 9 do documento, com a correção testada.
- `01_base.sql` oficial (o do `seeds/` é reconstruído e traz o tipo provisório `'Insumo'`).
- DER e arquivo do Workbench em `docs/modelagem/`.
- Cinco arquivos auxiliares do povoamento citados em `povoamento/LEIA-ME.txt` (`exemplos_apresentacao.sql`,
  `diagnostico_banco.sql`, `auditoria_dados_reais.sql`, `criar_tabela_controle.sql` e `exemplos_para_o_terminal.txt`) ficam no
  pacote `povoamento_caderno_de_campo.zip` que o grupo recebeu; não estão neste repositório.
