-- ============================================================
-- banco/systemagro.sql
-- Cria TODA a estrutura do banco do SystemAgro em um arquivo só,
-- no banco em que a conexão já está (sem CREATE DATABASE, DROP
-- DATABASE nem USE, e sem nome de banco escrito dentro).
--
-- O QUE CRIA:
--   * As 12 tabelas principais (área, talhão, operação, aplicador,
--     insumo, aplicação já com horas_ate_chuva, motivo_reaplicacao e
--     calda_total_l, aplicacao_talhao, aplicacao_insumo, aplicacao_aplicador, compra,
--     item_compra e historico_alteracoes);
--   * contagem do galpão (contagem_galpao);
--   * preço dos produtos (preco_insumo);
--   * notas fiscais (nota_fiscal_item);
--   * gastos e cheques (conta_despesa, conta_mes, pagamento_despesa,
--     gasto fixo, gasto de funcionário, extrato do banco e recibos);
--   * registro pelo celular (usuario_campo, lancamento_campo, 5 ligações e fotos);
--   * serviços do café e equipe (pessoa_equipe, servico, servico_talhao, servico_pessoa);
--   * dias que cada um foi ou faltou e atestados (presenca, atestado e o papel dele);
--   * colheita do café (talhao_alqueire, pagamento_colheita);
--   * balança da colheita (importacao_balanca, pesagem_balanca, balanca_pessoa, balanca_talhao);
--   * parâmetros operacionais (parametros_fazenda);
--   * quando foi baixada cada cópia dos dados (copia_dados);
--   * os 14 triggers de auditoria e imutabilidade do histórico (sem DEFINER);
--   * os 14 serviços de café padrão (só se faltarem).
--
-- Pode rodar mais de uma vez sem apagar dados e sem duplicar nada.
--
-- COMO RODAR (na raiz do projeto, com DB_* no .env apontando para o RDS):
--   dart run tool/aplicar_sql.dart banco/systemagro.sql
--
-- ATENÇÃO (AWS RDS): com backup automático ligado, o RDS ativa o log
-- binário e só permite criar triggers se o grupo de parâmetros do banco
-- tiver `log_bin_trust_function_creators = 1` (o usuário `admin` do RDS
-- não tem `SUPER`). Sem isso, o MySQL para com o erro 1419 (o aplicar_sql
-- também avisa).
-- ============================================================

-- Garante que acentos (Adubação, Pulverização, Variável, Débito, galão...)
-- cheguem certos mesmo se o cliente estiver em latin1.
SET NAMES utf8mb4;

-- ============================================================
-- TABELAS PRINCIPAIS (12 tabelas)
-- ============================================================

-- ------------------------------------------------------------
-- AREA: agrupa os talhoes (ex.: sede)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS area (
    id_area    INT          NOT NULL AUTO_INCREMENT,
    nome       VARCHAR(100) NOT NULL,
    descricao  VARCHAR(255) NULL,

    CONSTRAINT pk_area PRIMARY KEY (id_area)
);

-- ------------------------------------------------------------
-- TALHAO: area (1) -> talhao (N). Nome unico so dentro da area.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS talhao (
    id_talhao    INT           NOT NULL AUTO_INCREMENT,
    id_area      INT           NOT NULL,
    nome         VARCHAR(100)  NOT NULL,
    hectares     DECIMAL(10,2) NOT NULL,
    plantas      INT           NULL,
    localizacao  VARCHAR(255)  NULL,

    CONSTRAINT pk_talhao PRIMARY KEY (id_talhao),
    CONSTRAINT uk_talhao_area_nome UNIQUE (id_area, nome),
    CONSTRAINT fk_talhao_area
        FOREIGN KEY (id_area) REFERENCES area (id_area),
    CONSTRAINT ck_talhao_hectares CHECK (hectares > 0),
    CONSTRAINT ck_talhao_plantas CHECK (plantas IS NULL OR plantas > 0)
);

-- ------------------------------------------------------------
-- OPERACAO: tipo de trabalho (pulverizacao, desbrota, colheita etc.)
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS operacao (
    id_operacao      INT          NOT NULL AUTO_INCREMENT,
    nome             VARCHAR(100) NOT NULL,
    descricao        VARCHAR(255) NULL,
    categoria        VARCHAR(40)  NOT NULL DEFAULT 'Aplicação',
    usa_insumo       TINYINT(1)   NOT NULL DEFAULT 1,
    equipamento      ENUM('obrigatorio', 'opcional', 'nao') NOT NULL DEFAULT 'obrigatorio',
    unidade_producao VARCHAR(20)  NULL,
    ativo            TINYINT(1)   NOT NULL DEFAULT 1,

    CONSTRAINT pk_operacao PRIMARY KEY (id_operacao),
    CONSTRAINT uk_operacao_nome UNIQUE (nome)
);

-- ------------------------------------------------------------
-- APLICADOR: trator, drone ou bomba costal.
-- Capacidade e o MAXIMO (em litros e em kg).
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS aplicador (
    id_aplicador           INT           NOT NULL AUTO_INCREMENT,
    modelo                 VARCHAR(100)  NOT NULL,
    tipo                   ENUM('trator', 'drone', 'bomba costal') NOT NULL,
    capacidade_max_litros  DECIMAL(10,2) NULL,
    capacidade_max_kg      DECIMAL(10,2) NULL,

    CONSTRAINT pk_aplicador PRIMARY KEY (id_aplicador),
    CONSTRAINT ck_aplicador_litros
        CHECK (capacidade_max_litros IS NULL OR capacidade_max_litros > 0),
    CONSTRAINT ck_aplicador_kg
        CHECK (capacidade_max_kg IS NULL OR capacidade_max_kg > 0)
);

-- ------------------------------------------------------------
-- INSUMO: nome, marca e tipo. SEM unidade de medida
-- (a unidade fica em item_compra).
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS insumo (
    id_insumo  INT          NOT NULL AUTO_INCREMENT,
    nome       VARCHAR(150) NOT NULL,
    marca      VARCHAR(100) NULL,
    tipo       VARCHAR(80)  NOT NULL,

    CONSTRAINT pk_insumo PRIMARY KEY (id_insumo)
);

