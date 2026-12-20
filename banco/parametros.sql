-- ============================================================
-- banco/parametros.sql
-- Parâmetros operacionais da fazenda (uma linha só, id_parametros = 1).
--
-- Pode rodar mais de uma vez (CREATE TABLE IF NOT EXISTS).
-- Como rodar, na raiz do projeto, com as variáveis DB_* exportadas:
--   dart run tool/aplicar_sql.dart banco/parametros.sql
-- ============================================================

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS parametros_fazenda (
    id_parametros              TINYINT      NOT NULL DEFAULT 1,
    tolerancia_sobredose_pct   DECIMAL(8,2) NOT NULL DEFAULT 10.00,
    limite_chuva_horas         DECIMAL(6,2) NOT NULL DEFAULT 3.00,
    fator_compra               DECIMAL(6,4) NOT NULL DEFAULT 0.9500,
    atualizado_em              DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
                                            ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_parametros_fazenda PRIMARY KEY (id_parametros),
    CONSTRAINT ck_parametros_linha_unica CHECK (id_parametros = 1),
    CONSTRAINT ck_parametros_tolerancia CHECK (tolerancia_sobredose_pct >= 0),
    CONSTRAINT ck_parametros_chuva CHECK (limite_chuva_horas > 0),
    CONSTRAINT ck_parametros_fator CHECK (fator_compra > 0)
);
