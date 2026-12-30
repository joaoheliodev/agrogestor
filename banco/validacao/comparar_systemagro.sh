#!/usr/bin/env bash
# Compara a estrutura criada pela cadeia antiga (banco A: caderno_fazenda)
# com a criada só por banco/systemagro.sql (banco B: systemagro), usando
# MySQL 8.4 descartável em Docker e um administrador SEM SUPER (como no RDS,
# com log_bin_trust_function_creators = 1).
#
# Prova:
#   1. Colunas, índices, FKs (com ON DELETE), CHECK e triggers (com corpo)
#      são idênticos entre A e B. A ordem das colunas não conta: o programa
#      grava e lê pelo nome.
#   2. Rodar banco/systemagro.sql uma segunda vez em B não dá erro nem duplica.
#   3. banco/dados_da_fazenda_pi.sql carrega exatamente as mesmas contagens de A
#      e, se rodado de novo, para com "PARE:" sem gravar nada.
#   4. roles.sql, folha.sql e folha_usuario.sql criam os usuários com GRANT
#      restrito e isolam a folha do systemagro_app.
set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
CONTAINER="systemagro-cmp-$$"
ROOT_PWD="root_descartavel_2026"
ADMIN_PWD="admin_sem_super_2026"
APP_PWD="app_teste_segura_2026"
FOLHA_PWD="folha_teste_segura_2026"
PORTA="${CMP_MYSQL_PORTA:-13308}"
TMP_DIR="$(mktemp -d)"

limpar() {
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
  rm -rf "$TMP_DIR"
}
trap limpar EXIT

echo "1. Subindo MySQL 8.4 descartável (log_bin_trust_function_creators=1)..."
docker run -d --name "$CONTAINER" \
  -e MYSQL_ROOT_PASSWORD="$ROOT_PWD" \
  -p "127.0.0.1:${PORTA}:3306" \
  mysql:8.4 \
  --log-bin-trust-function-creators=1 \
  --default-time-zone=-03:00 >/dev/null

for _ in $(seq 1 60); do
  if docker exec "$CONTAINER" env MYSQL_PWD="$ROOT_PWD" mysqladmin ping -h 127.0.0.1 -uroot --silent >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

mysql_root() {
  docker exec -i "$CONTAINER" env MYSQL_PWD="$ROOT_PWD" mysql -uroot --default-character-set=utf8mb4 "$@"
}

# Cria banco B vazio e usuário admin SEM SUPER (parecido com o admin do RDS)
mysql_root <<EOF
CREATE DATABASE systemagro CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
CREATE USER 'admin_rds'@'%' IDENTIFIED BY '${ADMIN_PWD}';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, DROP, REFERENCES, INDEX, ALTER,
      CREATE TEMPORARY TABLES, LOCK TABLES, EXECUTE, CREATE VIEW, SHOW VIEW,
      CREATE ROUTINE, ALTER ROUTINE, EVENT, TRIGGER, CREATE USER, RELOAD
   ON *.* TO 'admin_rds'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
EOF

mysql_admin() {
  docker exec -i "$CONTAINER" env MYSQL_PWD="$ADMIN_PWD" mysql -uadmin_rds --default-character-set=utf8mb4 "$@"
}

echo "2. Montando banco A (cadeia antiga: caderno_fazenda)..."
mysql_root < "$RAIZ/banco/recriar_do_zero/tudo_em_um.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/alter_aplicacao_reaplicacao.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/notas_fiscais.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/despesas.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/lancamentos_campo.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/parametros.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/servicos_campo.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/anos_de_uso.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/gastos.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/colheita.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/dose_precisa.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/balanca.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/contagem_equipamentos_fotos.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/calda_total.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/receita_celular.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/preco_insumo.sql"
mysql_root caderno_fazenda < "$RAIZ/banco/equipe_perfil.sql"

echo "3. Montando banco B (só banco/systemagro.sql, como admin SEM SUPER)..."
mysql_admin systemagro < "$RAIZ/banco/systemagro.sql"

dump_estrutura() {
  local banco="$1"
  local destino="$2"
  {
    echo "--- COLUNAS ---"
    mysql_root -N -B -e "
      SELECT TABLE_NAME, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE,
             COALESCE(COLUMN_DEFAULT, '<NULL>'), EXTRA,
             COALESCE(CHARACTER_SET_NAME, ''), COALESCE(COLLATION_NAME, '')
        FROM information_schema.COLUMNS
       WHERE TABLE_SCHEMA = '${banco}'
       ORDER BY TABLE_NAME, COLUMN_NAME;"
    echo "--- INDICES ---"
    mysql_root -N -B -e "
      SELECT TABLE_NAME, INDEX_NAME, NON_UNIQUE, SEQ_IN_INDEX, COLUMN_NAME, INDEX_TYPE
        FROM information_schema.STATISTICS
       WHERE TABLE_SCHEMA = '${banco}'
       ORDER BY TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX;"
    echo "--- FKS ---"
    mysql_root -N -B -e "
      SELECT k.TABLE_NAME, k.CONSTRAINT_NAME, k.COLUMN_NAME,
             k.REFERENCED_TABLE_NAME, k.REFERENCED_COLUMN_NAME, r.DELETE_RULE, r.UPDATE_RULE
        FROM information_schema.KEY_COLUMN_USAGE k
        JOIN information_schema.REFERENTIAL_CONSTRAINTS r
          ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA
         AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME
       WHERE k.TABLE_SCHEMA = '${banco}'
         AND k.REFERENCED_TABLE_NAME IS NOT NULL
       ORDER BY k.TABLE_NAME, k.CONSTRAINT_NAME, k.ORDINAL_POSITION;"
    echo "--- CHECKS ---"
    mysql_root -N -B -e "
      SELECT tc.TABLE_NAME, tc.CONSTRAINT_NAME, cc.CHECK_CLAUSE
        FROM information_schema.TABLE_CONSTRAINTS tc
        JOIN information_schema.CHECK_CONSTRAINTS cc
          ON cc.CONSTRAINT_SCHEMA = tc.CONSTRAINT_SCHEMA
         AND cc.CONSTRAINT_NAME = tc.CONSTRAINT_NAME
       WHERE tc.TABLE_SCHEMA = '${banco}'
         AND tc.CONSTRAINT_TYPE = 'CHECK'
       ORDER BY tc.TABLE_NAME, tc.CONSTRAINT_NAME;"
    echo "--- TRIGGERS ---"
    mysql_root -N -B -e "
      SELECT TRIGGER_NAME, EVENT_MANIPULATION, EVENT_OBJECT_TABLE,
             ACTION_TIMING, ACTION_STATEMENT
        FROM information_schema.TRIGGERS
       WHERE TRIGGER_SCHEMA = '${banco}'
       ORDER BY TRIGGER_NAME;"
  } > "$destino"
}