-- ------------------------------------------------------------
-- APLICACAO: id_aplicador e o equipamento usado. Quando foram
-- varios, e o primeiro, e aplicacao_aplicador diz quanto cada um fez.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS aplicacao (
    id_aplicacao    INT          NOT NULL AUTO_INCREMENT,
    id_operacao     INT          NOT NULL,
    id_aplicador    INT          NOT NULL,
    data_aplicacao  DATE         NOT NULL,
    observacao          VARCHAR(255) NULL,
    horas_ate_chuva     DECIMAL(6,2) NULL,
    motivo_reaplicacao  VARCHAR(20)  NULL,
    -- Litros ao todo, agua mais produto. Vazia quando o produto e solido.
    calda_total_l       DECIMAL(12,2) NULL,

    CONSTRAINT pk_aplicacao PRIMARY KEY (id_aplicacao),
    CONSTRAINT fk_aplicacao_operacao
        FOREIGN KEY (id_operacao) REFERENCES operacao (id_operacao),
    CONSTRAINT fk_aplicacao_aplicador
        FOREIGN KEY (id_aplicador) REFERENCES aplicador (id_aplicador),
    CONSTRAINT chk_aplicacao_horas_chuva
        CHECK (horas_ate_chuva IS NULL OR horas_ate_chuva >= 0),
    CONSTRAINT chk_aplicacao_calda_total
        CHECK (calda_total_l IS NULL OR calda_total_l > 0),
    CONSTRAINT chk_aplicacao_motivo_reaplicacao
        CHECK (motivo_reaplicacao IS NULL
               OR motivo_reaplicacao IN ('chuva', 'sol', 'vento', 'outro'))
);

-- ------------------------------------------------------------
-- APLICACAO_TALHAO: N:N entre aplicacao e talhao.
-- A regra "toda aplicacao tem ao menos um talhao" fica na
-- aplicacao, o banco so garante as chaves estrangeiras.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS aplicacao_talhao (
    id_aplicacao  INT NOT NULL,
    id_talhao     INT NOT NULL,

    CONSTRAINT pk_aplicacao_talhao PRIMARY KEY (id_aplicacao, id_talhao),
    CONSTRAINT fk_aptalhao_aplicacao
        FOREIGN KEY (id_aplicacao) REFERENCES aplicacao (id_aplicacao)
        ON DELETE CASCADE,
    CONSTRAINT fk_aptalhao_talhao
        FOREIGN KEY (id_talhao) REFERENCES talhao (id_talhao)
);

-- ------------------------------------------------------------
-- APLICACAO_INSUMO: N:N entre aplicacao e insumo, com a dose.
-- Unidade da dose: L/ha (liquido) ou kg/ha (solido).
-- dose_realizada pode ficar vazia ate a aplicacao ser feita.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS aplicacao_insumo (
    id_aplicacao    INT           NOT NULL,
    id_insumo       INT           NOT NULL,
    dose_prevista   DECIMAL(13,6) NOT NULL,
    dose_realizada  DECIMAL(13,6) NULL,
    unidade_dose    ENUM('L/ha', 'kg/ha') NOT NULL,

    CONSTRAINT pk_aplicacao_insumo PRIMARY KEY (id_aplicacao, id_insumo),
    CONSTRAINT fk_apinsumo_aplicacao
        FOREIGN KEY (id_aplicacao) REFERENCES aplicacao (id_aplicacao)
        ON DELETE CASCADE,
    CONSTRAINT fk_apinsumo_insumo
        FOREIGN KEY (id_insumo) REFERENCES insumo (id_insumo),
    CONSTRAINT ck_apinsumo_prevista CHECK (dose_prevista >= 0),
    CONSTRAINT ck_apinsumo_realizada
        CHECK (dose_realizada IS NULL OR dose_realizada >= 0)
);

