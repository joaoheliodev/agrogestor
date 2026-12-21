# Resumo: serviços do café e visual "placa de talhão" (`gemini/servicos-design`)

Branch baseado em `origin/main` (`079d0df`). Nenhum push ou merge foi feito na `main`.

## Parte A — concluída e testada (20/12/2026)

### O que foi feito
- **A1. Identidade visual "placa de talhão":**
  - Fonte local **Atkinson Hyperlegible Next** (`@fontsource/atkinson-hyperlegible-next` 5.3.1, OFL), pesos 400 e 700, `latin` e `latin-ext`, em `lib/painel_web/assets/fonts/` (com `OFL-Atkinson-Hyperlegible-Next.txt`), registrada em `lib/painel_web/ativos_carbon.dart`. `IBM Plex Mono` mantida apenas para código/PIN.
  - Tokens centralizados com fallback hex e bloco `@supports (color: oklch(0 0 0))` em `lib/campo/web/estilo_campo.dart` e `lib/painel_web/assets/caderno-carbon.css` (sobrescrevendo `--cds-*` sem reescrever `carbon.min.css`), e `lib/painel_web/assets/menu-mais.css` ajustado para o cabeçalho claro.
  - **Contrastes medidos (WCAG >= 4,5:1):** tinta/fundo **15,2:1**, tinta secundária/fundo **6,8:1**, tinta secundária/superfície **7,2:1**, branco/placa **8,8:1**, tinta/pendente **9,3:1**, branco/erro **6,5:1**, erro/superfície **6,4:1**, aprovado texto/fundo **10,5:1**.
  - Tema claro calmo (leitura sob sol), borda de 1 px, raio de 8 px, sombra só em menu flutuante/barra fixa, sem gradiente/vidro/caixa-alta espaçada no eyebrow, movimento curto só de toque (`120 ms`, `transform`/`opacity`) respeitando `prefers-reduced-motion`, alvos de toque **>= 56 px** no celular e corpo **18 px** no celular / **16 px** no painel com `tabular-nums`.
  - **Placa do serviço e do talhão** (`.placa-talhao`): topo do formulário do celular (`#placa-formulario`), topo da tela de conferir (`#placa-conferir`) e topo dos cartões de aprovação (`header.cartao__topo.placa-talhao`).
  - **Ícones Tabler Icons (MIT)** em SVG inline local ao lado do texto na barra inferior do celular (`Nova`, `Meus`, `Ajuda`, `Sair`), preservando o rótulo para os contadores (`Meus (1)`).
- **A2. Nome SystemAgro nas telas:**
  - `lib/campo/web/pagina_celular.dart`: título e topo `SystemAgro` / `Anotar serviço`.
  - `lib/campo/web/pagina_aprovacoes.dart`: título e topo `SystemAgro · Administração`.
  - `lib/painel_web/cabecalho_carbon.dart`: `aria-label="SystemAgro"` e marca `SystemAgro`.
  - `lib/painel_web/paginas_painel.dart`: `<title>` com `— SystemAgro` e eyebrow `SystemAgro · Fazenda de Café`.
- **A3. Selo do cabeçalho em uma linha:**
  - Texto curto `Sem AWS` / `AWS online`, `white-space: nowrap; flex-shrink: 0; max-inline-size: none;`. Conferido em **1366 px**, **1280 px** e **360 px**.
- **A4. Página inicial "Hoje na Fazenda" (`/?aba=inicio`):**
  - Nova tela `lib/painel_web/telas/tela_inicio.dart` como primeira aba do menu (`Início`) e página inicial ao abrir `/`.
  - Ordem exata: **1. Pendentes para aprovar** (placa verde com `"Conferir pendentes"`), **2. Estoque baixo** (usando o critério já existente em `SituacaoEstoque`), **3. Últimas aplicações** (5 mais recentes), **4. Atalhos** (`Nova aplicação` e `Despesas`).
  - Ganchos mínimos em `lib/painel_web/servidor_painel.dart`, `lib/painel_web/paginas_painel.dart` e `lib/painel_web/cabecalho_carbon.dart`.
- **Correção pontual de teste:** em `test/navegador/usuario_perdido.mjs`, a linha que restaurava a data depois de `dia no futuro é recusado` usava `toISOString().slice(0, 10)` (UTC), que após 21h em Brasília já é o dia seguinte; trocada para data local, igual ao `script_celular.dart`.