echo "4. Comparando information_schema entre caderno_fazenda (A) e systemagro (B)..."
dump_estrutura caderno_fazenda "$TMP_DIR/a.txt"
dump_estrutura systemagro "$TMP_DIR/b.txt"
if ! diff -u "$TMP_DIR/a.txt" "$TMP_DIR/b.txt"; then
  echo "FALHOU: estrutura diferente entre A e B!"
  exit 1
fi
echo "OK: estrutura (colunas, índices, FKs, CHECKs e triggers) 100% IDÊNTICA."

echo "5. Rodando banco/systemagro.sql pela segunda vez em B (idempotência)..."
mysql_admin systemagro < "$RAIZ/banco/systemagro.sql"
dump_estrutura systemagro "$TMP_DIR/b2.txt"
if ! diff -u "$TMP_DIR/b.txt" "$TMP_DIR/b2.txt"; then
  echo "FALHOU: a 2ª execução mudou a estrutura!"
  exit 1
fi
for t in operacao servico; do
  ca="$(mysql_root -N -e "SELECT COUNT(*) FROM caderno_fazenda.${t};")"
  cb="$(mysql_root -N -e "SELECT COUNT(*) FROM systemagro.${t};")"
  echo "  ${t}: A=${ca}, B=${cb}"
  test "$ca" -eq "$cb"
done
echo "OK: 2ª execução passou, sem mudar a estrutura nem repetir linha."

echo "6. Rodando banco/dados_da_fazenda_pi.sql em B e comparando contagens com A..."
mysql_admin systemagro < "$RAIZ/banco/dados_da_fazenda_pi.sql"
for t in area talhao aplicador insumo compra item_compra; do
  ca="$(mysql_root -N -e "SELECT COUNT(*) FROM caderno_fazenda.${t};")"
  cb="$(mysql_root -N -e "SELECT COUNT(*) FROM systemagro.${t};")"
  echo "  ${t}: A=${ca}, B=${cb}"
  test "$ca" -eq "$cb"
done
HIST_B="$(mysql_root -N -e "SELECT COUNT(*) FROM systemagro.historico_alteracoes;")"
echo "  historico_alteracoes em B (auditoria dos 43 insumos): ${HIST_B}"
test "$HIST_B" -eq 43

echo "7. Conferindo que rodar dados_da_fazenda_pi.sql de novo para com PARE:..."
SAIDA_PARE="$(mysql_admin systemagro < "$RAIZ/banco/dados_da_fazenda_pi.sql" 2>&1 || true)"
if ! echo "$SAIDA_PARE" | grep -q "PARE:"; then
  echo "FALHOU: 2ª execução não parou com PARE:! Saída: $SAIDA_PARE"
  exit 1
fi
echo "OK: 2ª execução parou com PARE:."

echo "8. Testando roles.sql, folha.sql e folha_usuario.sql (isolamento de privilégios)..."
sed -e "s/<NOME_DO_BANCO>/systemagro/g" -e "s/<SENHA_DO_SYSTEMAGRO_APP>/${APP_PWD}/g" \
  "$RAIZ/banco/roles.sql" | mysql_admin systemagro
sed -e "s/<NOME_DO_BANCO_DA_FOLHA>/systemagro_folha/g" \
  "$RAIZ/banco/folha.sql" | mysql_admin systemagro
sed -e "s/<NOME_DO_BANCO_DA_FOLHA>/systemagro_folha/g" -e "s/<SENHA_DA_FOLHA_FAZENDA>/${FOLHA_PWD}/g" \
  "$RAIZ/banco/folha_usuario.sql" | mysql_admin systemagro

GRANTS_APP="$(mysql_root -N -e "SHOW GRANTS FOR 'systemagro_app'@'%';")"
GRANTS_FOLHA="$(mysql_root -N -e "SHOW GRANTS FOR 'folha_fazenda'@'%';")"
echo "  GRANTS systemagro_app:"
echo "$GRANTS_APP" | sed 's/^/    /'
echo "  GRANTS folha_fazenda:"
echo "$GRANTS_FOLHA" | sed 's/^/    /'
echo "$GRANTS_APP" | grep -q '`systemagro`\.\*'
! echo "$GRANTS_APP" | grep -q 'systemagro_folha'
echo "$GRANTS_FOLHA" | grep -q '`systemagro_folha`\.\*'

echo "TUDO OK: comparação A vs B, idempotência, dados_da_fazenda_pi e usuários validados."
