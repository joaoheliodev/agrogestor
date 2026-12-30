-- ============================================================
-- banco/preco_insumo.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para
-- guardar o preço por litro ou por quilo de cada produto, da aba
-- Preço do painel.
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Só acrescenta uma tabela, que nenhuma outra usa: a
-- versão do site que já está no ar continua funcionando. Funciona
-- com o admin do RDS (sem SUPER, sem DEFINER, sem CREATE DATABASE /
-- DROP DATABASE / USE).
--
-- A aba é temporária. Para tirar: publique a versão sem ela e, com o
-- admin do banco, rode DROP TABLE preco_insumo; nada mais muda.
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/preco_insumo.sql
-- ============================================================

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS preco_insumo (
    id_insumo      INT             NOT NULL,
    medida         ENUM('L', 'kg') NOT NULL,
    preco          DECIMAL(12,4)   NOT NULL,
    atualizado_em  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                   ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_preco_insumo PRIMARY KEY (id_insumo, medida),
    CONSTRAINT fk_preco_insumo
        FOREIGN KEY (id_insumo) REFERENCES insumo (id_insumo)
        ON DELETE CASCADE,
    CONSTRAINT ck_preco_insumo CHECK (preco > 0)
);