### Testes da Parte A
- `dart format --output=none --set-exit-if-changed .`: **239 arquivos, 0 alterados**.
- `dart analyze --fatal-infos`: **No issues found**.
- `dart test`: **1.457 passaram / 36 pulados (MySQL)** *(3 falhas locais em `folha_test.dart` e `aplicar_sql_test.dart` por causa do `.env` desta máquina estar com `DB_FOLHA_NAME=folha_fazenda` e `DB_FOLHA_USER` preenchidos; não foram alterados)*.
- `node test/navegador/usuario_perdido.mjs`: **65 passaram, 0 falharam**.
- `node test/navegador/painel_no_navegador.mjs`: **22 passaram, 0 falharam** (inclui os 2 cenários novos da Parte A e `/?aba=inicio` em `360×740`).
- `node test/navegador/app_online.mjs`: **21 passaram, 0 falharam**.

### Capturas no cofre (`Projetos/Fazenda/Anexos/telas/`)
- `servicos-painel-inicio-1366.png`
- `servicos-painel-inicio-390.png`
- `servicos-celular-formulario-placa.png`
- `servicos-celular-conferir-placa.png`
- `servicos-aprovacoes-placa.png`

### Etapa 1, Parte B, Frente 4 e Agente IA — concluídos e testados (20–21/12/2026)

#### O que foi integrado (branch `antigravity/rodada-3-integracao` + merge de `origin/main` `af3baa9`)
- **Etapa 1 (C5.2, C5.3, C1..C4):**
  - Isolamento de `.env` nos testes de folha/SQL (`a500deb`).
  - Timeout de 15 s com descarte e reconexão em `ConexaoMysql` (`082260b`).
  - Carregamento em lote na fila do administrador sem N+1 (`b8e7dc8`).
  - `banco/servicos_campo.sql` idempotente (sem `SUPER`/`DEFINER`), `banco/systemagro.sql`, `conferencia_esquema.dart` e `banco/README.md` (`eca312b`).
  - Modelos, regras e repositórios: `UsoEquipamento`, `categoriasDeServico`, `unidadesDeProducao`, `Talhao.plantas`, `PessoaEquipe`, `Servico`, quantidade por pessoa opcional e compatibilidade legada (`85b230d`).
  - Contrato completo da API, `tentarServirAtivoCarbon` em `ServidorCampo.atender`, aprovação com/sem produto e `ConsultaServicos` (`f9ad2fe`, `e765efb`).
- **Frente 4 (Segurança e logs):**
  - Emissão de `folha_importada` (sem valores, salários nem nome da planilha) e `sessoes_encerradas` em `logs/seguranca.log` (`396d4e6`).
  - No `Iosephus` (branch `origin/antigravity/eventos-faltantes`, **sem tocar na `main`**): revisão do PR #12 (`f726f0d`), mapeamento de `folha_importada` e `sessoes_encerradas` (`fd362d4`) e endurecimento de `mysql_audit.py` nas Rodadas 1 e 2 (`2017d3b`, `d53fdd2`).
- **Agente de ajuda (DeepSeek) + manuais Obsidian:**
  - Novas notas de ajuda para trabalhador e administrador no cofre, exportador limpo (`tool/exportar_ajuda.dart`), prompts em texto puro com glossário rural e few-shots alinhados aos rótulos reais, sanitizador `limparRespostaAjuda` (`88967c2`, `1fc0c6a` e refinamentos das Rodadas 1 e 2).
  - Manuais exportados (`docs/ajuda/manual_trabalhador.md` e `docs/ajuda/manual_admin.md`) conferidos com **zero `[[`/`]]` wikilinks**.
- **Parte B (B1..B6):**
  - Celular (`B1`) e aprovações (`B2`) com fluxo "O que você fez?" primeiro, produção opcional, total da turma ao vivo, múltiplas "Outra pessoa", aviso de 2+ talhões sem perder valores digitados, `"Lançar o mesmo serviço em outro talhão"`, `Meus`, cadastro rápido na equipe, filtro por categoria e motivos rápidos (`2e190e0`, `342d312`, `cf21c98`).
  - Painel (`B3`, `B4`): aba **Serviços** (`/?aba=servicos`), CSV seguro (`;`, BOM, formato BR), seção `"4. Serviços da semana por talhão"` no Início, cadastros de tipos de serviço, equipe (sem salário) e `plantas` no talhão (`731aed3`, `9fbbd47`, `4e0ce83`).
