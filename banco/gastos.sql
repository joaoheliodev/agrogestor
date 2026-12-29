-- ============================================================
-- banco/gastos.sql
-- Atualiza um banco SystemAgro já existente (MySQL 8.4) para o
-- controle de gastos: cada gasto com a sua linha, gasto fixo com
-- valor combinado, gasto de funcionário, cheque com banco e "bom
-- para", foto do recibo e conferência com o extrato do banco.
--
-- 100% idempotente: pode rodar mais de uma vez sem duplicar nem
-- apagar dados. Funciona com o admin do RDS (sem SUPER, sem
-- DEFINER, sem CREATE DATABASE / DROP DATABASE / USE).
--
-- Precisa das tabelas de banco/despesas.sql e da pessoa_equipe de
-- banco/servicos_campo.sql. A versão do programa que está no ar
-- continua funcionando depois deste script.
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env):
--   dart run tool/aplicar_sql.dart banco/gastos.sql
-- ============================================================

SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- 1. CONTA_MES: cada linha passa a ser UM gasto. O mesmo tipo pode
--    ter vários no mês (numero 1, 2, 3...).
--    O que já estava aqui fica com origem 'planilha': só essas
--    linhas mudam quando se traz a planilha do Google de novo.
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'conta_mes'
               AND column_name = 'numero'
        ),
        'SELECT 1',
        "ALTER TABLE conta_mes
            ADD COLUMN numero           INT          NOT NULL DEFAULT 1,
            ADD COLUMN descricao        VARCHAR(160) NOT NULL DEFAULT '',
            ADD COLUMN data_gasto       DATE         NULL,
            ADD COLUMN nao_identificado TINYINT(1)   NOT NULL DEFAULT 0,
            ADD COLUMN explicacao       VARCHAR(255) NOT NULL DEFAULT '',
            ADD COLUMN explicado_por    VARCHAR(100) NOT NULL DEFAULT '',
            ADD COLUMN explicado_em     DATE         NULL,
            ADD COLUMN origem           VARCHAR(20)  NULL DEFAULT 'planilha',
            ADD COLUMN id_origem        INT          NULL,
            ADD COLUMN lancado_por      VARCHAR(100) NOT NULL DEFAULT '',
            ADD COLUMN lancado_em       DATETIME     NULL,
            ADD CONSTRAINT uq_contames_gasto
                UNIQUE (id_conta_despesa, mes_referencia, numero),
            ADD CONSTRAINT uq_contames_origem UNIQUE (origem, id_origem),
            ADD CONSTRAINT ck_contames_numero CHECK (numero >= 1)"
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Daqui para a frente, quem não disser a origem foi lançado no sistema.
ALTER TABLE conta_mes ALTER COLUMN origem SET DEFAULT NULL;

-- A regra antiga (um tipo só uma vez no mês) sai depois que a nova já existe.
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.statistics
             WHERE table_schema = DATABASE()
               AND table_name = 'conta_mes'
               AND index_name = 'uq_conta_mes'
        ),
        'ALTER TABLE conta_mes DROP INDEX uq_conta_mes',
        'SELECT 1'
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 2. CONTA_MES_PESSOA: de quais funcionários é o gasto e quanto
--    cabe a cada um. O salário não fica aqui (é na folha).
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS conta_mes_pessoa (
    id_conta_mes     INT           NOT NULL,
    id_pessoa_equipe INT           NOT NULL,
    valor            DECIMAL(14,2) NOT NULL,

    CONSTRAINT pk_conta_mes_pessoa
        PRIMARY KEY (id_conta_mes, id_pessoa_equipe),
    CONSTRAINT fk_cmpessoa_contames
        FOREIGN KEY (id_conta_mes) REFERENCES conta_mes (id_conta_mes)
        ON DELETE CASCADE,
    CONSTRAINT fk_cmpessoa_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe),
    CONSTRAINT ck_cmpessoa_valor CHECK (valor >= 0)
);

-- ------------------------------------------------------------
-- 3. GASTO FIXO: o valor combinado de cada tipo fixo, com a data em
--    que passou a valer (o passado não muda quando o valor muda), e a
--    explicação do mês em que veio diferente.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS conta_fixa_valor (
    id_conta_fixa_valor INT           NOT NULL AUTO_INCREMENT,
    id_conta_despesa    INT           NOT NULL,
    a_partir_de         DATE          NOT NULL,   -- dia 1 do mês
    valor               DECIMAL(14,2) NOT NULL,
    dia_vencimento      TINYINT       NULL,
    variacao            DECIMAL(14,2) NOT NULL DEFAULT 0,  -- até quanto pode variar

    CONSTRAINT pk_conta_fixa_valor PRIMARY KEY (id_conta_fixa_valor),
    CONSTRAINT uq_cfvalor_conta_mes UNIQUE (id_conta_despesa, a_partir_de),
    CONSTRAINT fk_cfvalor_conta
        FOREIGN KEY (id_conta_despesa)
        REFERENCES conta_despesa (id_conta_despesa) ON DELETE CASCADE,
    CONSTRAINT ck_cfvalor_dia1 CHECK (DAY(a_partir_de) = 1),
    CONSTRAINT ck_cfvalor_valor CHECK (valor >= 0 AND variacao >= 0),
    CONSTRAINT ck_cfvalor_dia
        CHECK (dia_vencimento IS NULL OR dia_vencimento BETWEEN 1 AND 31)
);

