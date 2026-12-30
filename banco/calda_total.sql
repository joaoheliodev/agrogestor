-- ============================================================
-- banco/calda_total.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para
-- guardar, em cada aplicação, quantos litros de calda foram ao
-- todo, água mais produto.
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Só acrescenta: as aplicações que já existem ficam
-- com o total vazio, e a versão do site que já está no ar continua
-- funcionando até a nova ser publicada. Funciona com o admin do
-- RDS (sem SUPER, sem DEFINER, sem CREATE DATABASE / DROP
-- DATABASE / USE).
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/calda_total.sql
-- ============================================================

SET NAMES utf8mb4;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'aplicacao'
               AND column_name = 'calda_total_l'
        ),
        'SELECT 1',
        'ALTER TABLE aplicacao ADD COLUMN calda_total_l DECIMAL(12,2) NULL, ADD CONSTRAINT chk_aplicacao_calda_total CHECK (calda_total_l IS NULL OR calda_total_l > 0)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;
