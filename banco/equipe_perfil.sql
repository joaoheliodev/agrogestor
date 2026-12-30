-- ============================================================
-- banco/equipe_perfil.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para o
-- cadastro completo da equipe: sem sobrenome, fora do campo,
-- observação, preço da diária, quem recebe só CLT, os dias que
-- cada um foi ou faltou e os atestados.
--
-- Precisa do banco/servicos_campo.sql e do banco/colheita.sql
-- rodados antes. O salário não fica aqui: é no banco da folha
-- (banco/folha.sql).
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Só acrescenta: a versão do site que já está no ar
-- continua funcionando até a nova ser publicada, e quem já está
-- cadastrado continua valendo. Funciona com o admin do RDS (sem
-- SUPER, sem DEFINER, sem CREATE DATABASE / DROP DATABASE / USE).
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/equipe_perfil.sql
-- ============================================================

SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- 1. PESSOA_EQUIPE: o que falta no cadastro
-- ------------------------------------------------------------

-- Cadastrada de propósito só com o primeiro nome ou o apelido.
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'sem_sobrenome'
        ),
        'SELECT 1',
        'ALTER TABLE pessoa_equipe ADD COLUMN sem_sobrenome TINYINT(1) NOT NULL DEFAULT 0'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Quem não trabalha no campo não aparece na lista do celular.
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'do_campo'
        ),
        'SELECT 1',
        'ALTER TABLE pessoa_equipe ADD COLUMN do_campo TINYINT(1) NOT NULL DEFAULT 1'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'observacao'
        ),
        'SELECT 1',
        'ALTER TABLE pessoa_equipe ADD COLUMN observacao VARCHAR(500) NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Só de quem é diarista.
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'valor_diaria'
        ),
        'SELECT 1',
        'ALTER TABLE pessoa_equipe ADD COLUMN valor_diaria DECIMAL(10,2) NULL, ADD CONSTRAINT ck_pessoa_diaria CHECK (valor_diaria IS NULL OR valor_diaria > 0)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Fixo que recebe só o salário: sem ganho por dia nem por alqueire. O
-- que ele colhe entra em servico_pessoa com o valor do alqueire em 0.
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pessoa_equipe'
               AND column_name = 'so_clt'
        ),
        'SELECT 1',
        'ALTER TABLE pessoa_equipe ADD COLUMN so_clt TINYINT(1) NOT NULL DEFAULT 0'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 2. PRESENCA: o que foi marcado à mão. Quem está num serviço do
--    dia já conta como quem foi, sem precisar de linha aqui.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS presenca (
    id_pessoa_equipe INT                   NOT NULL,
    dia              DATE                  NOT NULL,
    situacao         ENUM('foi', 'faltou') NOT NULL,
    anotado_por      VARCHAR(80)           NOT NULL,
    anotado_em       DATETIME              NOT NULL,

    CONSTRAINT pk_presenca PRIMARY KEY (id_pessoa_equipe, dia),
    CONSTRAINT fk_presenca_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe),
    INDEX idx_presenca_dia (dia)
);

-- ------------------------------------------------------------
-- 3. ATESTADO: os dias que o atestado médico cobre, e o papel dele
--    (foto ou PDF), se mandaram
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS atestado (
    id_atestado      INT          NOT NULL AUTO_INCREMENT,
    id_pessoa_equipe INT          NOT NULL,
    de               DATE         NOT NULL,
    ate              DATE         NOT NULL,
    observacao       VARCHAR(255) NULL,
    -- image/jpeg, application/pdf... Vazio quando não mandaram o papel.
    papel_tipo       VARCHAR(40)  NULL,
    anotado_por      VARCHAR(80)  NOT NULL,
    anotado_em       DATETIME     NOT NULL,

    CONSTRAINT pk_atestado PRIMARY KEY (id_atestado),
    CONSTRAINT fk_atestado_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe),
    CONSTRAINT ck_atestado_periodo CHECK (ate >= de),
    INDEX idx_atestado_periodo (de, ate)
);

-- O papel fica à parte, para as listas não carregarem as fotos e a
-- Cópia dos dados não levar.
CREATE TABLE IF NOT EXISTS atestado_conteudo (
    id_atestado INT        NOT NULL,
    conteudo    MEDIUMBLOB NOT NULL,

    CONSTRAINT pk_atestado_conteudo PRIMARY KEY (id_atestado),
    CONSTRAINT fk_atestadoconteudo_atestado
        FOREIGN KEY (id_atestado) REFERENCES atestado (id_atestado)
        ON DELETE CASCADE
);