CREATE TABLE IF NOT EXISTS conta_fixa_explicacao (
    id_conta_fixa_explicacao INT           NOT NULL AUTO_INCREMENT,
    id_conta_despesa         INT           NOT NULL,
    mes_referencia           DATE          NOT NULL,
    explicacao               VARCHAR(255)  NOT NULL,
    valor_visto              DECIMAL(14,2) NOT NULL,  -- se o mês mudar, avisa de novo
    explicado_por            VARCHAR(100)  NOT NULL DEFAULT '',
    explicado_em             DATE          NULL,

    CONSTRAINT pk_conta_fixa_explicacao PRIMARY KEY (id_conta_fixa_explicacao),
    CONSTRAINT uq_cfexplicacao_conta_mes
        UNIQUE (id_conta_despesa, mes_referencia),
    CONSTRAINT fk_cfexplicacao_conta
        FOREIGN KEY (id_conta_despesa)
        REFERENCES conta_despesa (id_conta_despesa) ON DELETE CASCADE,
    CONSTRAINT ck_cfexplicacao_dia1 CHECK (DAY(mes_referencia) = 1)
);

-- ------------------------------------------------------------
-- 4. BANCO: as saídas do extrato importado e o saldo da conta. Uma
--    saída pode pagar vários gastos (a fatura do cartão).
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS banco_lancamento (
    id_banco_lancamento INT           NOT NULL AUTO_INCREMENT,
    conta_banco         VARCHAR(60)   NOT NULL DEFAULT '',
    data_lancamento     DATE          NOT NULL,
    valor               DECIMAL(14,2) NOT NULL,   -- quanto saiu
    historico           VARCHAR(255)  NOT NULL DEFAULT '',
    documento           VARCHAR(40)   NOT NULL DEFAULT '',
    chave               CHAR(40)      NOT NULL,   -- não deixa entrar duas vezes
    explicacao          VARCHAR(255)  NOT NULL DEFAULT '',  -- por que não é gasto
    explicado_por       VARCHAR(100)  NOT NULL DEFAULT '',
    explicado_em        DATE          NULL,
    importado_por       VARCHAR(100)  NOT NULL DEFAULT '',
    importado_em        DATETIME      NOT NULL,

    CONSTRAINT pk_banco_lancamento PRIMARY KEY (id_banco_lancamento),
    CONSTRAINT uq_bancolanc_chave UNIQUE (chave),
    CONSTRAINT ck_bancolanc_valor CHECK (valor > 0),
    INDEX idx_bancolanc_data (data_lancamento)
);

CREATE TABLE IF NOT EXISTS saldo_banco (
    id_saldo_banco INT           NOT NULL AUTO_INCREMENT,
    conta_banco    VARCHAR(60)   NOT NULL DEFAULT '',
    data_saldo     DATE          NOT NULL,
    valor          DECIMAL(14,2) NOT NULL,
    do_extrato     TINYINT(1)    NOT NULL DEFAULT 0,
    anotado_por    VARCHAR(100)  NOT NULL DEFAULT '',

    CONSTRAINT pk_saldo_banco PRIMARY KEY (id_saldo_banco),
    CONSTRAINT uq_saldo_banco UNIQUE (conta_banco, data_saldo)
);

-- ------------------------------------------------------------
-- 5. PAGAMENTO_DESPESA: dinheiro e cartão, cheque com o banco dele e
--    o "bom para", e a saída do banco que confere com o pagamento.
-- ------------------------------------------------------------
SET @sql = (
    SELECT IF(
        EXISTS(
            SELECT 1 FROM information_schema.columns
             WHERE table_schema = DATABASE()
               AND table_name = 'pagamento_despesa'
               AND column_name = 'banco_cheque'
        ),
        'SELECT 1',
        "ALTER TABLE pagamento_despesa
            MODIFY COLUMN forma ENUM('Boleto', 'Débito automático',
                'Transferência', 'Pix', 'Cheque', 'Dinheiro', 'Cartão') NOT NULL,
            ADD COLUMN banco_cheque        VARCHAR(60) NOT NULL DEFAULT '',
            ADD COLUMN bom_para            DATE        NULL,
            ADD COLUMN id_banco_lancamento INT         NULL,
            ADD CONSTRAINT ck_pagamento_so_cheque
                CHECK (forma = 'Cheque'
                       OR (banco_cheque = '' AND bom_para IS NULL)),
            ADD CONSTRAINT fk_pagamento_banco
                FOREIGN KEY (id_banco_lancamento)
                REFERENCES banco_lancamento (id_banco_lancamento)
                ON DELETE SET NULL"
    )
);
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ------------------------------------------------------------
-- 6. RECIBO: a foto (ou o PDF) de cada gasto. O conteúdo fica numa
--    tabela só dele, para as listas não lerem as fotos.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS gasto_anexo (
    id_gasto_anexo INT          NOT NULL AUTO_INCREMENT,
    id_conta_mes   INT          NOT NULL,
    nome           VARCHAR(120) NOT NULL,
    tipo           VARCHAR(40)  NOT NULL,
    tamanho        INT          NOT NULL,
    enviado_por    VARCHAR(100) NOT NULL DEFAULT '',
    enviado_em     DATETIME     NOT NULL,

    CONSTRAINT pk_gasto_anexo PRIMARY KEY (id_gasto_anexo),
    CONSTRAINT fk_gastoanexo_contames
        FOREIGN KEY (id_conta_mes) REFERENCES conta_mes (id_conta_mes)
        ON DELETE CASCADE,
    CONSTRAINT ck_gastoanexo_tamanho CHECK (tamanho > 0)
);

CREATE TABLE IF NOT EXISTS gasto_anexo_conteudo (
    id_gasto_anexo INT        NOT NULL,
    conteudo       MEDIUMBLOB NOT NULL,

    CONSTRAINT pk_gasto_anexo_conteudo PRIMARY KEY (id_gasto_anexo),
    CONSTRAINT fk_anexoconteudo_anexo
        FOREIGN KEY (id_gasto_anexo) REFERENCES gasto_anexo (id_gasto_anexo)
        ON DELETE CASCADE
);