-- ------------------------------------------------------------
-- APLICACAO_APLICADOR: quanto cada equipamento fez, quando a
-- aplicacao usou mais de um. Sem linha aqui, foi so o
-- aplicacao.id_aplicador; com linhas, ele e uma delas.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS aplicacao_aplicador (
    id_aplicacao  INT           NOT NULL,
    id_aplicador  INT           NOT NULL,
    hectares      DECIMAL(10,2) NOT NULL,
    -- Calda, em L/ha. Vazia quando o produto e solido.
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

-- ------------------------------------------------------------
-- COMPRA: cabecalho da compra de insumos
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS compra (
    id_compra    INT         NOT NULL AUTO_INCREMENT,
    data_compra  DATE        NOT NULL,
    numero_nota  VARCHAR(50) NULL,

    CONSTRAINT pk_compra PRIMARY KEY (id_compra)
);

-- ------------------------------------------------------------
-- ITEM_COMPRA: quantidade, unidade de medida e preco unitario
-- (opcional). A mesma compra pode ter duas linhas do mesmo
-- insumo, por isso nao ha UNIQUE em (id_compra, id_insumo).
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS item_compra (
    id_item_compra  INT           NOT NULL AUTO_INCREMENT,
    id_compra       INT           NOT NULL,
    id_insumo       INT           NOT NULL,
    quantidade      DECIMAL(12,3) NOT NULL,
    unidade_medida  ENUM('litro', 'galão', 'kg', 'grama', 'tonelada', 'unidade') NOT NULL,
    preco_unitario  DECIMAL(12,2) NULL,

    CONSTRAINT pk_item_compra PRIMARY KEY (id_item_compra),
    CONSTRAINT fk_itemcompra_compra
        FOREIGN KEY (id_compra) REFERENCES compra (id_compra)
        ON DELETE CASCADE,
    CONSTRAINT fk_itemcompra_insumo
        FOREIGN KEY (id_insumo) REFERENCES insumo (id_insumo),
    CONSTRAINT ck_itemcompra_quantidade CHECK (quantidade > 0),
    CONSTRAINT ck_itemcompra_preco
        CHECK (preco_unitario IS NULL OR preco_unitario >= 0)
);

-- ------------------------------------------------------------
-- CONTAGEM_GALPAO: quanto a pessoa contou de um produto. O saldo
-- passa a ser o contado, mais o que entrou, menos o que foi
-- aplicado depois.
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
-- PRECO_INSUMO: quanto custa 1 litro ou 1 quilo de cada produto,
-- para a aba Preço. Nenhuma outra tabela usa.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS preco_insumo (
    id_insumo      INT             NOT NULL,
    medida         ENUM('L', 'kg') NOT NULL,
    preco          DECIMAL(12,4)   NOT NULL,
    atualizado_em  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                   ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_preco_insumo PRIMARY KEY (id_insumo, medida),
    CONSTRAINT fk_preco_insumo
        FOREIGN KEY (id_insumo) REFERENCES insumo (id_insumo)
        ON DELETE CASCADE,
    CONSTRAINT ck_preco_insumo CHECK (preco > 0)
);

-- ------------------------------------------------------------
-- HISTORICO_ALTERACOES: tabela tecnica de auditoria (nao e
-- entidade do negocio, sem chave estrangeira). Os triggers de
-- auditoria vao preencher esta tabela.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS historico_alteracoes (
    id_historico     BIGINT       NOT NULL AUTO_INCREMENT,
    tabela_afetada   VARCHAR(64)  NOT NULL,
    chave_registro   VARCHAR(100) NOT NULL,
    acao             ENUM('INSERT', 'UPDATE', 'DELETE') NOT NULL,
    dados_anteriores JSON         NULL,
    dados_novos      JSON         NULL,
    usuario          VARCHAR(100) NOT NULL,
    data_hora        DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT pk_historico_alteracoes PRIMARY KEY (id_historico)
);

-- ============================================================
-- NOTAS FISCAIS (1 tabela)
-- ============================================================

CREATE TABLE IF NOT EXISTS nota_fiscal_item (
    id_nota_fiscal_item INT           NOT NULL AUTO_INCREMENT,
    produto             VARCHAR(150)  NOT NULL,
    data_compra         DATE          NULL,
    quantidade          DECIMAL(14,4) NULL,
    unidade             VARCHAR(20)   NOT NULL DEFAULT 'Unidade',
    especie             VARCHAR(60)   NOT NULL DEFAULT '',
    descricao           VARCHAR(80)   NOT NULL DEFAULT '',
    loja                VARCHAR(120)  NOT NULL DEFAULT '',
    numero_nf           VARCHAR(50)   NOT NULL DEFAULT '',
    valor_unidade       DECIMAL(14,2) NULL,
    valor_total         DECIMAL(14,2) NULL,
    origem              VARCHAR(40)   NOT NULL DEFAULT 'Nota fiscal',
    link                VARCHAR(500)  NOT NULL DEFAULT '',

    CONSTRAINT pk_nota_fiscal_item PRIMARY KEY (id_nota_fiscal_item),
    CONSTRAINT ck_nfi_quantidade CHECK (quantidade IS NULL OR quantidade >= 0),
    CONSTRAINT ck_nfi_valor_total CHECK (valor_total IS NULL OR valor_total >= 0),
    CONSTRAINT ck_nfi_valor_unidade CHECK (valor_unidade IS NULL OR valor_unidade >= 0),

    -- Índices das consultas (por período, por loja/nota, por produto).
    INDEX idx_nfi_data (data_compra),
    INDEX idx_nfi_nota (loja, numero_nf),
    INDEX idx_nfi_produto (produto)
);

-- ============================================================
-- GASTOS E CHEQUES (7 tabelas; as que falam de funcionário e de
-- recibo vêm depois da equipe)
-- ============================================================

-- Cada tipo de gasto: Aluguel, Combustível, Compras, Drone...
CREATE TABLE IF NOT EXISTS conta_despesa (
    id_conta_despesa INT          NOT NULL AUTO_INCREMENT,
    nome             VARCHAR(80)  NOT NULL,
    tipo             ENUM('Fixa', 'Variável') NOT NULL DEFAULT 'Variável',
    em_uso           BOOLEAN      NOT NULL DEFAULT TRUE,
    observacao       VARCHAR(255) NOT NULL DEFAULT '',

    CONSTRAINT pk_conta_despesa PRIMARY KEY (id_conta_despesa),
    CONSTRAINT uq_conta_despesa_nome UNIQUE (nome)
);

-- Cada linha é um gasto. O mesmo tipo pode ter vários no mês (numero
-- 1, 2, 3...). O mês fica guardado como o dia 1 dele (2026-10-01 =
-- outubro de 2026).
CREATE TABLE IF NOT EXISTS conta_mes (
    id_conta_mes     INT           NOT NULL AUTO_INCREMENT,
    id_conta_despesa INT           NOT NULL,
    mes_referencia   DATE          NOT NULL,
    valor            DECIMAL(14,2) NOT NULL,
    vencimento       DATE          NULL,
    observacao       VARCHAR(255)  NOT NULL DEFAULT '',
    numero           INT           NOT NULL DEFAULT 1,
    descricao        VARCHAR(160)  NOT NULL DEFAULT '',
    data_gasto       DATE          NULL,
    nao_identificado TINYINT(1)    NOT NULL DEFAULT 0,
    explicacao       VARCHAR(255)  NOT NULL DEFAULT '',
    explicado_por    VARCHAR(100)  NOT NULL DEFAULT '',
    explicado_em     DATE          NULL,
    origem           VARCHAR(20)   NULL,   -- 'planilha', 'colheita'... NULL = lançado no sistema
    id_origem        INT           NULL,
    lancado_por      VARCHAR(100)  NOT NULL DEFAULT '',
    lancado_em       DATETIME      NULL,

    CONSTRAINT pk_conta_mes PRIMARY KEY (id_conta_mes),
    CONSTRAINT uq_contames_gasto
        UNIQUE (id_conta_despesa, mes_referencia, numero),
    CONSTRAINT uq_contames_origem UNIQUE (origem, id_origem),
    CONSTRAINT fk_contames_conta
        FOREIGN KEY (id_conta_despesa) REFERENCES conta_despesa (id_conta_despesa),
    CONSTRAINT ck_contames_valor CHECK (valor >= 0),
    CONSTRAINT ck_contames_dia1 CHECK (DAY(mes_referencia) = 1),
    CONSTRAINT ck_contames_numero CHECK (numero >= 1)
);

-- O valor combinado de cada tipo fixo, com o mês em que passou a valer
-- (o passado não muda quando o valor muda). Zero = deixou de ser fixo.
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

-- Por que o gasto fixo veio diferente naquele mês.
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

-- As saídas do extrato do banco. Uma saída pode pagar vários gastos (a
-- fatura do cartão).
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

-- Cada pagamento (cheque, pix, boleto...) de um gasto.
CREATE TABLE IF NOT EXISTS pagamento_despesa (
    id_pagamento_despesa INT           NOT NULL AUTO_INCREMENT,
    id_conta_mes         INT           NOT NULL,
    forma                ENUM('Boleto', 'Débito automático', 'Transferência',
                              'Pix', 'Cheque', 'Dinheiro', 'Cartão') NOT NULL,
    valor                DECIMAL(14,2) NOT NULL,
    data_pagamento       DATE          NULL,   -- ou da entrega do cheque
    numero_cheque        VARCHAR(20)   NULL,
    quem_recebeu         VARCHAR(120)  NOT NULL DEFAULT '',
    data_desconto        DATE          NULL,   -- dia em que o cheque caiu
    observacao           VARCHAR(255)  NOT NULL DEFAULT '',
    banco_cheque         VARCHAR(60)   NOT NULL DEFAULT '',
    bom_para             DATE          NULL,   -- combinado com quem recebeu
    id_banco_lancamento  INT           NULL,   -- a saída do extrato que confere

    CONSTRAINT pk_pagamento_despesa PRIMARY KEY (id_pagamento_despesa),
    CONSTRAINT fk_pagamento_contames
        FOREIGN KEY (id_conta_mes) REFERENCES conta_mes (id_conta_mes)
        ON DELETE CASCADE,
    CONSTRAINT fk_pagamento_banco
        FOREIGN KEY (id_banco_lancamento)
        REFERENCES banco_lancamento (id_banco_lancamento)
        ON DELETE SET NULL,
    CONSTRAINT ck_pagamento_valor CHECK (valor >= 0),
    -- Número, dia do desconto, banco e "bom para" só fazem sentido em cheque.
    CONSTRAINT ck_pagamento_cheque CHECK (
        forma = 'Cheque' OR (numero_cheque IS NULL AND data_desconto IS NULL)
    ),
    CONSTRAINT ck_pagamento_so_cheque CHECK (
        forma = 'Cheque' OR (banco_cheque = '' AND bom_para IS NULL)
    ),

    -- Achar um cheque pelo número e listar os que ainda não caíram.
    INDEX idx_pagamento_cheque (numero_cheque),
    INDEX idx_pagamento_desconto (forma, data_desconto)
);

-- ============================================================
-- REGISTRO PELO CELULAR (6 tabelas)
-- ============================================================

-- ------------------------------------------------------------
-- USUARIO_CAMPO: quem usa o registro pelo celular.
-- segredo_hash = PBKDF2 do PIN (trabalhador) ou da senha
-- (administrador); o PIN e a senha nunca são gravados.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS usuario_campo (
    id_usuario_campo   INT           NOT NULL AUTO_INCREMENT,
    nome               VARCHAR(80)   NOT NULL,
    papel              ENUM('trabalhador', 'administrador') NOT NULL,
    segredo_hash       VARCHAR(200)  NOT NULL,
    ativo              BOOLEAN       NOT NULL DEFAULT TRUE,
    tentativas_erradas INT           NOT NULL DEFAULT 0,
    bloqueado_ate      DATETIME      NULL,
    bloqueios          INT           NOT NULL DEFAULT 0,
    versao_sessao      INT           NOT NULL DEFAULT 1,

    CONSTRAINT pk_usuario_campo PRIMARY KEY (id_usuario_campo),
    CONSTRAINT uq_usuario_campo_nome UNIQUE (nome)
);

-- ------------------------------------------------------------
-- LANCAMENTO_CAMPO: a aplicação como veio do celular.
-- codigo = gerado no celular; impede gravar duas vezes quando
-- o sinal cai no meio do envio e o celular manda de novo.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lancamento_campo (
    id_lancamento_campo INT           NOT NULL AUTO_INCREMENT,
    codigo              VARCHAR(64)   NOT NULL,
    id_usuario_campo    INT           NOT NULL,
    data_aplicacao      DATE          NOT NULL,
    id_area             INT           NULL,
    area_outro          VARCHAR(120)  NULL,
    id_operacao         INT           NULL,
    operacao_outro      VARCHAR(120)  NULL,
    id_aplicador        INT           NULL,
    aplicador_outro     VARCHAR(120)  NULL,
    talhao_outro        VARCHAR(120)  NULL,
    trabalhador_outro   VARCHAR(120)  NULL,
    unidade_producao    VARCHAR(20)   NULL,
    tanques             DECIMAL(8,2)  NULL,
    calda_total_l       DECIMAL(12,2) NULL,
    horas_ate_chuva     DECIMAL(6,2)  NULL,
    observacao          VARCHAR(255)  NULL,
    enviado_em          DATETIME      NOT NULL,
    situacao            ENUM('pendente', 'aprovado', 'recusado')
                                      NOT NULL DEFAULT 'pendente',
    motivo_recusa       VARCHAR(255)  NULL,
    decidido_por        INT           NULL,
    decidido_em         DATETIME      NULL,
    id_aplicacao        INT           NULL,

    CONSTRAINT pk_lancamento_campo PRIMARY KEY (id_lancamento_campo),
    CONSTRAINT uq_lancamento_campo_codigo UNIQUE (codigo),
    CONSTRAINT fk_lancamento_usuario
        FOREIGN KEY (id_usuario_campo)
        REFERENCES usuario_campo (id_usuario_campo),
    CONSTRAINT fk_lancamento_area
        FOREIGN KEY (id_area) REFERENCES area (id_area),
    CONSTRAINT fk_lancamento_operacao
        FOREIGN KEY (id_operacao) REFERENCES operacao (id_operacao),
    CONSTRAINT fk_lancamento_aplicador
        FOREIGN KEY (id_aplicador) REFERENCES aplicador (id_aplicador),
    CONSTRAINT fk_lancamento_decidido_por
        FOREIGN KEY (decidido_por)
        REFERENCES usuario_campo (id_usuario_campo),
    CONSTRAINT fk_lancamento_aplicacao
        FOREIGN KEY (id_aplicacao) REFERENCES aplicacao (id_aplicacao)
        ON DELETE SET NULL,
    CONSTRAINT ck_lancamento_calda
        CHECK (calda_total_l IS NULL OR calda_total_l > 0),
    CONSTRAINT ck_lancamento_operacao
        CHECK (id_operacao IS NOT NULL OR operacao_outro IS NOT NULL),
    CONSTRAINT ck_lancamento_tanques CHECK (tanques IS NULL OR tanques > 0),
    CONSTRAINT ck_lancamento_chuva
        CHECK (horas_ate_chuva IS NULL OR horas_ate_chuva >= 0),
    INDEX ix_lancamento_campo_situacao (situacao, id_lancamento_campo)
);

-- Campos "_outro": o que o trabalhador escreveu quando a área,
-- o talhão, o trabalho, o equipamento ou a pessoa não estava na
-- lista do celular. O administrador liga ao cadastro (ou
-- cadastra) antes de aprovar.

-- ------------------------------------------------------------
-- LANCAMENTO_CAMPO_TALHAO: talhões do lançamento (N:N).
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lancamento_campo_talhao (
    id_lancamento_campo INT NOT NULL,
    id_talhao           INT NOT NULL,

    CONSTRAINT pk_lancamento_campo_talhao
        PRIMARY KEY (id_lancamento_campo, id_talhao),
    CONSTRAINT fk_lctalhao_lancamento
        FOREIGN KEY (id_lancamento_campo)
        REFERENCES lancamento_campo (id_lancamento_campo)
        ON DELETE CASCADE,
    CONSTRAINT fk_lctalhao_talhao
        FOREIGN KEY (id_talhao) REFERENCES talhao (id_talhao)
);

-- ------------------------------------------------------------
-- LANCAMENTO_CAMPO_APLICADOR: equipamentos do lançamento (N:N).
-- Uma operação no campo pode usar mais de um aplicador.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lancamento_campo_aplicador (
    id_lancamento_campo INT NOT NULL,
    id_aplicador        INT NOT NULL,

    CONSTRAINT pk_lancamento_campo_aplicador
        PRIMARY KEY (id_lancamento_campo, id_aplicador),
    CONSTRAINT fk_lcaplicador_lancamento
        FOREIGN KEY (id_lancamento_campo)
        REFERENCES lancamento_campo (id_lancamento_campo)
        ON DELETE CASCADE,
    CONSTRAINT fk_lcaplicador_aplicador
        FOREIGN KEY (id_aplicador) REFERENCES aplicador (id_aplicador)
);

-- ------------------------------------------------------------
-- LANCAMENTO_CAMPO_TRABALHADOR: quem aplicou (N:N). Uma operação
-- pode ter mais de uma pessoa; quem enviou sempre está aqui.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lancamento_campo_trabalhador (
    id_lancamento_campo INT NOT NULL,
    id_usuario_campo    INT NOT NULL,

    CONSTRAINT pk_lancamento_campo_trabalhador
        PRIMARY KEY (id_lancamento_campo, id_usuario_campo),
    CONSTRAINT fk_lctrab_lancamento
        FOREIGN KEY (id_lancamento_campo)
        REFERENCES lancamento_campo (id_lancamento_campo)
        ON DELETE CASCADE,
    CONSTRAINT fk_lctrab_usuario
        FOREIGN KEY (id_usuario_campo)
        REFERENCES usuario_campo (id_usuario_campo)
);

-- ------------------------------------------------------------
-- LANCAMENTO_CAMPO_ITEM: produtos e quanto foi gasto no total.
-- id_insumo fica vazio quando o produto ainda não estava no
-- cadastro; aí produto_outro guarda o nome que o trabalhador
-- escreveu, e o administrador resolve antes de aprovar.
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lancamento_campo_item (
    id_lancamento_campo_item INT           NOT NULL AUTO_INCREMENT,
    id_lancamento_campo      INT           NOT NULL,
    id_insumo                INT           NULL,
    produto_outro            VARCHAR(80)   NULL,
    quantidade               DECIMAL(10,3) NOT NULL,
    unidade                  ENUM('L', 'mL', 'kg', 'g') NOT NULL,
    receita                  DECIMAL(10,3) NULL,
    receita_medida           ENUM('L/1000L', 'mL/1000L', 'kg/1000L', 'g/1000L',
                                  'L/100L', 'mL/100L', 'kg/100L', 'g/100L') NULL,

    CONSTRAINT pk_lancamento_campo_item
        PRIMARY KEY (id_lancamento_campo_item),
    CONSTRAINT fk_lcitem_lancamento
        FOREIGN KEY (id_lancamento_campo)
        REFERENCES lancamento_campo (id_lancamento_campo)
        ON DELETE CASCADE,
    CONSTRAINT fk_lcitem_insumo
        FOREIGN KEY (id_insumo) REFERENCES insumo (id_insumo),
    CONSTRAINT ck_lcitem_quantidade CHECK (quantidade > 0),
    CONSTRAINT ck_lcitem_receita
        CHECK ((receita IS NULL AND receita_medida IS NULL)
            OR (receita > 0 AND receita_medida IS NOT NULL)),
    CONSTRAINT ck_lcitem_produto
        CHECK (id_insumo IS NOT NULL OR produto_outro IS NOT NULL)
);

-- ============================================================
-- SERVIÇOS DO CAFÉ, EQUIPE E COLHEITA (10 tabelas)
-- ============================================================

-- Pessoas da equipe (com e sem celular). Na chave Pix a pessoa
-- recebe a colheita. O salário não fica aqui: é no banco da folha.
CREATE TABLE IF NOT EXISTS pessoa_equipe (
    id_pessoa_equipe INT           NOT NULL AUTO_INCREMENT,
    nome             VARCHAR(80)   NOT NULL,
    vinculo          ENUM('fixo', 'diarista', 'empreita', 'temporario')
                                   NOT NULL DEFAULT 'fixo',
    ativo            TINYINT(1)    NOT NULL DEFAULT 1,
    id_usuario_campo INT           NULL,
    data_entrada     DATE          NULL,
    data_saida       DATE          NULL,
    chave_pix        VARCHAR(77)   NULL,
    -- Cadastrada de propósito só com o primeiro nome ou o apelido.
    sem_sobrenome    TINYINT(1)    NOT NULL DEFAULT 0,
    -- Quem não trabalha no campo não aparece na lista do celular.
    do_campo         TINYINT(1)    NOT NULL DEFAULT 1,
    observacao       VARCHAR(500)  NULL,
    -- Só de quem é diarista.
    valor_diaria     DECIMAL(10,2) NULL,
    -- Fixo que recebe só o salário: sem ganho por dia nem por
    -- alqueire. O que ele colhe entra em servico_pessoa com o valor
    -- do alqueire em 0.
    so_clt           TINYINT(1)    NOT NULL DEFAULT 0,

    CONSTRAINT pk_pessoa_equipe PRIMARY KEY (id_pessoa_equipe),
    CONSTRAINT uq_pessoa_equipe_nome UNIQUE (nome),
    CONSTRAINT uq_pessoa_equipe_usuario UNIQUE (id_usuario_campo),
    CONSTRAINT fk_pessoa_equipe_usuario
        FOREIGN KEY (id_usuario_campo)
        REFERENCES usuario_campo (id_usuario_campo),
    CONSTRAINT ck_pessoa_diaria
        CHECK (valor_diaria IS NULL OR valor_diaria > 0)
);

-- O que foi marcado à mão em cada dia. Quem está num serviço do dia já
-- conta como quem foi, sem precisar de linha aqui.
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

-- Os dias que o atestado médico cobre, e o papel dele (foto ou PDF),
-- se mandaram.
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

-- Quem trabalhou no lançamento e quanto fez (opcional). Na
-- colheita, os quilos da balança podem vir no lugar da quantidade.
CREATE TABLE IF NOT EXISTS lancamento_campo_pessoa (
    id_lancamento_campo_pessoa INT           NOT NULL AUTO_INCREMENT,
    id_lancamento_campo        INT           NOT NULL,
    id_pessoa_equipe           INT           NULL,
    pessoa_outro               VARCHAR(80)   NULL,
    quantidade                 DECIMAL(12,2) NULL,
    peso_kg                    DECIMAL(10,2) NULL,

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
        CHECK (quantidade IS NULL OR quantidade > 0),
    CONSTRAINT ck_lcpessoa_peso CHECK (peso_kg IS NULL OR peso_kg > 0)
);

-- As fotos de uma anotação do celular. A anotação chega antes e diz o
-- código de cada foto.
CREATE TABLE IF NOT EXISTS lancamento_campo_foto (
    id_lancamento_campo_foto INT         NOT NULL AUTO_INCREMENT,
    id_lancamento_campo      INT         NOT NULL,
    codigo                   VARCHAR(64) NOT NULL,
    -- Vazio enquanto a foto não chega do celular.
    recebida_em              DATETIME    NULL,

    CONSTRAINT pk_lancamento_campo_foto PRIMARY KEY (id_lancamento_campo_foto),
    CONSTRAINT uq_lcfoto_codigo UNIQUE (codigo),
    CONSTRAINT fk_lcfoto_lancamento
        FOREIGN KEY (id_lancamento_campo)
        REFERENCES lancamento_campo (id_lancamento_campo)
        ON DELETE CASCADE
);

-- A imagem fica à parte, para as listas não carregarem as fotos e a
-- Cópia dos dados não levar.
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

-- Um arquivo da balança da colheita que foi guardado. Desfeito,
-- continua na lista, sem as pesagens.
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

-- Serviço aprovado (com ou sem produto/aplicação). O que veio da
-- balança diz de qual arquivo.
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
    id_importacao_balanca INT        NULL,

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
    CONSTRAINT fk_servico_balanca
        FOREIGN KEY (id_importacao_balanca)
        REFERENCES importacao_balanca (id_importacao_balanca),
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

-- Quanto pesa e quanto vale 1 alqueire de café de cada talhão, a
-- partir de um dia. Mudar o valor no meio da colheita não muda o
-- que foi colhido antes.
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

-- O que cada pessoa recebeu pela colheita. No acerto a secretária
-- escolhe os dias (servico_pessoa aponta para cá); o adiantamento é
-- descontado em um acerto depois.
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

-- Quem trabalhou no serviço e quanto fez. Na colheita, guarda também
-- os quilos da balança, o peso e o valor do alqueire usados na conta
-- (valor 0 = colheu recebendo só CLT) e o acerto em que foi pago.
CREATE TABLE IF NOT EXISTS servico_pessoa (
    id_servico_pessoa     INT           NOT NULL AUTO_INCREMENT,
    id_servico            INT           NOT NULL,
    id_pessoa_equipe      INT           NOT NULL,
    quantidade            DECIMAL(12,2) NULL,
    peso_kg               DECIMAL(10,2) NULL,
    peso_alqueire_kg      DECIMAL(6,2)  NULL,
    valor_alqueire        DECIMAL(10,2) NULL,
    id_pagamento_colheita INT           NULL,

    CONSTRAINT pk_servico_pessoa PRIMARY KEY (id_servico_pessoa),
    CONSTRAINT uq_serpessoa_servico_pessoa
        UNIQUE (id_servico, id_pessoa_equipe),
    CONSTRAINT fk_serpessoa_servico
        FOREIGN KEY (id_servico) REFERENCES servico (id_servico)
        ON DELETE CASCADE,
    CONSTRAINT fk_serpessoa_pessoa
        FOREIGN KEY (id_pessoa_equipe)
        REFERENCES pessoa_equipe (id_pessoa_equipe),
    CONSTRAINT fk_serpessoa_pagamento
        FOREIGN KEY (id_pagamento_colheita)
        REFERENCES pagamento_colheita (id_pagamento_colheita),
    CONSTRAINT ck_serpessoa_quantidade
        CHECK (quantidade IS NULL OR quantidade > 0),
    CONSTRAINT ck_serpessoa_peso CHECK (peso_kg IS NULL OR peso_kg > 0)
);

-- Cada pesagem como a balança escreveu, de quem é, em que talhão e em
-- que serviço entrou, e o peso do alqueire que vale na conta (o da
-- balança ou o corrigido). Sem serviço, foi tirada da conta.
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

-- Quem é cada nome da balança, para não perguntar de novo.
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

-- ============================================================
-- GASTOS: DE QUEM É E O RECIBO (3 tabelas)
-- ============================================================

-- De quais funcionários é o gasto e quanto cabe a cada um. O salário
-- não fica aqui (é na folha, que é outro banco).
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

-- A foto (ou o PDF) do recibo de cada gasto. O conteúdo fica numa tabela
-- só dele, para as listas não lerem as fotos.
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

-- ============================================================
-- PARÂMETROS DA FAZENDA (1 tabela)
-- ============================================================

CREATE TABLE IF NOT EXISTS parametros_fazenda (
    id_parametros              TINYINT      NOT NULL DEFAULT 1,
    tolerancia_sobredose_pct   DECIMAL(8,2) NOT NULL DEFAULT 10.00,
    limite_chuva_horas         DECIMAL(6,2) NOT NULL DEFAULT 3.00,
    fator_compra               DECIMAL(6,4) NOT NULL DEFAULT 0.9500,
    atualizado_em              DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
                                            ON UPDATE CURRENT_TIMESTAMP,
    nome_fazenda               VARCHAR(80)  NULL,

    CONSTRAINT pk_parametros_fazenda PRIMARY KEY (id_parametros),
    CONSTRAINT ck_parametros_linha_unica CHECK (id_parametros = 1),
    CONSTRAINT ck_parametros_tolerancia CHECK (tolerancia_sobredose_pct >= 0),
    CONSTRAINT ck_parametros_chuva CHECK (limite_chuva_horas > 0),
    CONSTRAINT ck_parametros_fator CHECK (fator_compra > 0)
);

-- ============================================================
-- CÓPIAS DOS DADOS JÁ BAIXADAS (1 tabela)
-- ============================================================

CREATE TABLE IF NOT EXISTS copia_dados (
    id_copia   INT          NOT NULL AUTO_INCREMENT,
    feita_em   DATETIME     NOT NULL,
    feita_por  VARCHAR(100) NULL,
    linhas     INT          NOT NULL,

    CONSTRAINT pk_copia_dados PRIMARY KEY (id_copia),
    CONSTRAINT ck_copia_linhas CHECK (linhas >= 0)
);

-- ============================================================
-- TRIGGERS DE AUDITORIA E IMUTABILIDADE (14 triggers)
-- ============================================================

DELIMITER $$

-- ------------------------------------------------------------
-- AUDITORIA (12 triggers)
-- ------------------------------------------------------------

-- aplicacao

DROP TRIGGER IF EXISTS trg_aplicacao_ai$$
CREATE TRIGGER trg_aplicacao_ai
AFTER INSERT ON aplicacao
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao',
        NEW.id_aplicacao,
        'INSERT',
        NULL,
        JSON_OBJECT(
            'id_aplicacao', NEW.id_aplicacao,
            'id_operacao', NEW.id_operacao,
            'id_aplicador', NEW.id_aplicador,
            'data_aplicacao', NEW.data_aplicacao,
            'observacao', NEW.observacao
        ),
        USER(),
        NOW()
    );
