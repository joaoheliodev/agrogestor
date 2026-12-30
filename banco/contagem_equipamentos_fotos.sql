-- ============================================================
-- banco/contagem_equipamentos_fotos.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para a
-- contagem do galpão e para a aplicação com vários equipamentos.
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Só acrescenta: a versão do site que já está no ar
-- continua funcionando até a nova ser publicada. Funciona com o
-- admin do RDS (sem SUPER, sem DEFINER, sem CREATE DATABASE /
-- DROP DATABASE / USE).
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/contagem_equipamentos_fotos.sql
-- ============================================================

SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- 1. CONTAGEM_GALPAO: quanto a pessoa contou de um produto. O
--    saldo passa a ser o contado, mais o que entrou, menos o que
--    foi aplicado depois.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS contagem_galpao (
    id_contagem_galpao INT              NOT NULL AUTO_INCREMENT,
    id_insumo          INT              NOT NULL,
    medida             ENUM('L', 'kg')  NOT NULL,
    quantidade         DECIMAL(12,3)    NOT NULL,
    dia                DATE             NOT NULL,
    -- Contou antes do serviço do dia: o que foi aplicado nele ainda
    -- vai sair do saldo.
    antes_do_servico   BOOLEAN          NOT NULL,
    -- Última entrada (item_compra) que já estava no galpão. Sem chave
    -- estrangeira: a entrada pode ser corrigida ou apagada depois.
    ultima_entrada     INT              NOT NULL,
    contado_por        VARCHAR(80)      NOT NULL,
    contado_em         DATETIME         NOT NULL,

    CONSTRAINT pk_contagem_galpao PRIMARY KEY (id_contagem_galpao),
    CONSTRAINT fk_contagem_insumo
        FOREIGN KEY (id_insumo) REFERENCES insumo (id_insumo),
    CONSTRAINT ck_contagem_quantidade CHECK (quantidade >= 0)
);

-- ------------------------------------------------------------
-- 2. APLICACAO_APLICADOR: quanto cada equipamento fez, quando a
-- aplicação usou mais de um. Sem linha aqui, foi só o
-- aplicacao.id_aplicador; com linhas, ele é uma delas.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS aplicacao_aplicador (
    id_aplicacao  INT           NOT NULL,
    id_aplicador  INT           NOT NULL,
    hectares      DECIMAL(10,2) NOT NULL,
    -- Calda, em L/ha. Vazia quando o produto é sólido.
    taxa_l_ha     DECIMAL(10,2) NULL,

    CONSTRAINT pk_aplicacao_aplicador PRIMARY KEY (id_aplicacao, id_aplicador),
    CONSTRAINT fk_apaplicador_aplicacao
        FOREIGN KEY (id_aplicacao) REFERENCES aplicacao (id_aplicacao)
        ON DELETE CASCADE,
    CONSTRAINT fk_apaplicador_aplicador
        FOREIGN KEY (id_aplicador) REFERENCES aplicador (id_aplicador),
    CONSTRAINT ck_apaplicador_hectares CHECK (hectares > 0),
    CONSTRAINT ck_apaplicador_taxa CHECK (taxa_l_ha IS NULL OR taxa_l_ha > 0)
);
