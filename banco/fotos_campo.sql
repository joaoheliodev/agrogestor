-- ============================================================
-- banco/fotos_campo.sql
-- Acrescenta as tabelas para fotos opcionais nas anotações do
-- celular (até 3 fotos por anotação).
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Funciona com o admin do RDS (sem SUPER, sem
-- DEFINER, sem CREATE DATABASE / DROP DATABASE / USE).
--
-- Precisa da tabela lancamento_campo (banco/lancamentos_campo.sql).
-- A versão do programa que está no ar continua funcionando depois
-- deste script, porque ele só acrescenta tabelas novas.
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/fotos_campo.sql
-- ============================================================

SET NAMES utf8mb4;

-- Uma linha por foto esperada da anotação. formato, tamanho e
-- recebida_em ficam nulos até o arquivo chegar do celular.
CREATE TABLE IF NOT EXISTS lancamento_campo_foto (
    id_lancamento_campo_foto INT          NOT NULL AUTO_INCREMENT,
    id_lancamento_campo      INT          NOT NULL,
    codigo                   VARCHAR(64)  NOT NULL,
    formato                  VARCHAR(40)  NULL,
    tamanho                  INT          NULL,
    recebida_em              DATETIME     NULL,

    CONSTRAINT pk_lancamento_campo_foto
        PRIMARY KEY (id_lancamento_campo_foto),
    CONSTRAINT uq_lcfoto_codigo UNIQUE (codigo),
    CONSTRAINT fk_lcfoto_lancamento
        FOREIGN KEY (id_lancamento_campo)
        REFERENCES lancamento_campo (id_lancamento_campo)
        ON DELETE CASCADE,
    CONSTRAINT ck_lcfoto_tamanho
        CHECK (tamanho IS NULL OR tamanho > 0),
    INDEX ix_lcfoto_lancamento (id_lancamento_campo)
);

-- O conteúdo da foto fica numa tabela separada, para as listagens
-- não carregarem os bytes das imagens.
CREATE TABLE IF NOT EXISTS lancamento_campo_foto_conteudo (
    id_lancamento_campo_foto INT        NOT NULL,
    conteudo                 MEDIUMBLOB NOT NULL,

    CONSTRAINT pk_lancamento_campo_foto_conteudo
        PRIMARY KEY (id_lancamento_campo_foto),
    CONSTRAINT fk_lcfotoconteudo_foto
        FOREIGN KEY (id_lancamento_campo_foto)
        REFERENCES lancamento_campo_foto (id_lancamento_campo_foto)
        ON DELETE CASCADE
);