END$$

DROP TRIGGER IF EXISTS trg_aplicacao_au$$
CREATE TRIGGER trg_aplicacao_au
AFTER UPDATE ON aplicacao
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao',
        NEW.id_aplicacao,
        'UPDATE',
        JSON_OBJECT(
            'id_aplicacao', OLD.id_aplicacao,
            'id_operacao', OLD.id_operacao,
            'id_aplicador', OLD.id_aplicador,
            'data_aplicacao', OLD.data_aplicacao,
            'observacao', OLD.observacao
        ),
        JSON_OBJECT(
            'id_aplicacao', NEW.id_aplicacao,
            'id_operacao', NEW.id_operacao,
            'id_aplicador', NEW.id_aplicador,
            'data_aplicacao', NEW.data_aplicacao,
            'observacao', NEW.observacao
        ),
        USER(),
        NOW()
    );
END$$

DROP TRIGGER IF EXISTS trg_aplicacao_ad$$
CREATE TRIGGER trg_aplicacao_ad
AFTER DELETE ON aplicacao
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao',
        OLD.id_aplicacao,
        'DELETE',
        JSON_OBJECT(
            'id_aplicacao', OLD.id_aplicacao,
            'id_operacao', OLD.id_operacao,
            'id_aplicador', OLD.id_aplicador,
            'data_aplicacao', OLD.data_aplicacao,
            'observacao', OLD.observacao
        ),
        NULL,
        USER(),
        NOW()
    );
