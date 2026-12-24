-- ============================================================
-- banco/colheita.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para a
-- colheita do café: peso e valor do alqueire de cada talhão,
-- temporários, o que cada pessoa colheu, o que já foi pago e o
-- nome da fazenda que sai no recibo.
--
-- Precisa do banco/parametros.sql e do banco/servicos_campo.sql
-- rodados antes.
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Só acrescenta: a versão do site que já está no ar
-- continua funcionando até a nova ser publicada. Funciona com o
-- admin do RDS (sem SUPER, sem DEFINER, sem CREATE DATABASE /
-- DROP DATABASE / USE).
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/colheita.sql
-- ============================================================

SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- 1. PESSOA_EQUIPE: temporários, quando chegaram e saíram, e a
--    chave Pix em que recebem
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'vinculo'
               AND column_type LIKE '%temporario%'
        ),
        'SELECT 1',
        "ALTER TABLE pessoa_equipe MODIFY COLUMN vinculo ENUM('fixo', 'diarista', 'empreita', 'temporario') NOT NULL DEFAULT 'fixo'"
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'data_entrada'
        ),
        'SELECT 1',
        'ALTER TABLE pessoa_equipe ADD COLUMN data_entrada DATE NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'data_saida'
        ),
        'SELECT 1',
        'ALTER TABLE pessoa_equipe ADD COLUMN data_saida DATE NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'chave_pix'
        ),
        'SELECT 1',
        'ALTER TABLE pessoa_equipe ADD COLUMN chave_pix VARCHAR(77) NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 2. TALHAO_ALQUEIRE: quanto pesa e quanto vale 1 alqueire de
--    café de cada talhão, a partir de um dia. Mudar o valor no
--    meio da colheita não muda o que foi colhido antes.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS talhao_alqueire (
    id_talhao_alqueire INT           NOT NULL AUTO_INCREMENT,
    id_talhao          INT           NOT NULL,
    vale_desde         DATE          NOT NULL,
    peso_kg            DECIMAL(6,2)  NULL,
    valor              DECIMAL(10,2) NULL,

    CONSTRAINT pk_talhao_alqueire PRIMARY KEY (id_talhao_alqueire),
    CONSTRAINT uq_talhao_alqueire UNIQUE (id_talhao, vale_desde),
    CONSTRAINT fk_talhaoalqueire_talhao
        FOREIGN KEY (id_talhao) REFERENCES talhao (id_talhao)
        ON DELETE CASCADE,
    CONSTRAINT ck_talhaoalqueire_peso CHECK (peso_kg IS NULL OR peso_kg > 0),
    CONSTRAINT ck_talhaoalqueire_valor CHECK (valor IS NULL OR valor > 0),
    CONSTRAINT ck_talhaoalqueire_algum
        CHECK (peso_kg IS NOT NULL OR valor IS NOT NULL)
);

