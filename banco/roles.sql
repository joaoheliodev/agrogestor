-- ============================================================
-- banco/roles.sql   (PI-014)
-- Usuário do programa no RDS: systemagro_app.
--
-- Rode como administrador do RDS, depois das tabelas:
--   dart run tool/aplicar_sql.dart banco/roles.sql
--
-- A senha NÃO fica neste arquivo. O aplicar_sql vê o marcador
-- <SENHA_DO_SYSTEMAGRO_APP>, pede a senha no terminal (duas vezes,
-- sem mostrar) e só troca na hora de mandar ao banco. O marcador
-- <NOME_DO_BANCO> vira o DB_NAME do .env. Depois, ponha a mesma senha
-- no .env do servidor:
--   DB_USER=systemagro_app
--   DB_PASSWORD=<a senha que você digitou>
--
-- O programa só lê e grava linhas (SELECT, INSERT, UPDATE, DELETE):
-- sem CREATE, ALTER, DROP nem TRIGGER, porque a auditoria por triggers
-- depende de o programa não conseguir mexer neles. Só entra com TLS
-- (REQUIRE SSL) e não enxerga a folha.
--
-- Pode rodar de novo: cria o usuário se faltar e põe a senha digitada.
-- Rodar de novo, então, TROCA a senha: mude no .env e reinicie o
-- serviço (sudo systemctl restart systemagro).
-- ============================================================

CREATE USER IF NOT EXISTS 'systemagro_app'@'%'
    IDENTIFIED BY '<SENHA_DO_SYSTEMAGRO_APP>' REQUIRE SSL;

ALTER USER 'systemagro_app'@'%'
    IDENTIFIED BY '<SENHA_DO_SYSTEMAGRO_APP>' REQUIRE SSL;

GRANT SELECT, INSERT, UPDATE, DELETE ON `<NOME_DO_BANCO>`.* TO 'systemagro_app'@'%';

-- Conferir (no Workbench ou no mysql, como admin):
--   SHOW GRANTS FOR 'systemagro_app'@'%';
-- Tem que aparecer só USAGE ON *.* e as quatro permissões no seu banco.