END$$

-- aplicacao_insumo

DROP TRIGGER IF EXISTS trg_aplicacao_insumo_ai$$
CREATE TRIGGER trg_aplicacao_insumo_ai
AFTER INSERT ON aplicacao_insumo
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao_insumo',
        NEW.id_aplicacao,
        'INSERT',
        NULL,
        JSON_OBJECT(
            'id_aplicacao', NEW.id_aplicacao,
            'id_insumo', NEW.id_insumo,
            'dose_prevista', NEW.dose_prevista,
            'dose_realizada', NEW.dose_realizada,
            'unidade_dose', NEW.unidade_dose
        ),
        USER(),
        NOW()
    );
END$$

DROP TRIGGER IF EXISTS trg_aplicacao_insumo_au$$
CREATE TRIGGER trg_aplicacao_insumo_au
AFTER UPDATE ON aplicacao_insumo
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao_insumo',
        NEW.id_aplicacao,
        'UPDATE',
        JSON_OBJECT(
            'id_aplicacao', OLD.id_aplicacao,
            'id_insumo', OLD.id_insumo,
            'dose_prevista', OLD.dose_prevista,
            'dose_realizada', OLD.dose_realizada,
            'unidade_dose', OLD.unidade_dose
        ),
        JSON_OBJECT(
            'id_aplicacao', NEW.id_aplicacao,
            'id_insumo', NEW.id_insumo,
            'dose_prevista', NEW.dose_prevista,
            'dose_realizada', NEW.dose_realizada,
            'unidade_dose', NEW.unidade_dose
        ),
        USER(),
        NOW()
    );
