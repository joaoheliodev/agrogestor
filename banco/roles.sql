-- ============================================================
-- banco/roles.sql   (PI-014)
-- Usuário do programa no RDS: agrogestor_app.
--
-- Rode como administrador do RDS, depois das tabelas:
--   dart run tool/aplicar_sql.dart banco/roles.sql
--
-- A senha NÃO fica neste arquivo. O aplicar_sql vê o marcador
-- <SENHA_DO_AGROGESTOR_APP>, pede a senha no terminal (duas vezes,
-- sem mostrar) e só troca na hora de mandar ao banco. Depois, ponha a
-- mesma senha no .env do servidor:
--   DB_USER=agrogestor_app
--   DB_PASSWORD=<a senha que você digitou>
--
-- O programa só lê e grava linhas (SELECT, INSERT, UPDATE, DELETE):
-- sem CREATE, ALTER, DROP nem TRIGGER, porque a auditoria por triggers
-- depende de o programa não conseguir mexer neles. Só entra com TLS
-- (REQUIRE SSL) e não enxerga a folha (banco fazenda_folha).
--
-- Pode rodar de novo: cria o usuário se faltar e põe a senha digitada.
-- Rodar de novo, então, TROCA a senha: mude no .env e reinicie o
-- serviço (sudo systemctl restart systemagro).
-- ============================================================

CREATE USER IF NOT EXISTS 'agrogestor_app'@'%'
    IDENTIFIED BY '<SENHA_DO_AGROGESTOR_APP>' REQUIRE SSL;

ALTER USER 'agrogestor_app'@'%'
    IDENTIFIED BY '<SENHA_DO_AGROGESTOR_APP>' REQUIRE SSL;

GRANT SELECT, INSERT, UPDATE, DELETE ON caderno_fazenda.* TO 'agrogestor_app'@'%';

-- Conferir (no Workbench ou no mysql, como admin):
--   SHOW GRANTS FOR 'agrogestor_app'@'%';
-- Tem que aparecer só USAGE ON *.* e as quatro permissões em caderno_fazenda.*.