- **Dupla revisão independente (3 revisores × 2 rodadas + correções):**
  - **Rodada 1 (`a0f2048` / `2017d3b`):** 33 correções aplicadas (9 backend/banco/Iosephus + 18 UI + 6 Agente IA/manuais), elevando a suíte Dart para 1.531 testes.
  - **Rodada 2 (`e062367` / `d53fdd2`):** correções finais em `mysql_audit.py` (`ALTER USER` limpo, primeiro statement em `COPIA`), `servidor_campo.dart` (`/assets/fonts/` após `_mesmaOrigem`, `form-action 'self'`), `aprovacao_service.dart` (não limpar `id_aplicacao` se órfã não foi removida), `inicializador_banco.dart` (`errorCode` em vez de substrings nuas), `caderno-carbon.css` (remoção de duplicata `.cc-placa-talhao`), `paginas_painel.dart` (`hojeEmBrasilia()`), `perfil_ajuda.dart`/`agente_deepseek.dart`/manuais (rótulos reais, negrito+itálico aninhado, tabelas sem barras, tachado, HTML comum) e seletor `#form-painel-ajuda` em `painel_no_navegador.mjs`.
  - **Fechamentos pós-Rodada 2:** `9159971` (`ManutencaoService` bloqueia exclusão de talhão/operação usados em serviços aprovados), `53c401f` (merge de `origin/main` `af3baa9`), `59230b8` (`tool/limpar_dados.dart` com as 5 tabelas de serviços e equipe) e `ac36c48` (contenção da tabela de produção dentro do cartão em `/aprovacoes` 390 px).

### Números finais de verificação (21/12/2026)
- `dart format --output=none --set-exit-if-changed .`: **253 arquivos, 0 alterados**.
- `dart analyze --fatal-infos`: **No issues found!**.
- `dart test`: **1.546 passaram, 0 falharam, 37 pulados (`-t mysql`)**.
- **MySQL 8.4 com TLS** (admin sem `SUPER`, `log_bin_trust_function_creators=1`):
  - `banco/systemagro.sql` (2x) e `banco/servicos_campo.sql` (2x sobre banco legado real): **27 tabelas, 14 operações, 14 triggers**.
  - `dart test -t mysql`: **34 passaram, 2 pulados (`DB_FOLHA_*`)**, incluindo timeout de `SELECT SLEEP(20)` em 15 s e reconexão *(única falha esperada: `conexao_mysql_test.dart` exige `CREATE TABLE`, que `systemagro_app` não possui)*.
- **Playwright:**
  - `node test/navegador/usuario_perdido.mjs`: **81 passaram, 0 falharam**.
  - `node test/navegador/painel_no_navegador.mjs`: **27 passaram, 0 falharam** (inclui `/?aba=servicos`, `/?aba=equipe`, `/?aba=ajuda` e `360×740`).
  - `node test/navegador/app_online.mjs`: **21 passaram, 0 falharam**.
- **`Iosephus` (`./scripts/testar.sh`):** **148 passaram, 0 falharam** (1 aviso de depreciação `httpx`/`starlette.testclient`). *(`infra/` não foi alterada; `infra/tests/test_stack.py` exige `aws_cdk`, ausente na venv local.)*

### Capturas finais da Parte B no cofre (`Projetos/Fazenda/Anexos/telas/`)
- `servicos-celular-escolher-servico.png`
- `servicos-celular-turma-producao.png`
- `servicos-celular-conferir-placa.png`
- `servicos-celular-meus.png`
- `servicos-aprovacoes-producao.png`
- `servicos-painel-aba-servicos-1366.png`
- `servicos-painel-aba-servicos-390.png`
- `servicos-painel-inicio-1366.png`
- `servicos-painel-inicio-390.png`

### Lembrete operacional
- Rodar `banco/servicos_campo.sql` no RDS (admin) antes de publicar a versão nova na EC2.
- Publicar usando `~/dart-oficial/dart-sdk` (`deploy/publicar.sh`).
- Revisar e fazer merge manual do PR #12 / `origin/antigravity/eventos-faltantes` no repositório `Iosephus`.