-- ------------------------------------------------------------
-- 3. PAGAMENTO_COLHEITA: o que cada pessoa recebeu. No acerto a
--    secretária escolhe os dias (servico_pessoa aponta para cá);
--    o adiantamento é descontado em um acerto depois.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pagamento_colheita (
    id_pagamento_colheita INT           NOT NULL AUTO_INCREMENT,
    id_pessoa_equipe      INT           NOT NULL,
    tipo                  ENUM('acerto', 'adiantamento') NOT NULL,
    data_pagamento        DATE          NOT NULL,
    alqueires             DECIMAL(12,2) NULL,
    valor_colheita        DECIMAL(12,2) NULL,
    desconto_adiantamento DECIMAL(12,2) NOT NULL DEFAULT 0,
    valor                 DECIMAL(12,2) NOT NULL,  -- o que saiu do bolso
    forma                 ENUM('Pix', 'Cheque', 'Dinheiro',
                               'Transferência') NULL,
    chave_pix             VARCHAR(77)   NULL,
    cheque_numero         VARCHAR(20)   NULL,
    cheque_banco          VARCHAR(60)   NULL,
    cheque_bom_para       DATE          NULL,
    criado_por            VARCHAR(80)   NULL,
    criado_em             DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    desfeito_por          VARCHAR(80)   NULL,
    desfeito_em           DATETIME      NULL,

    CONSTRAINT pk_pagamento_colheita PRIMARY KEY (id_pagamento_colheita),
    CONSTRAINT fk_pagcolheita_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe),
    CONSTRAINT ck_pagcolheita_acerto CHECK (
        tipo <> 'acerto' OR (
            alqueires IS NOT NULL AND alqueires > 0
            AND valor_colheita IS NOT NULL AND valor_colheita > 0
            AND desconto_adiantamento >= 0 AND valor >= 0
            AND valor = valor_colheita - desconto_adiantamento
        )
    ),
    CONSTRAINT ck_pagcolheita_adiantamento CHECK (
        tipo <> 'adiantamento' OR (
            alqueires IS NULL AND valor_colheita IS NULL
            AND desconto_adiantamento = 0 AND valor > 0
        )
    ),
    -- Sem forma só quando o adiantamento cobriu o acerto inteiro.
    CONSTRAINT ck_pagcolheita_forma CHECK (forma IS NOT NULL OR valor = 0),
    CONSTRAINT ck_pagcolheita_cheque CHECK (
        (forma IS NOT NULL AND forma = 'Cheque')
        OR (cheque_numero IS NULL AND cheque_banco IS NULL
            AND cheque_bom_para IS NULL)
    ),
    INDEX idx_pagcolheita_data (data_pagamento)
);

-- ------------------------------------------------------------
-- 4. LANCAMENTO_CAMPO_PESSOA: quilos da balança anotados no
--    celular (o alqueire sai da conta com o peso do talhão)
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'lancamento_campo_pessoa'
               AND column_name = 'peso_kg'
        ),
        'SELECT 1',
        'ALTER TABLE lancamento_campo_pessoa ADD COLUMN peso_kg DECIMAL(10,2) NULL, ADD CONSTRAINT ck_lcpessoa_peso CHECK (peso_kg IS NULL OR peso_kg > 0)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 5. SERVICO_PESSOA: os quilos da balança, o peso e o valor do
--    alqueire usados na conta, e o acerto em que foi pago
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'servico_pessoa'
               AND column_name = 'peso_kg'
        ),
        'SELECT 1',
        'ALTER TABLE servico_pessoa ADD COLUMN peso_kg DECIMAL(10,2) NULL, ADD CONSTRAINT ck_serpessoa_peso CHECK (peso_kg IS NULL OR peso_kg > 0)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'servico_pessoa'
               AND column_name = 'peso_alqueire_kg'
        ),
        'SELECT 1',
        'ALTER TABLE servico_pessoa ADD COLUMN peso_alqueire_kg DECIMAL(6,2) NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'servico_pessoa'
               AND column_name = 'valor_alqueire'
        ),
        'SELECT 1',
        'ALTER TABLE servico_pessoa ADD COLUMN valor_alqueire DECIMAL(10,2) NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'servico_pessoa'
               AND column_name = 'id_pagamento_colheita'
        ),
        'SELECT 1',
        'ALTER TABLE servico_pessoa ADD COLUMN id_pagamento_colheita INT NULL, ADD CONSTRAINT fk_serpessoa_pagamento FOREIGN KEY (id_pagamento_colheita) REFERENCES pagamento_colheita (id_pagamento_colheita)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 6. PARAMETROS_FAZENDA: o nome da fazenda, que sai no recibo
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'parametros_fazenda'
               AND column_name = 'nome_fazenda'
        ),
        'SELECT 1',
        'ALTER TABLE parametros_fazenda ADD COLUMN nome_fazenda VARCHAR(80) NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;
