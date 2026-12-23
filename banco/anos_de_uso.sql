-- ============================================================
-- banco/anos_de_uso.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para o
-- painel lembrar de baixar uma cópia dos dados todo mês.
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Funciona com o admin do RDS (sem SUPER, sem
-- DEFINER, sem CREATE DATABASE / DROP DATABASE / USE).
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/anos_de_uso.sql
-- ============================================================

SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- COPIA_DADOS: cada cópia baixada em "Cópia dos dados". Guarda
-- só quando, quem e quantas linhas; o arquivo fica com quem baixou.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS copia_dados (
    id_copia   INT          NOT NULL AUTO_INCREMENT,
    feita_em   DATETIME     NOT NULL,
    feita_por  VARCHAR(100) NULL,
    linhas     INT          NOT NULL,

    CONSTRAINT pk_copia_dados PRIMARY KEY (id_copia),
    CONSTRAINT ck_copia_linhas CHECK (linhas >= 0)
);
