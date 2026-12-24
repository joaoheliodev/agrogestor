-- ============================================================
-- banco/servicos_campo.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para os
-- serviços do café com equipe e produção por pessoa opcional.
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Funciona com o admin do RDS (sem SUPER, sem
-- DEFINER, sem CREATE DATABASE / DROP DATABASE / USE).
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/servicos_campo.sql
-- ============================================================

SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- 1. OPERACAO: perfil do serviço
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'operacao'
               AND column_name = 'categoria'
        ),
        'SELECT 1',
        "ALTER TABLE operacao ADD COLUMN categoria VARCHAR(40) NOT NULL DEFAULT 'Aplicação'"
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'operacao'
               AND column_name = 'usa_insumo'
        ),
        'SELECT 1',
        'ALTER TABLE operacao ADD COLUMN usa_insumo TINYINT(1) NOT NULL DEFAULT 1'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'operacao'
               AND column_name = 'equipamento'
        ),
        'SELECT 1',
        "ALTER TABLE operacao ADD COLUMN equipamento ENUM('obrigatorio','opcional','nao') NOT NULL DEFAULT 'obrigatorio'"
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'operacao'
               AND column_name = 'unidade_producao'
        ),
        'SELECT 1',
        'ALTER TABLE operacao ADD COLUMN unidade_producao VARCHAR(20) NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'operacao'
               AND column_name = 'ativo'
        ),
        'SELECT 1',
        'ALTER TABLE operacao ADD COLUMN ativo TINYINT(1) NOT NULL DEFAULT 1'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 2. TALHAO: quantidade de plantas (opcional)
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'talhao'
               AND column_name = 'plantas'
        ),
        'SELECT 1',
        'ALTER TABLE talhao ADD COLUMN plantas INT NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.table_constraints
             WHERE constraint_schema = DATABASE()
               AND table_name = 'talhao'
               AND constraint_name = 'ck_talhao_plantas'
        ),
        'SELECT 1',
        'ALTER TABLE talhao ADD CONSTRAINT ck_talhao_plantas CHECK (plantas IS NULL OR plantas > 0)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 3. LANCAMENTO_CAMPO: medida de produção do "Outro serviço"
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'lancamento_campo'
               AND column_name = 'unidade_producao'
        ),
        'SELECT 1',
        'ALTER TABLE lancamento_campo ADD COLUMN unidade_producao VARCHAR(20) NULL'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 4. PESSOA_EQUIPE (sem salário; inclui quem não tem celular)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pessoa_equipe (
    id_pessoa_equipe INT         NOT NULL AUTO_INCREMENT,
    nome             VARCHAR(80) NOT NULL,
    vinculo          ENUM('fixo', 'diarista', 'empreita') NOT NULL DEFAULT 'fixo',
    ativo            TINYINT(1)  NOT NULL DEFAULT 1,
    id_usuario_campo INT         NULL,

    CONSTRAINT pk_pessoa_equipe PRIMARY KEY (id_pessoa_equipe),
    CONSTRAINT uq_pessoa_equipe_nome UNIQUE (nome),
    CONSTRAINT uq_pessoa_equipe_usuario UNIQUE (id_usuario_campo),
    CONSTRAINT fk_pessoa_equipe_usuario
        FOREIGN KEY (id_usuario_campo)
        REFERENCES usuario_campo (id_usuario_campo)
);

-- Copia trabalhadores existentes de usuario_campo que ainda não tenham pessoa_equipe.
INSERT INTO pessoa_equipe (nome, vinculo, ativo, id_usuario_campo)
SELECT LEFT(u.nome, 80), 'fixo', u.ativo, u.id_usuario_campo
  FROM usuario_campo u
 WHERE u.papel = 'trabalhador'
   AND NOT EXISTS (
       SELECT 1 FROM pessoa_equipe p
        WHERE p.id_usuario_campo = u.id_usuario_campo
           OR p.nome = LEFT(u.nome, 80)
   );

-- ------------------------------------------------------------
-- 5. LANCAMENTO_CAMPO_PESSOA (quantidade por pessoa opcional)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lancamento_campo_pessoa (
    id_lancamento_campo_pessoa INT           NOT NULL AUTO_INCREMENT,
    id_lancamento_campo        INT           NOT NULL,
    id_pessoa_equipe           INT           NULL,
    pessoa_outro               VARCHAR(80)   NULL,
    quantidade                 DECIMAL(12,2) NULL,

    CONSTRAINT pk_lancamento_campo_pessoa
        PRIMARY KEY (id_lancamento_campo_pessoa),
    CONSTRAINT uq_lcpessoa_lancamento_pessoa
        UNIQUE (id_lancamento_campo, id_pessoa_equipe),
    CONSTRAINT fk_lcpessoa_lancamento
        FOREIGN KEY (id_lancamento_campo)
        REFERENCES lancamento_campo (id_lancamento_campo)
        ON DELETE CASCADE,
    CONSTRAINT fk_lcpessoa_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe),
    CONSTRAINT ck_lcpessoa_xor
        CHECK (
            (id_pessoa_equipe IS NOT NULL AND pessoa_outro IS NULL)
            OR (id_pessoa_equipe IS NULL AND pessoa_outro IS NOT NULL)
        ),
    CONSTRAINT ck_lcpessoa_quantidade
        CHECK (quantidade IS NULL OR quantidade > 0)
);

