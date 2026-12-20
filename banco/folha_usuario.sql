-- ============================================================
-- banco/folha_usuario.sql
-- Usuário só da folha de pagamento: folha_fazenda.
--
-- Rode como administrador do RDS, depois do banco/folha.sql:
--   dart run tool/aplicar_sql.dart banco/folha_usuario.sql
--
-- A senha NÃO fica neste arquivo: o aplicar_sql pede no terminal a senha
-- do marcador <SENHA_DA_FOLHA_FAZENDA>. Use uma senha diferente da do
-- agrogestor_app. Depois, no .env do servidor:
--   DB_FOLHA_USER=folha_fazenda
--   DB_FOLHA_PASSWORD=<a senha que você digitou>
-- (e DB_FOLHA_NAME, só se o banco da folha não for fazenda_folha).
--
-- Salário é dado pessoal (LGPD): este usuário só enxerga fazenda_folha,
-- e o agrogestor_app não enxerga a folha.
--
-- Pode rodar de novo: rodar de novo TROCA a senha (mude no .env e
-- reinicie o serviço).
-- ============================================================

CREATE USER IF NOT EXISTS 'folha_fazenda'@'%'
    IDENTIFIED BY '<SENHA_DA_FOLHA_FAZENDA>' REQUIRE SSL;

ALTER USER 'folha_fazenda'@'%'
    IDENTIFIED BY '<SENHA_DA_FOLHA_FAZENDA>' REQUIRE SSL;

GRANT SELECT, INSERT, UPDATE, DELETE ON fazenda_folha.* TO 'folha_fazenda'@'%';

-- Conferir que o usuário do aplicativo NÃO enxerga a folha (não pode
-- aparecer fazenda_folha nem *.* com permissão na lista):
--   SHOW GRANTS FOR 'agrogestor_app'@'%';
