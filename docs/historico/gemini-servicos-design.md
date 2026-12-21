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

### Pendências para a Parte B (aguardando "Etapa 1 na main")
- Fluxo de serviços no celular (serviço primeiro, produção opcional por pessoa só quando conta produção e com 1 talhão, blocos condicionais, aviso acima da média/plantas, "Lançar o mesmo serviço em outro talhão", Meus).
- Aprovações com tabela de produção editável, cadastro rápido de "Outra pessoa", filtro por categoria e motivos rápidos de serviço.
- Aba **Serviços** no painel (`tela_servicos.dart`), seção **"Serviços da semana por talhão"** e atalho **Serviços** na página inicial.
- Cadastros de tipos de serviço, pessoas da equipe e plantas por talhão.
- Ajuda do trabalhador e do administrador (`lib/ajuda/` e nota nova no cofre).
- Cenários extras em `usuario_perdido.mjs` e `painel_no_navegador.mjs`.
- Recado deixado ao Claude no quadro sobre servir `/assets/fonts/atkinson-hyperlegible-next-*.woff2` também no `bin/campo.dart` isolado.