-- ------------------------------------------------------------
-- 6. SERVICO, SERVICO_TALHAO, SERVICO_PESSOA (serviço aprovado)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS servico (
    id_servico          INT          NOT NULL AUTO_INCREMENT,
    id_operacao         INT          NOT NULL,
    data_servico        DATE         NOT NULL,
    unidade_producao    VARCHAR(20)  NULL,
    observacao          VARCHAR(255) NULL,
    id_lancamento_campo INT          NULL,
    id_aplicacao        INT          NULL,
    criado_por          INT          NULL,
    criado_em           DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT pk_servico PRIMARY KEY (id_servico),
    CONSTRAINT uq_servico_lancamento UNIQUE (id_lancamento_campo),
    CONSTRAINT uq_servico_aplicacao UNIQUE (id_aplicacao),
    CONSTRAINT fk_servico_operacao
        FOREIGN KEY (id_operacao) REFERENCES operacao (id_operacao),
    CONSTRAINT fk_servico_lancamento
        FOREIGN KEY (id_lancamento_campo)
        REFERENCES lancamento_campo (id_lancamento_campo)
        ON DELETE SET NULL,
    CONSTRAINT fk_servico_aplicacao
        FOREIGN KEY (id_aplicacao)
        REFERENCES aplicacao (id_aplicacao)
        ON DELETE SET NULL,
    CONSTRAINT fk_servico_criado_por
        FOREIGN KEY (criado_por)
        REFERENCES usuario_campo (id_usuario_campo),
    INDEX idx_servico_data (data_servico),
    INDEX idx_servico_operacao (id_operacao)
);

CREATE TABLE IF NOT EXISTS servico_talhao (
    id_servico INT NOT NULL,
    id_talhao  INT NOT NULL,

    CONSTRAINT pk_servico_talhao PRIMARY KEY (id_servico, id_talhao),
    CONSTRAINT fk_sertalhao_servico
        FOREIGN KEY (id_servico) REFERENCES servico (id_servico)
        ON DELETE CASCADE,
    CONSTRAINT fk_sertalhao_talhao
        FOREIGN KEY (id_talhao) REFERENCES talhao (id_talhao)
);

CREATE TABLE IF NOT EXISTS servico_pessoa (
    id_servico_pessoa INT           NOT NULL AUTO_INCREMENT,
    id_servico        INT           NOT NULL,
    id_pessoa_equipe  INT           NOT NULL,
    quantidade        DECIMAL(12,2) NULL,

    CONSTRAINT pk_servico_pessoa PRIMARY KEY (id_servico_pessoa),
    CONSTRAINT uq_serpessoa_servico_pessoa
        UNIQUE (id_servico, id_pessoa_equipe),
    CONSTRAINT fk_serpessoa_servico
        FOREIGN KEY (id_servico) REFERENCES servico (id_servico)
        ON DELETE CASCADE,
    CONSTRAINT fk_serpessoa_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe),
    CONSTRAINT ck_serpessoa_quantidade
        CHECK (quantidade IS NULL OR quantidade > 0)
);

-- ------------------------------------------------------------
-- 7. OS 14 SERVIÇOS DE CAFÉ (só insere os que faltarem)
-- ------------------------------------------------------------
INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Pulverização', 'Aplicação de defensivo ou foliar em calda', 'Aplicação', 1, 'obrigatorio', NULL, 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Pulverização');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Adubação', 'Aplicação de fertilizante', 'Aplicação', 1, 'obrigatorio', NULL, 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Adubação');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Formicida', 'Controle de formigas cortadeiras', 'Aplicação', 1, 'obrigatorio', NULL, 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Formicida');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Desbrota', 'Retirada de brotos excedentes', 'Tratos culturais', 0, 'nao', 'plantas', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Desbrota');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Poda', 'Esqueletamento, decote ou recepa', 'Tratos culturais', 0, 'opcional', 'plantas', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Poda');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Capina manual', 'Controle manual de plantas daninhas', 'Tratos culturais', 0, 'nao', 'linhas', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Capina manual');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Roçada', 'Roçada nas entrelinhas', 'Tratos culturais', 0, 'opcional', 'linhas', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Roçada');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Plantio e replantio', 'Plantio de mudas novas ou reposição de falhas', 'Plantio', 0, 'nao', 'mudas', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Plantio e replantio');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Arruação', 'Preparo do chão debaixo da saia do café', 'Colheita', 0, 'opcional', 'linhas', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Arruação');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Colheita manual', 'Derriça no pano', 'Colheita', 0, 'nao', 'alqueires', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Colheita manual');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Colheita com derriçadeira', 'Colheita semimecanizada no pano', 'Colheita', 0, 'opcional', 'alqueires', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Colheita com derriçadeira');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Repasse', 'Colheita final dos grãos remanescentes', 'Colheita', 0, 'nao', 'alqueires', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Repasse');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Varrição', 'Recolhimento do café caído no chão', 'Colheita', 0, 'opcional', 'alqueires', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Varrição');

INSERT INTO operacao (nome, descricao, categoria, usa_insumo, equipamento, unidade_producao, ativo)
SELECT 'Terreiro', 'Esparramar, rodar e amontoar café no terreiro', 'Pós-colheita', 0, 'nao', 'horas', 1
  FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM operacao WHERE nome = 'Terreiro');
