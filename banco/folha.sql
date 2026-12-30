-- ============================================================
-- banco/folha.sql
-- Tabelas da folha de pagamento (abas "Folha 2026"/"Folha 2025").
--
-- ATENÇÃO: salário é dado pessoal (LGPD). As tabelas ficam num banco
-- (schema) separado (`DB_FOLHA_NAME` no .env, padrão `fazenda_folha`),
-- que só o usuário próprio da folha lê. O usuário do aplicativo
-- (systemagro_app) só tem acesso ao banco do programa, e por isso a
-- folha NÃO fica dentro dele.
--
-- Guardam o que vem da contabilidade (um lançamento por funcionário e
-- mês, as ocorrências e as guias do mês) e o salário combinado de cada
-- pessoa, digitado no perfil dela. Os resumos ("a pagar no fechamento",
-- "total recebido", custo) são calculados pelo programa.
--
-- Pode rodar mais de uma vez (CREATE TABLE IF NOT EXISTS).
-- Como rodar, na raiz do projeto, com as variáveis DB_* exportadas:
--   dart run tool/aplicar_sql.dart banco/folha.sql
-- ============================================================

-- Garante que acentos (Variável, Débito, Transferência...) cheguem certos
-- mesmo se o programa que roda o script estiver configurado em latin1
-- (o terminal do mysql num Linux sem locale UTF-8, por exemplo).
SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS `<NOME_DO_BANCO_DA_FOLHA>`
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE `<NOME_DO_BANCO_DA_FOLHA>`;

CREATE TABLE IF NOT EXISTS folha_funcionario (
    id_folha_funcionario INT          NOT NULL AUTO_INCREMENT,
    nome                 VARCHAR(120) NOT NULL,
    codigo               VARCHAR(20)  NOT NULL DEFAULT '',

    CONSTRAINT pk_folha_funcionario PRIMARY KEY (id_folha_funcionario),
    CONSTRAINT uq_folha_funcionario_nome UNIQUE (nome)
);

-- Uma linha = o holerite de um funcionário em um mês (tabela 6 da aba).
-- O mês fica guardado como o dia 1 dele (2026-01-01 = janeiro de 2026).
CREATE TABLE IF NOT EXISTS folha_lancamento (
    id_folha_lancamento   INT           NOT NULL AUTO_INCREMENT,
    id_folha_funcionario  INT           NOT NULL,
    mes_referencia        DATE          NOT NULL,
    cargo                 VARCHAR(80)   NOT NULL DEFAULT '',
    vinculo               VARCHAR(40)   NOT NULL DEFAULT '',
    situacao              VARCHAR(40)   NOT NULL DEFAULT '',
    salario_base          DECIMAL(12,2) NOT NULL DEFAULT 0,
    proventos             DECIMAL(12,2) NOT NULL DEFAULT 0,
    afastamento_inss      DECIMAL(12,2) NOT NULL DEFAULT 0,
    adiantamento_salarial DECIMAL(12,2) NOT NULL DEFAULT 0,
    adiantamento_ferias   DECIMAL(12,2) NOT NULL DEFAULT 0,
    inss_descontado       DECIMAL(12,2) NOT NULL DEFAULT 0,
    faltas_valor          DECIMAL(12,2) NOT NULL DEFAULT 0,
    dias_falta            INT           NOT NULL DEFAULT 0,
    total_descontos       DECIMAL(12,2) NOT NULL DEFAULT 0,
    liquido               DECIMAL(12,2) NOT NULL DEFAULT 0,
    rescisao              DECIMAL(12,2) NOT NULL DEFAULT 0,
    fgts                  DECIMAL(12,2) NOT NULL DEFAULT 0,
    ocorrencia            VARCHAR(255)  NOT NULL DEFAULT '',
    holerite              VARCHAR(500)  NOT NULL DEFAULT '',

    CONSTRAINT pk_folha_lancamento PRIMARY KEY (id_folha_lancamento),
    CONSTRAINT uq_folha_lancamento UNIQUE (id_folha_funcionario, mes_referencia),
    CONSTRAINT fk_folhalanc_funcionario
        FOREIGN KEY (id_folha_funcionario)
        REFERENCES folha_funcionario (id_folha_funcionario),
    CONSTRAINT ck_folhalanc_dia1 CHECK (DAY(mes_referencia) = 1),
    CONSTRAINT ck_folhalanc_dias CHECK (dias_falta >= 0),
    INDEX idx_folhalanc_mes (mes_referencia)
);

-- As guias do mês (tabela 1 da aba): não são de um funcionário só.
CREATE TABLE IF NOT EXISTS folha_guia_mes (
    mes_referencia  DATE          NOT NULL,
    guia_inss       DECIMAL(12,2) NOT NULL DEFAULT 0,
    fgts_mes        DECIMAL(12,2) NOT NULL DEFAULT 0,
    fgts_rescisorio DECIMAL(12,2) NOT NULL DEFAULT 0,
    holerite        VARCHAR(500)  NOT NULL DEFAULT '',

    CONSTRAINT pk_folha_guia_mes PRIMARY KEY (mes_referencia),
    CONSTRAINT ck_folhaguia_dia1 CHECK (DAY(mes_referencia) = 1)
);

-- Férias, afastamentos, licenças e demissões (tabela 5 da aba).
CREATE TABLE IF NOT EXISTS folha_ocorrencia (
    id_folha_ocorrencia INT          NOT NULL AUTO_INCREMENT,
    mes_referencia      DATE         NOT NULL,
    funcionario         VARCHAR(120) NOT NULL,
    texto               VARCHAR(500) NOT NULL,

    CONSTRAINT pk_folha_ocorrencia PRIMARY KEY (id_folha_ocorrencia),
    INDEX idx_folhaocor_mes (mes_referencia)
);

-- O salário combinado de cada pessoa da equipe, a partir de um mês (o dia
-- 1 dele). É digitado no perfil da pessoa, na tela Equipe, e não mexe nos
-- lançamentos da planilha acima. O nome é o de quando foi salvo: o número
-- da pessoa vem do outro banco, onde uma limpeza recomeça a contagem.
CREATE TABLE IF NOT EXISTS folha_salario (
    id_pessoa_equipe INT           NOT NULL,
    vale_desde       DATE          NOT NULL,
    nome             VARCHAR(80)   NOT NULL,
    salario_bruto    DECIMAL(12,2) NULL,
    salario_liquido  DECIMAL(12,2) NULL,
    ganho_por_dia    DECIMAL(10,2) NULL,
    anotado_por      VARCHAR(80)   NOT NULL,
    anotado_em       DATETIME      NOT NULL,

    CONSTRAINT pk_folha_salario PRIMARY KEY (id_pessoa_equipe, vale_desde),
    CONSTRAINT ck_folhasalario_dia1 CHECK (DAY(vale_desde) = 1),
    CONSTRAINT ck_folhasalario_bruto
        CHECK (salario_bruto IS NULL OR salario_bruto > 0),
    CONSTRAINT ck_folhasalario_liquido
        CHECK (salario_liquido IS NULL OR salario_liquido > 0),
    CONSTRAINT ck_folhasalario_ganho
        CHECK (ganho_por_dia IS NULL OR ganho_por_dia > 0)
);

-- ------------------------------------------------------------
-- Usuário só da folha: está em banco/folha_usuario.sql, que pede a
-- senha no terminal. Rode depois deste arquivo:
--   dart run tool/aplicar_sql.dart banco/folha_usuario.sql
-- ------------------------------------------------------------
