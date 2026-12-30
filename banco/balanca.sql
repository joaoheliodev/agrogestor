-- ============================================================
-- banco/balanca.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para
-- guardar o arquivo da balança da colheita: cada arquivo, cada
-- pesagem como a balança escreveu, e quem é quem na balança.
--
-- Precisa do banco/colheita.sql rodado antes.
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Só acrescenta: a versão do site que já está no ar
-- continua funcionando até a nova ser publicada. Funciona com o
-- admin do RDS (sem SUPER, sem DEFINER, sem CREATE DATABASE /
-- DROP DATABASE / USE).
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/balanca.sql
-- ============================================================

SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- 1. IMPORTACAO_BALANCA: um arquivo guardado. Desfeito, continua
--    na lista, sem as pesagens. As contas são do que está valendo.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS importacao_balanca (
    id_importacao_balanca INT           NOT NULL AUTO_INCREMENT,
    id_operacao           INT           NULL,
    primeiro_dia          DATE          NOT NULL,
    ultimo_dia            DATE          NOT NULL,
    pesagens              INT           NOT NULL,
    pessoas               INT           NOT NULL,
    quilos                DECIMAL(14,2) NOT NULL,
    alqueires             DECIMAL(14,2) NOT NULL,
    criado_por            VARCHAR(80)   NOT NULL,
    criado_em             DATETIME      NOT NULL,
    desfeito_por          VARCHAR(80)   NULL,
    desfeito_em           DATETIME      NULL,

    CONSTRAINT pk_importacao_balanca PRIMARY KEY (id_importacao_balanca),
    CONSTRAINT fk_impbalanca_operacao
        FOREIGN KEY (id_operacao) REFERENCES operacao (id_operacao)
        ON DELETE SET NULL
);

-- ------------------------------------------------------------
-- 2. SERVICO: de qual arquivo da balança o serviço veio
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'servico'
               AND column_name = 'id_importacao_balanca'
        ),
        'SELECT 1',
        'ALTER TABLE servico ADD COLUMN id_importacao_balanca INT NULL, ADD CONSTRAINT fk_servico_balanca FOREIGN KEY (id_importacao_balanca) REFERENCES importacao_balanca (id_importacao_balanca)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 3. PESAGEM_BALANCA: a linha do arquivo como veio, de quem é, em
--    que talhão e em que serviço entrou, e o peso do alqueire que
--    vale na conta (o da balança ou o corrigido). Sem serviço, foi
--    tirada da conta. A mesma pesagem não entra duas vezes.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pesagem_balanca (
    id_pesagem_balanca    INT           NOT NULL AUTO_INCREMENT,
    id_importacao_balanca INT           NOT NULL,
    linha                 INT           NOT NULL,
    pesada_em             DATETIME      NOT NULL,  -- hora da balança, sem fuso
    numero                INT           NOT NULL,
    codigo_pessoa         VARCHAR(20)   NOT NULL,
    nome_pessoa           VARCHAR(80)   NOT NULL,
    usuario               VARCHAR(80)   NOT NULL,
    nome_talhao           VARCHAR(80)   NOT NULL,
    bruto_kg              DECIMAL(10,2) NOT NULL,
    liquido_kg            DECIMAL(10,2) NOT NULL,
    tara_kg               DECIMAL(10,2) NOT NULL,
    peso_alqueire_kg      DECIMAL(6,2)  NOT NULL,
    id_pessoa_equipe      INT           NOT NULL,
    id_talhao             INT           NULL,
    peso_na_conta_kg      DECIMAL(6,2)  NOT NULL DEFAULT (peso_alqueire_kg),
    alqueires             DECIMAL(12,2) NOT NULL,
    id_servico            INT           NULL,
    motivo                VARCHAR(255)  NULL,
    mudada_por            VARCHAR(80)   NULL,

    CONSTRAINT pk_pesagem_balanca PRIMARY KEY (id_pesagem_balanca),
    CONSTRAINT uq_pesagem_balanca UNIQUE (pesada_em, numero),
    CONSTRAINT fk_pesagem_importacao
        FOREIGN KEY (id_importacao_balanca)
        REFERENCES importacao_balanca (id_importacao_balanca),
    CONSTRAINT fk_pesagem_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe),
    CONSTRAINT fk_pesagem_talhao
        FOREIGN KEY (id_talhao) REFERENCES talhao (id_talhao)
        ON DELETE SET NULL,
    CONSTRAINT fk_pesagem_servico
        FOREIGN KEY (id_servico) REFERENCES servico (id_servico),
    CONSTRAINT ck_pesagem_liquido CHECK (liquido_kg > 0),
    CONSTRAINT ck_pesagem_alqueire CHECK (peso_alqueire_kg > 0),
    CONSTRAINT ck_pesagem_conta CHECK (peso_na_conta_kg > 0),
    CONSTRAINT ck_pesagem_alqueires CHECK (alqueires > 0)
);

-- Quem rodou este arquivo no começo de 30/12/2026 tem a tabela sem o
-- peso que vale na conta.
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pesagem_balanca'
               AND column_name = 'peso_na_conta_kg'
        ),
        'SELECT 1',
        'ALTER TABLE pesagem_balanca ADD COLUMN peso_na_conta_kg DECIMAL(6,2) NOT NULL DEFAULT (peso_alqueire_kg) AFTER id_talhao, ADD CONSTRAINT ck_pesagem_conta CHECK (peso_na_conta_kg > 0)'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 4. BALANCA_PESSOA e BALANCA_TALHAO: quem é cada nome da balança.
--    O código entra na chave porque pode ser de outra pessoa no ano
--    seguinte, e o "Usuario N" porque o nome do talhão vem cortado.
--    Só vale o que está escrito igual, com acento e maiúscula.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS balanca_pessoa (
    codigo           VARCHAR(20) COLLATE utf8mb4_0900_as_cs NOT NULL,
    nome             VARCHAR(80) COLLATE utf8mb4_0900_as_cs NOT NULL,
    id_pessoa_equipe INT NOT NULL,

    CONSTRAINT pk_balanca_pessoa PRIMARY KEY (codigo, nome),
    CONSTRAINT fk_balpessoa_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe)
        ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS balanca_talhao (
    usuario   VARCHAR(80) COLLATE utf8mb4_0900_as_cs NOT NULL,
    nome      VARCHAR(80) COLLATE utf8mb4_0900_as_cs NOT NULL,
    id_talhao INT NOT NULL,

    CONSTRAINT pk_balanca_talhao PRIMARY KEY (usuario, nome),
    CONSTRAINT fk_baltalhao_talhao
        FOREIGN KEY (id_talhao) REFERENCES talhao (id_talhao)
        ON DELETE CASCADE
);