END$$

DROP TRIGGER IF EXISTS trg_aplicacao_insumo_ad$$
CREATE TRIGGER trg_aplicacao_insumo_ad
AFTER DELETE ON aplicacao_insumo
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao_insumo',
        OLD.id_aplicacao,
        'DELETE',
        JSON_OBJECT(
            'id_aplicacao', OLD.id_aplicacao,
            'id_insumo', OLD.id_insumo,
            'dose_prevista', OLD.dose_prevista,
            'dose_realizada', OLD.dose_realizada,
            'unidade_dose', OLD.unidade_dose
        ),
        NULL,
        USER(),
        NOW()
    );
END$$

-- aplicacao_talhao

DROP TRIGGER IF EXISTS trg_aplicacao_talhao_ai$$
CREATE TRIGGER trg_aplicacao_talhao_ai
AFTER INSERT ON aplicacao_talhao
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao_talhao',
        NEW.id_aplicacao,
        'INSERT',
        NULL,
        JSON_OBJECT(
            'id_aplicacao', NEW.id_aplicacao,
            'id_talhao', NEW.id_talhao
        ),
        USER(),
        NOW()
    );
END$$

DROP TRIGGER IF EXISTS trg_aplicacao_talhao_au$$
CREATE TRIGGER trg_aplicacao_talhao_au
AFTER UPDATE ON aplicacao_talhao
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao_talhao',
        NEW.id_aplicacao,
        'UPDATE',
        JSON_OBJECT(
            'id_aplicacao', OLD.id_aplicacao,
            'id_talhao', OLD.id_talhao
        ),
        JSON_OBJECT(
            'id_aplicacao', NEW.id_aplicacao,
            'id_talhao', NEW.id_talhao
        ),
        USER(),
        NOW()
    );
