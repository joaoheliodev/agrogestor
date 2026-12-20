-- ============================================================
-- banco/dados_da_fazenda_pi.sql  (OPCIONAL)
-- Cadastros que o Projeto Integrador carregava nos seeds 01, 02 e 03:
--   * 4 áreas (Sede já com a descrição atualizada pelo seed 02);
--   * 5 talhões da Sede (soma 19,95 ha);
--   * 11 aplicadores (1 drone 70 L + 10 bombas costais 20 L);
--   * 43 insumos (IDs 1 a 43, tipo provisório 'Insumo');
--   * 18 compras com 43 itens (NF-e reais de insumos agrícolas).
--
-- Sem as operações (Adubação e Pulverização já vêm no systemagro.sql),
-- sem USE e sem nome de banco escrito dentro.
--
-- Só roda num banco SEM áreas cadastradas: se `area` já tiver linha,
-- para antes de gravar qualquer coisa com o erro "PARE: ...".
--
-- ATENÇÃO: como os gatilhos de auditoria já existem (criados pelo
-- banco/systemagro.sql), os 43 insumos inseridos aqui serão registrados
-- em `historico_alteracoes` (no PI os seeds rodavam antes dos gatilhos).
-- Está certo assim.
--
-- Como rodar (na raiz do projeto, depois de banco/systemagro.sql):
--   dart run tool/aplicar_sql.dart banco/dados_da_fazenda_pi.sql
-- ============================================================

SET NAMES utf8mb4;

-- Guarda: se já houver alguma área, para antes de gravar qualquer linha.
SET @areas_existentes := (SELECT COUNT(*) FROM area);
SET @sql_guarda := IF(
  @areas_existentes = 0,
  'DO 0',
  'PARE: a tabela area já tem registros; banco/dados_da_fazenda_pi.sql só roda em banco sem esses cadastros'
);
PREPARE stmt_guarda FROM @sql_guarda;
EXECUTE stmt_guarda;
DEALLOCATE PREPARE stmt_guarda;

-- 4 áreas (Sede já com a descrição atualizada pelo seed 02)
INSERT INTO area (id_area, nome, descricao) VALUES
  (1, 'Sede',       'Area de producao de 19,95 ha (estimativa 2026); soma dos 5 talhoes cadastrados'),
  (2, 'Bela Vista', 'Area de producao de 60,00 ha (estimativa 2026); talhoes ainda nao cadastrados'),
  (3, 'Corujas',    'Area de producao de 31,98 ha (estimativa 2026); talhoes ainda nao cadastrados'),
  (4, 'Serra II',   'Area de producao de 30,60 ha (estimativa 2026); talhoes ainda nao cadastrados');

-- 5 talhões da Sede (soma 19,95 ha)
INSERT INTO talhao (id_area, nome, hectares) VALUES
  (1, 'Chico1',     2.80),
  (1, 'Chico2',     3.80),
  (1, 'Pinheiro',   2.05),
  (1, 'Engenho',    4.90),
  (1, 'Cafe Velho', 6.40);

-- 11 aplicadores
INSERT INTO aplicador (id_aplicador, modelo, tipo, capacidade_max_litros, capacidade_max_kg) VALUES
  (1,  'Drone DJI',            'drone',        70, 70),
  (2,  'Bomba costal Jacto 1', 'bomba costal', 20, 20),
  (3,  'Bomba costal Jacto 2', 'bomba costal', 20, 20),
  (4,  'Bomba costal Jacto 3', 'bomba costal', 20, 20),
  (5,  'Bomba costal Jacto 4', 'bomba costal', 20, 20),
  (6,  'Bomba costal Jacto 5', 'bomba costal', 20, 20),
  (7,  'Bomba costal Jacto 6', 'bomba costal', 20, 20),
  (8,  'Bomba costal Jacto 7', 'bomba costal', 20, 20),
  (9,  'Bomba costal Jacto 8', 'bomba costal', 20, 20),
  (10, 'Bomba costal Jacto 9', 'bomba costal', 20, 20),
  (11, 'Bomba costal Jacto 10','bomba costal', 20, 20);

