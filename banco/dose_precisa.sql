-- ============================================================
-- banco/dose_precisa.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para
-- guardar a dose com seis casas em vez de três: em litros ou
-- quilos por hectare, passa de 1 mL (ou 1 g) para 0,001.
--
-- Não apaga nem muda nenhuma dose: 0,300 continua 0,3. Pode rodar
-- mais de uma vez. Funciona com o admin do RDS (sem SUPER). A
-- versão do programa que está no ar continua funcionando depois
-- deste script.
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/dose_precisa.sql
-- ============================================================

SET NAMES utf8mb4;

-- Só aumenta: se as duas colunas já tiverem seis casas ou mais, não mexe.
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'aplicacao_insumo'
               AND column_name IN ('dose_prevista', 'dose_realizada')
               AND numeric_scale < 6
        ),
        'ALTER TABLE aplicacao_insumo
            MODIFY COLUMN dose_prevista  DECIMAL(13,6) NOT NULL,
            MODIFY COLUMN dose_realizada DECIMAL(13,6) NULL',
        'SELECT 1'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;