END$$

DROP TRIGGER IF EXISTS trg_aplicacao_talhao_ad$$
CREATE TRIGGER trg_aplicacao_talhao_ad
AFTER DELETE ON aplicacao_talhao
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'aplicacao_talhao',
        OLD.id_aplicacao,
        'DELETE',
        JSON_OBJECT(
            'id_aplicacao', OLD.id_aplicacao,
            'id_talhao', OLD.id_talhao
        ),
        NULL,
        USER(),
        NOW()
    );
END$$

-- insumo

DROP TRIGGER IF EXISTS trg_insumo_ai$$
CREATE TRIGGER trg_insumo_ai
AFTER INSERT ON insumo
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'insumo',
        NEW.id_insumo,
        'INSERT',
        NULL,
        JSON_OBJECT(
            'id_insumo', NEW.id_insumo,
            'nome', NEW.nome,
            'marca', NEW.marca,
            'tipo', NEW.tipo
        ),
        USER(),
        NOW()
    );
END$$

DROP TRIGGER IF EXISTS trg_insumo_au$$
CREATE TRIGGER trg_insumo_au
AFTER UPDATE ON insumo
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'insumo',
        NEW.id_insumo,
        'UPDATE',
        JSON_OBJECT(
            'id_insumo', OLD.id_insumo,
            'nome', OLD.nome,
            'marca', OLD.marca,
            'tipo', OLD.tipo
        ),
        JSON_OBJECT(
            'id_insumo', NEW.id_insumo,
            'nome', NEW.nome,
            'marca', NEW.marca,
            'tipo', NEW.tipo
        ),
        USER(),
        NOW()
    );