-- 43 insumos (IDs 1 a 43, usados pelos itens de compra abaixo)
INSERT INTO insumo (id_insumo, nome, tipo) VALUES
  (1,  'BioKiller',                         'Insumo'),
  (2,  'Ammoles',                           'Insumo'),
  (3,  'Acanne',                            'Insumo'),
  (4,  'Polme',                             'Insumo'),
  (5,  'Alfol Calcio',                      'Insumo'),
  (6,  'Alfol Boro',                        'Insumo'),
  (7,  'Coda Best',                         'Insumo'),
  (8,  'Coda Eros',                         'Insumo'),
  (9,  'Coda Drip',                         'Insumo'),
  (10, 'Coda Harmony',                      'Insumo'),
  (11, 'Coda Spill',                        'Insumo'),
  (12, 'Valuva',                            'Insumo'),
  (13, 'Orkestra SC',                       'Insumo'),
  (14, 'Alion SC500',                       'Insumo'),
  (15, 'Galigan',                           'Insumo'),
  (16, 'Glucare',                           'Insumo'),
  (17, 'Glufosinate Ammonium 200 G/L SL',   'Insumo'),
  (18, 'Grasidim',                          'Insumo'),
  (19, 'Tremor',                            'Insumo'),
  (20, 'Zartan',                            'Insumo'),
  (21, 'Melyra',                            'Insumo'),
  (22, 'Opera',                             'Insumo'),
  (23, 'Valpura EC',                        'Insumo'),
  (24, 'Curbix SC200',                      'Insumo'),
  (25, 'Fastac',                            'Insumo'),
  (26, 'Nomolt',                            'Insumo'),
  (27, 'Premier Plus SC',                   'Insumo'),
  (28, 'Verango Prime SC500',               'Insumo'),
  (29, 'Supreme Mineral N1',                'Insumo'),
  (30, 'Reforce Ultra',                     'Insumo'),
  (31, 'YaraLiva Nitrabo',                  'Insumo'),
  (32, 'Blend Mg-Zn-B',                     'Insumo'),
  (33, 'Transfer UP',                       'Insumo'),
  (34, 'Cal Super',                         'Insumo'),
  (35, 'Boro Super',                        'Insumo'),
  (36, 'Ferriflo NG',                       'Insumo'),
  (37, 'Maxi Zinc',                         'Insumo'),
  (38, 'Pledge',                            'Insumo'),
  (39, 'Poquer',                            'Insumo'),
  (40, 'Roundup Original',                  'Insumo'),
  (41, 'Crop Best',                         'Insumo'),
  (42, 'Crop Exit S',                       'Insumo'),
  (43, 'Spirit',                            'Insumo');

-- 18 compras (NF-e reais de insumos agrícolas)
INSERT INTO compra (id_compra, data_compra, numero_nota) VALUES
  (1,  '2025-04-25', '3257'),
  (2,  '2025-10-03', '4591'),
  (3,  '2025-12-02', '5685'),
  (4,  '2026-01-05', '6060'),
  (5,  '2026-01-08', '418604'),
  (6,  '2026-01-14', '419201'),
  (7,  '2026-02-06', '6391'),
  (8,  '2026-02-10', '68606'),
  (9,  '2026-03-16', '424602'),
  (10, '2026-03-17', '6671'),
  (11, '2026-03-25', '6749'),
  (12, '2026-04-08', '6855'),
  (13, '2026-04-16', '6916'),
  (14, '2026-06-15', '432029'),
  (15, '2026-07-17', '388564'),
  (16, '2026-07-20', '388650'),
  (17, '2026-07-20', '7236'),
  (18, '2026-07-30', '7292');

-- 43 itens das compras (cada id_insumo conferido contra o seed 03)
INSERT INTO item_compra (id_compra, id_insumo, quantidade, unidade_medida) VALUES
  (1,  14, 20,  'litro'),  -- Alion SC500
  (1,  27, 640, 'litro'),  -- Premier Plus SC
  (1,  28, 80,  'litro'),  -- Verango Prime SC500
  (2,  28, 60,  'litro'),  -- Verango Prime SC500
  (3,  32, 15,  'litro'),  -- Blend Mg-Zn-B
  (3,  24, 240, 'litro'),  -- Curbix SC200
  (4,  17, 100, 'litro'),  -- Glufosinate Ammonium 200 G/L SL
  (4,  18, 40,  'litro'),  -- Grasidim
  (4,  16, 20,  'litro'),  -- Glucare
  (4,  19, 3,   'litro'),  -- Tremor
  (4,  29, 20,  'litro'),  -- Supreme Mineral N1
  (5,  15, 20,  'litro'),  -- Galigan
  (6,  20, 200, 'grama'),  -- Zartan
  (7,  24, 240, 'litro'),  -- Curbix SC200
  (7,  23, 145, 'litro'),  -- Valpura EC
  (8,  21, 100, 'litro'),  -- Melyra
  (9,  15, 20,  'litro'),  -- Galigan
  (10, 16, 120, 'litro'),  -- Glucare
  (10, 18, 20,  'litro'),  -- Grasidim
  (10, 19, 15,  'litro'),  -- Tremor
  (10, 29, 40,  'litro'),  -- Supreme Mineral N1
  (11, 16, 100, 'litro'),  -- Glucare
  (11, 18, 40,  'litro'),  -- Grasidim
  (11, 19, 6,   'litro'),  -- Tremor
  (11, 29, 60,  'litro'),  -- Supreme Mineral N1
  (12, 16, 100, 'litro'),  -- Glucare
  (12, 18, 40,  'litro'),  -- Grasidim
  (12, 19, 4,   'litro'),  -- Tremor
  (12, 29, 40,  'litro'),  -- Supreme Mineral N1
  (13, 16, 20,  'litro'),  -- Glucare
  (13, 18, 20,  'litro'),  -- Grasidim
  (13, 19, 1,   'litro'),  -- Tremor
  (13, 29, 20,  'litro'),  -- Supreme Mineral N1
  (14, 25, 1,   'litro'),  -- Fastac
  (14, 26, 1,   'litro'),  -- Nomolt
  (15, 31, 250, 'kg'),     -- YaraLiva Nitrabo
  (16, 31, 750, 'kg'),     -- YaraLiva Nitrabo
  (17, 33, 10,  'litro'),  -- Transfer UP
  (18, 30, 5,   'litro'),  -- Reforce Ultra
  (18, 36, 5,   'litro'),  -- Ferriflo NG
  (18, 34, 10,  'litro'),  -- Cal Super
  (18, 35, 2,   'litro'),  -- Boro Super
  (18, 37, 1,   'litro');  -- Maxi Zinc
