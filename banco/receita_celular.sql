-- ============================================================
-- banco/receita_celular.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para
-- guardar, na anotação do celular, o total de calda e a receita
-- de cada produto (ex.: 5 L a cada 1.000 L de calda).
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Só acrescenta: as anotações que já existem ficam
-- com esses campos vazios, e a versão do site que já está no ar
-- continua funcionando até a nova ser publicada. Funciona com o
-- admin do RDS (sem SUPER, sem DEFINER, sem CREATE DATABASE / DROP
-- DATABASE / USE). Rode depois do lancamentos_campo.sql.
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/receita_celular.sql
-- ============================================================

SET NAMES utf8mb4;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'lancamento_campo'
               AND column_name = 'calda_total_l'
        ),
        'SELECT 1',
        'ALTER TABLE lancamento_campo ADD COLUMN calda_total_l DECIMAL(12,2) NULL AFTER tanques, ADD CONSTRAINT ck_lancamento_calda CHECK (calda_total_l IS NULL OR calda_total_l > 0)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'lancamento_campo_item'
               AND column_name = 'receita'
        ),
        'SELECT 1',
        'ALTER TABLE lancamento_campo_item ADD COLUMN receita DECIMAL(10,3) NULL, ADD COLUMN receita_medida ENUM(''L/1000L'', ''mL/1000L'', ''kg/1000L'', ''g/1000L'', ''L/100L'', ''mL/100L'', ''kg/100L'', ''g/100L'') NULL, ADD CONSTRAINT ck_lcitem_receita CHECK ((receita IS NULL AND receita_medida IS NULL) OR (receita > 0 AND receita_medida IS NOT NULL))'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;