END$$

DROP TRIGGER IF EXISTS trg_insumo_ad$$
CREATE TRIGGER trg_insumo_ad
AFTER DELETE ON insumo
FOR EACH ROW
BEGIN
    INSERT INTO historico_alteracoes
        (tabela_afetada, chave_registro, acao, dados_anteriores, dados_novos, usuario, data_hora)
    VALUES (
        'insumo',
        OLD.id_insumo,
        'DELETE',
        JSON_OBJECT(
            'id_insumo', OLD.id_insumo,
            'nome', OLD.nome,
            'marca', OLD.marca,
            'tipo', OLD.tipo
        ),
        NULL,
        USER(),
        NOW()
    );
END$$

-- ------------------------------------------------------------
-- IMUTABILIDADE (2 triggers): ninguem edita nem apaga o historico
-- ------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_historico_alteracoes_bu$$
CREATE TRIGGER trg_historico_alteracoes_bu
BEFORE UPDATE ON historico_alteracoes
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'historico_alteracoes é imutável: não é permitido alterar linhas';
END$$

DROP TRIGGER IF EXISTS trg_historico_alteracoes_bd$$
CREATE TRIGGER trg_historico_alteracoes_bd
BEFORE DELETE ON historico_alteracoes
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'historico_alteracoes é imutável: não é permitido apagar linhas';
END$$

DELIMITER ;

-- ============================================================
-- SERVIÇOS DE CAFÉ PADRÃO (entram só se ainda não existirem)
-- ============================================================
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
