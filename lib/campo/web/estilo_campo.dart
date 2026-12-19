/// Visual das telas do celular e de aprovações (`/campo.css`).
///
/// Aplica os tokens e componentes do IBM Carbon Design System (tema g10 +
/// UI Shell g100) sem dependências externas, sem CDN e com alto contraste para
/// uso sob luz solar no campo.
const estiloCampo = r'''
:root {
  --cds-background: #f4f4f4;
  --cds-layer-01: #ffffff;
  --cds-layer-02: #f4f4f4;
  --cds-layer-accent-01: #e0e0e0;
  --cds-layer-hover-01: #e8e8e8;
  --cds-shell-bg: #161616;
  --cds-shell-layer: #262626;
  --cds-shell-border: #393939;
  --cds-shell-text: #f4f4f4;
  --cds-shell-text-muted: #c6c6c6;
  --cds-text-primary: #161616;
  --cds-text-secondary: #525252;
  --cds-text-inverse: #ffffff;
  --cds-border-subtle: #c6c6c6;
  --cds-border-strong: #525252;
  --cds-interactive: #0f62fe;
  --cds-interactive-hover: #0043ce;
  --cds-interactive-bg: #edf5ff;
  --cds-danger: #da1e28;
  --cds-danger-hover: #ba1b23;
  --cds-danger-bg: #fff1f1;
  --cds-danger-text: #750e13;
  --cds-success: #198038;
  --cds-success-bg: #defbe6;
  --cds-success-text: #0e6027;
  --cds-warning: #d2a106;
  --cds-warning-bg: #fcf4d6;
  --cds-warning-text: #483700;
  --cds-offline: #ba4e00;
  --cds-offline-bg: #fff2e8;
  --cds-info-bg: #d0e2ff;
  --cds-info-text: #002d9c;
}

*,
*::before,
*::after {
  box-sizing: border-box;
}

html {
  font-size: 16px;
  -webkit-text-size-adjust: 100%;
}

body.campo {
  margin: 0;
  min-height: 100vh;
  font-family: 'IBM Plex Sans', system-ui, -apple-system, 'Segoe UI', sans-serif;
  font-size: 1.0625rem;
  line-height: 1.45;
  color: var(--cds-text-primary);
  background-color: var(--cds-background);
  padding-bottom: calc(5.5rem + env(safe-area-inset-bottom, 0px));
}

body.campo--admin {
  padding-bottom: 3rem;
}

/* Carbon UI Shell Header (g100) */
.topo {
  background-color: var(--cds-shell-bg);
  color: var(--cds-shell-text);
  border-top: 3px solid var(--cds-interactive);
  border-bottom: 1px solid var(--cds-shell-border);
}

.topo__barra {
  max-width: 34rem;
  margin: 0 auto;
  padding: 0.75rem 1rem;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem 1rem;
}

body.campo--admin .topo__barra {
  max-width: 75rem;
  padding: 0.875rem 1.5rem;
}

.topo__marca {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
}

.topo__sistema {
  font-size: 1rem;
  font-weight: 600;
  letter-spacing: 0.02em;
  color: var(--cds-shell-text-muted);
}

.topo__titulo {
  margin: 0;
  font-size: 1.375rem;
  font-weight: 600;
  line-height: 1.2;
  color: var(--cds-shell-text);
}

.topo__usuario {
  margin: 0;
  padding: 0.375rem 0.875rem;
  background-color: var(--cds-shell-layer);
  border: 1px solid var(--cds-shell-border);
  color: var(--cds-shell-text);
  font-size: 1rem;
  font-weight: 600;
  border-radius: 9999px;
}

/* Avisos de fila pendente e sem sinal (Carbon Inline Notification low-contrast) */
.aviso {
  max-width: 34rem;
  margin: 0 auto;
  padding: 0.875rem 1rem;
  color: var(--cds-text-primary);
  font-size: 1rem;
  font-weight: 600;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  border-top: 1px solid var(--cds-border-subtle);
  border-left: 4px solid var(--cds-warning);
}

.aviso--fila {
  background-color: var(--cds-warning-bg);
  color: var(--cds-warning-text);
  border-left-color: var(--cds-warning);
}

.aviso--offline {
  background-color: var(--cds-offline-bg);
  color: var(--cds-text-primary);
  border-left-color: var(--cds-offline);
}

.aviso__texto {
  flex: 1 1 12rem;
}

.aviso__acao {
  width: auto;
  min-width: 9rem;
}

/* Conteúdo Principal */
.conteudo {
  max-width: 34rem;
  margin: 0 auto;
  padding: 1rem;
}

body.campo--admin .conteudo {
  max-width: 75rem;
  padding: 1.5rem;
}

/* Mensagem de feedback manipulada por script (apenas textContent + .mensagem / --ok / --erro) */
.mensagem {
  margin: 0 0 1rem;
  padding: 1rem;
  background-color: var(--cds-interactive-bg);
  color: var(--cds-text-primary);
  border: 1px solid var(--cds-interactive);
  border-left: 6px solid var(--cds-interactive);
  font-size: 1.0625rem;
  font-weight: 600;
}

.mensagem--erro {
  background-color: var(--cds-danger-bg);
  color: var(--cds-danger-text);
  border-color: var(--cds-danger);
}

.mensagem--ok {
  background-color: var(--cds-success-bg);
  color: var(--cds-success-text);
  border-color: var(--cds-success);
}

/* Cabeçalho da Tela e Blocos Carbon */
.tela__cabecalho {
  margin-bottom: 1rem;
}

.tela__titulo {
  margin: 0 0 0.25rem;
  font-size: 1.5rem;
  font-weight: 600;
  line-height: 1.25;
  color: var(--cds-text-primary);
}

.tela__subtitulo {
  margin: 0;
  font-size: 1rem;
  color: var(--cds-text-secondary);
}

.painel-bloco {
  background-color: var(--cds-layer-01);
  border: 1px solid var(--cds-border-subtle);
  padding: 1.125rem;
}

.painel-bloco--estreito {
  max-width: 30rem;
}

/* Formulários e Entradas (Toque >= 48px, Letra >= 16px, Alto Contraste) */
.formulario {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.formulario__ajuda {
  margin: 0;
  font-size: 1.125rem;
  color: var(--cds-text-primary);
}

.campo-form {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  min-width: 0;
}

.campo-form__rotulo {
  font-size: 1rem;
  font-weight: 600;
  color: var(--cds-text-primary);
}

.campo-form__dica {
  font-size: 1rem;
  color: var(--cds-text-secondary);
}

.campo-form__entrada {
  font-family: inherit;
  font-size: 1.0625rem;
  line-height: 1.35;
  color: var(--cds-text-primary);
  background-color: var(--cds-layer-01);
  border: 2px solid var(--cds-border-strong);
  border-radius: 0;
  padding: 0.6875rem 0.875rem;
  min-height: 3.25rem;
  width: 100%;
  appearance: auto;
}

.campo-form__entrada--mono {
  font-family: 'IBM Plex Mono', ui-monospace, SFMono-Regular, monospace;
  font-variant-numeric: tabular-nums;
  letter-spacing: 0.08em;
}

.campo-form__entrada:focus {
  outline: 3px solid var(--cds-interactive);
  outline-offset: -2px;
  border-color: var(--cds-interactive);
}

.grupo {
  margin: 0;
  padding: 1rem;
  background-color: var(--cds-layer-01);
  border: 1px solid var(--cds-border-subtle);
  border-left: 4px solid var(--cds-interactive);
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
}

.grupo__titulo {
  font-size: 1.0625rem;
  font-weight: 700;
  color: var(--cds-text-primary);
  padding: 0 0.375rem;
}

/* Checkboxes de Talhão amplos */
.lista-marcar {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.marcar {
  display: flex;
  align-items: center;
  gap: 0.875rem;
  min-height: 3.25rem;
  padding: 0.625rem 0.875rem;
  background-color: var(--cds-layer-02);
  border: 2px solid var(--cds-border-subtle);
  font-size: 1.0625rem;
  font-weight: 500;
  color: var(--cds-text-primary);
  cursor: pointer;
}

.marcar:has(input:checked) {
  background-color: var(--cds-interactive-bg);
  border-color: var(--cds-interactive);
  font-weight: 600;
}

.marcar input {
  width: 1.5rem;
  height: 1.5rem;
  flex: 0 0 auto;
  accent-color: var(--cds-interactive);
}

/* Botões Carbon (Toque >= 52px) */
.lista-botoes {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.botao {
  font-family: inherit;
  font-size: 1.0625rem;
  font-weight: 600;
  line-height: 1.25;
  min-height: 3.25rem;
  padding: 0.75rem 1.25rem;
  border: 2px solid var(--cds-text-primary);
  border-radius: 0;
  background-color: var(--cds-layer-01);
  color: var(--cds-text-primary);
  cursor: pointer;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  text-align: center;
  width: 100%;
}

.botao:hover {
  background-color: var(--cds-layer-hover-01);
}

.botao:focus-visible {
  outline: 3px solid var(--cds-interactive);
  outline-offset: 2px;
}

.botao--principal {
  background-color: var(--cds-interactive);
  border-color: var(--cds-interactive);
  color: var(--cds-text-inverse);
}

.botao--principal:hover {
  background-color: var(--cds-interactive-hover);
  border-color: var(--cds-interactive-hover);
}

.botao--secundario {
  background-color: var(--cds-layer-01);
  border-color: var(--cds-border-strong);
  color: var(--cds-text-primary);
}

.botao--grande {
  min-height: 4rem;
  font-size: 1.1875rem;
  justify-content: space-between;
  text-align: left;
  border: 1px solid var(--cds-border-subtle);
  border-left: 4px solid var(--cds-interactive);
  padding: 1rem 1.25rem;
}

.botao--grande::after {
  content: '›';
  font-size: 1.5rem;
  line-height: 1;
  color: var(--cds-interactive);
  margin-left: 0.75rem;
}

.botao--perigo {
  background-color: var(--cds-layer-01);
  border-color: var(--cds-danger);
  color: var(--cds-danger);
}

.botao--perigo:hover {
  background-color: var(--cds-danger);
  color: var(--cds-text-inverse);
}

/* Produtos no formulário do celular (1 coluna no celular) */
.produto {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  padding: 0.875rem;
  background-color: var(--cds-layer-02);
  border: 1px solid var(--cds-border-subtle);
  margin-bottom: 0.875rem;
}

.produto:last-child {
  margin-bottom: 0;
}

.produto__quantidade {
  display: grid;
  grid-template-columns: 1fr;
  gap: 0.875rem;
}

@media (min-width: 30rem) {
  .produto__quantidade {
    grid-template-columns: 3fr 2fr;
  }
}

#lista-produtos > .produto:only-child .produto__remover {
  display: none;
}

/* Barra fixa inferior do celular (Carbon UI Shell Bottom Bar) */
.menu-baixo {
  position: fixed;
  left: 0;
  right: 0;
  bottom: 0;
  z-index: 500;
  display: grid;
  grid-auto-flow: column;
  grid-auto-columns: 1fr;
  background-color: var(--cds-shell-bg);
  border-top: 1px solid var(--cds-shell-border);
  padding-bottom: env(safe-area-inset-bottom, 0px);
}

.botao--menu {
  border: 0;
  border-top: 4px solid transparent;
  border-right: 1px solid var(--cds-shell-border);
  min-height: 4rem;
  background-color: var(--cds-shell-bg);
  color: var(--cds-shell-text-muted);
  font-size: 1.0625rem;
  font-weight: 600;
}

.botao--menu:last-child {
  border-right: 0;
}

.botao--menu:hover {
  background-color: var(--cds-shell-layer);
  color: var(--cds-shell-text);
}

.botao--ativo {
  background-color: var(--cds-shell-layer);
  color: var(--cds-text-inverse);
  border-top-color: var(--cds-interactive);
}

/* Lista "Meus lançamentos" + Cores de Status Carbon */
.lista-lancamentos {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
}

.lancamento {
  background-color: var(--cds-layer-01);
  border: 1px solid var(--cds-border-subtle);
  border-left: 6px solid var(--cds-border-strong);
  padding: 1rem;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.lancamento__situacao {
  display: inline-block;
  align-self: flex-start;
  padding: 0.25rem 0.75rem;
  border-radius: 9999px;
  font-size: 1rem;
  font-weight: 700;
  border: 1px solid var(--cds-border-subtle);
  background-color: var(--cds-layer-02);
  color: var(--cds-text-primary);
}

.lancamento__texto {
  margin: 0;
  font-size: 1.0625rem;
  font-weight: 600;
  color: var(--cds-text-primary);
}

.lancamento__detalhe {
  margin: 0;
  font-size: 1rem;
  color: var(--cds-text-secondary);
}

.lancamento--guardado {
  border-left-color: var(--cds-warning);
}
.lancamento--guardado .lancamento__situacao {
  background-color: var(--cds-warning-bg);
  color: var(--cds-warning-text);
  border-color: var(--cds-warning);
}

.lancamento--pendente {
  border-left-color: var(--cds-interactive);
}
.lancamento--pendente .lancamento__situacao {
  background-color: var(--cds-info-bg);
  color: var(--cds-info-text);
  border-color: var(--cds-interactive);
}

.lancamento--aprovado {
  border-left-color: var(--cds-success);
}
.lancamento--aprovado .lancamento__situacao {
  background-color: var(--cds-success-bg);
  color: var(--cds-success-text);
  border-color: var(--cds-success);
}

.lancamento--recusado {
  border-left-color: var(--cds-danger);
}
.lancamento--recusado .lancamento__situacao {
  background-color: var(--cds-danger-bg);
  color: var(--cds-danger-text);
  border-color: var(--cds-danger);
}

.lancamento--erro {
  background-color: var(--cds-danger-bg);
  border-left-color: #a2191f;
}
.lancamento--erro .lancamento__situacao {
  background-color: var(--cds-danger);
  color: var(--cds-text-inverse);
  border-color: #a2191f;
}
.lancamento--erro .lancamento__detalhe {
  color: var(--cds-danger-text);
  font-weight: 600;
}

/* Tela de Aprovações (/aprovacoes — Desktop e Responsivo) */
.barra {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem 1rem;
  align-items: flex-end;
}

.barra-fila {
  background-color: var(--cds-layer-01);
  border: 1px solid var(--cds-border-subtle);
  padding: 1rem 1.25rem;
  margin-bottom: 1rem;
  justify-content: space-between;
}

.barra-fila__filtro {
  flex: 1 1 14rem;
  max-width: 20rem;
}

.barra-fila__acoes {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
}

.barra-fila__acoes .botao,
.decisao-bloco .botao {
  width: auto;
  min-width: 8.5rem;
}

.fila-meta {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem 1rem;
  margin-bottom: 1rem;
}

.resumo-fila {
  margin: 0;
  display: inline-flex;
  align-items: center;
  padding: 0.375rem 0.875rem;
  background-color: var(--cds-info-bg);
  color: var(--cds-info-text);
  border: 1px solid var(--cds-interactive);
  border-radius: 9999px;
  font-size: 1rem;
  font-weight: 700;
}

.lista-cartoes {
  display: flex;
  flex-direction: column;
  gap: 1.25rem;
}

.cartao {
  background-color: var(--cds-layer-01);
  border: 1px solid var(--cds-border-subtle);
  border-left: 6px solid var(--cds-border-strong);
  padding: 1.25rem;
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.cartao--pendente {
  border-left-color: var(--cds-interactive);
}

.cartao--aprovado {
  border-left-color: var(--cds-success);
}

.cartao--recusado {
  border-left-color: var(--cds-danger);
}

.cartao--guardado {
  border-left-color: var(--cds-warning);
}

.cartao--erro {
  border-left-color: #a2191f;
  background-color: var(--cds-danger-bg);
}

.cartao__topo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem 1rem;
  padding-bottom: 0.75rem;
  border-bottom: 1px solid var(--cds-border-subtle);
}

.cartao__titulo {
  margin: 0;
  font-size: 1.1875rem;
  font-weight: 600;
  color: var(--cds-text-primary);
}

.etiqueta {
  display: inline-flex;
  align-items: center;
  padding: 0.25rem 0.875rem;
  border-radius: 9999px;
  border: 1px solid var(--cds-border-subtle);
  background-color: var(--cds-layer-02);
  color: var(--cds-text-primary);
  font-size: 1rem;
  font-weight: 700;
  text-transform: capitalize;
}

.cartao--pendente .etiqueta {
  background-color: var(--cds-info-bg);
  color: var(--cds-info-text);
  border-color: var(--cds-interactive);
}

.cartao--aprovado .etiqueta {
  background-color: var(--cds-success-bg);
  color: var(--cds-success-text);
  border-color: var(--cds-success);
}

.cartao--recusado .etiqueta {
  background-color: var(--cds-danger-bg);
  color: var(--cds-danger-text);
  border-color: var(--cds-danger);
}

.cartao--guardado .etiqueta {
  background-color: var(--cds-warning-bg);
  color: var(--cds-warning-text);
  border-color: var(--cds-warning);
}

.cartao--erro .etiqueta {
  background-color: var(--cds-danger);
  color: var(--cds-text-inverse);
  border-color: #a2191f;
}

.cartao__dados {
  margin: 0;
  display: grid;
  grid-template-columns: 1fr;
  gap: 0.375rem 1.25rem;
}

.cartao__dados dt {
  font-size: 1rem;
  font-weight: 600;
  color: var(--cds-text-secondary);
}

.cartao__dados dd {
  margin: 0 0 0.5rem;
  font-size: 1.0625rem;
  color: var(--cds-text-primary);
}

@media (min-width: 44rem) {
  .cartao__dados {
    grid-template-columns: minmax(10rem, max-content) 1fr;
    gap: 0.5rem 1.5rem;
  }

  .cartao__dados dt {
    padding-bottom: 0.5rem;
    border-bottom: 1px solid var(--cds-layer-accent-01);
  }

  .cartao__dados dd {
    margin: 0;
    padding-bottom: 0.5rem;
    border-bottom: 1px solid var(--cds-layer-accent-01);
  }
}

.cartao__talhoes {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(15rem, 1fr));
  gap: 0.625rem;
}

/* Tabela Carbon Data Table na fila de aprovações */
.tabela-scroll {
  overflow-x: auto;
  border: 1px solid var(--cds-border-subtle);
  background-color: var(--cds-layer-01);
}

.tabela {
  width: 100%;
  border-collapse: collapse;
  min-width: 44rem;
}

.tabela th,
.tabela td {
  text-align: left;
  padding: 0.75rem;
  vertical-align: middle;
  border-bottom: 1px solid var(--cds-border-subtle);
  font-size: 1rem;
}

.tabela thead th {
  background-color: var(--cds-layer-accent-01);
  color: var(--cds-text-primary);
  font-weight: 700;
  border-bottom: 2px solid var(--cds-border-strong);
  white-space: nowrap;
}

.linha-produto__dose {
  font-family: 'IBM Plex Mono', ui-monospace, SFMono-Regular, monospace;
  font-variant-numeric: tabular-nums;
  font-weight: 700;
  color: var(--cds-info-text);
  white-space: nowrap;
}

.decisao-grid {
  display: grid;
  grid-template-columns: 1fr;
  gap: 1rem;
}

@media (min-width: 56rem) {
  .decisao-grid {
    grid-template-columns: 1fr 1fr;
  }
}

.decisao-bloco {
  background-color: var(--cds-layer-02);
  border: 1px solid var(--cds-border-subtle);
  padding: 1rem;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 0.875rem;
}

.decisao-bloco--aprovar {
  border-top: 3px solid var(--cds-interactive);
}

.decisao-bloco--recusar {
  border-top: 3px solid var(--cds-danger);
}

@media (max-width: 44rem) {
  .barra-fila__acoes {
    width: 100%;
  }

  .barra-fila__acoes .botao,
  .decisao-bloco .botao {
    width: 100%;
  }
}

/* Cabeçalho admin com botão Sair */
.topo__acoes {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.625rem;
}

.botao--topo {
  width: auto;
  min-height: 2.75rem;
  padding: 0.5rem 1rem;
  background-color: var(--cds-shell-layer);
  border-color: var(--cds-shell-border);
  color: var(--cds-shell-text);
}

.botao--topo:hover {
  background-color: var(--cds-shell-border);
  color: var(--cds-text-inverse);
}

/* Seleção de Área -> Talhão no celular */
.talhoes-cabecalho {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.botao--compacto {
  width: auto;
  min-height: 3rem;
  padding: 0.5rem 0.875rem;
  font-size: 1rem;
}

.resumo-selecao {
  margin: 0;
  padding: 0.625rem 0.875rem;
  background-color: var(--cds-info-bg);
  color: var(--cds-info-text);
  border-left: 4px solid var(--cds-interactive);
  font-size: 1rem;
  font-weight: 600;
}

.aviso-vazio {
  margin: 0;
  padding: 0.875rem 1rem;
  background-color: var(--cds-layer-02);
  border: 1px dashed var(--cds-border-strong);
  color: var(--cds-text-secondary);
  font-size: 1rem;
}

/* Abas da administração (Carbon Content Switcher / Tabs) */
.abas-admin {
  display: flex;
  flex-wrap: wrap;
  gap: 0;
  margin-bottom: 1.25rem;
  border-bottom: 2px solid var(--cds-border-subtle);
  background-color: var(--cds-layer-01);
}

.aba-admin {
  font-family: inherit;
  font-size: 1.0625rem;
  font-weight: 600;
  min-height: 3.25rem;
  padding: 0.75rem 1.5rem;
  border: 0;
  border-bottom: 3px solid transparent;
  background-color: transparent;
  color: var(--cds-text-secondary);
  cursor: pointer;
}

.aba-admin:hover {
  background-color: var(--cds-layer-hover-01);
  color: var(--cds-text-primary);
}

.aba-admin--ativa {
  color: var(--cds-text-primary);
  border-bottom-color: var(--cds-interactive);
  background-color: var(--cds-interactive-bg);
}

@media (max-width: 36rem) {
  .aba-admin {
    flex: 1 1 50%;
    padding: 0.75rem;
  }
}

/* Grupos de Área -> Talhão e múltiplos aplicadores na fila */
.cartao__atalhos {
  display: flex;
  flex-wrap: wrap;
  gap: 0.625rem;
}

.cartao__talhoes {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
}

.grupo-area {
  background-color: var(--cds-layer-02);
  border: 1px solid var(--cds-border-subtle);
  padding: 0.75rem;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.grupo-area__titulo {
  margin: 0;
  font-size: 1rem;
  font-weight: 700;
  color: var(--cds-info-text);
}

.grupo-area__lista,
.cartao__aplicadores {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(15rem, 1fr));
  gap: 0.625rem;
}

/* Grade de Cadastros do Administrador */
.grade-cadastros {
  display: grid;
  grid-template-columns: 1fr;
  gap: 1.25rem;
  align-items: start;
}

@media (min-width: 56rem) {
  .grade-cadastros {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}

.cartao-cadastro {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  border-top: 3px solid var(--cds-interactive);
}

.cartao-cadastro__topo {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  padding-bottom: 0.5rem;
  border-bottom: 1px solid var(--cds-border-subtle);
}

.lista-itens-cadastro {
  list-style: none;
  margin: 0;
  padding: 0;
  border: 1px solid var(--cds-border-subtle);
  background-color: var(--cds-layer-02);
  max-height: 14rem;
  overflow-y: auto;
}

.item-cadastro {
  padding: 0.5rem 0.75rem;
  font-size: 1rem;
  color: var(--cds-text-primary);
  border-bottom: 1px solid var(--cds-layer-accent-01);
}

.item-cadastro:last-child {
  border-bottom: 0;
}

.item-cadastro--vazio {
  color: var(--cds-text-secondary);
}

[hidden] { display: none !important; }

/* Alertas de PIN errado na fila do administrador */
.aviso--alerta {
  max-width: none;
  margin: 0 0 1rem;
  background-color: var(--cds-danger-bg);
  color: var(--cds-danger-text);
  border-left: 6px solid var(--cds-danger);
}

/* "Outro": item fora da lista, com campo de texto embaixo */
.marcar--outro {
  border-style: dashed;
  color: var(--cds-text-secondary);
}

.campo-outro {
  padding: 0.75rem;
  background-color: var(--cds-warning-bg);
  border-left: 4px solid var(--cds-warning);
}

/* Campo com problema apontado pela conferência */
.com-erro {
  outline: 3px solid var(--cds-danger);
  outline-offset: 4px;
}

.aviso-rascunho {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem 1rem;
  margin: 0 0 1rem;
  padding: 0.75rem 1rem;
  background-color: var(--cds-info-bg);
  color: var(--cds-info-text);
  font-weight: 600;
}

/* Tela de conferir */
.lista-avisos {
  margin: 0 0 1rem;
  padding: 0.75rem 1rem 0.75rem 2rem;
  background-color: var(--cds-warning-bg);
  color: var(--cds-warning-text);
  border-left: 6px solid var(--cds-warning);
  font-weight: 600;
}

.lista-avisos li + li {
  margin-top: 0.5rem;
}

.resumo-conferir {
  display: grid;
  grid-template-columns: minmax(6.5rem, auto) 1fr;
  gap: 0.5rem 1rem;
  margin: 0 0 1rem;
}

.resumo-conferir dt {
  color: var(--cds-text-secondary);
  font-size: 0.9375rem;
}

.resumo-conferir dd {
  margin: 0;
  font-weight: 600;
  overflow-wrap: anywhere;
}

.botoes-conferir {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.lancamento--outro {
  border-left: 6px solid var(--cds-border-strong);
  opacity: 0.8;
}

.lancamento .botao + .botao {
  margin-top: 0.5rem;
}

/* Dois campos lado a lado com as caixas sempre alinhadas (L e kg). */
.par-campos {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.875rem;
  align-items: end;
}

.par-campos .campo-form__rotulo {
  min-height: 2.6em;
  display: flex;
  align-items: flex-end;
}

/* Etiqueta "fora do cadastro" na fila de aprovações */
.etiqueta--outro {
  background-color: var(--cds-warning-bg);
  color: var(--cds-warning-text);
  border: 1px solid var(--cds-warning);
}

.resolver-outro {
  margin: 0.75rem 0 0;
  padding: 0.75rem;
  background-color: var(--cds-warning-bg);
  border-left: 4px solid var(--cds-warning);
  display: grid;
  gap: 0.625rem;
}

.resolver-outro__titulo {
  margin: 0;
  font-weight: 700;
  color: var(--cds-warning-text);
}

.resolver-outro__linha {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: end;
}

.resolver-outro__linha .campo-form {
  flex: 1 1 10rem;
}

.resolver-outro--ok {
  background-color: var(--cds-success-bg);
  border-left-color: var(--cds-success);
}

.resolver-outro--ok .resolver-outro__titulo {
  color: var(--cds-success-text);
}

.confirmar-fora-do-comum {
  padding: 0.75rem;
  background-color: var(--cds-warning-bg);
  border-left: 6px solid var(--cds-warning);
  font-weight: 600;
}

/* Campo de PIN/senha com botão Mostrar/Esconder */
.entrada-com-botao {
  display: grid;
  grid-template-columns: 1fr auto;
  gap: 0.5rem;
  align-items: stretch;
}

.botao--revelar {
  width: auto;
  min-width: 6.25rem;
  padding: 0.5rem 0.875rem;
  white-space: nowrap;
}

/* Atalhos rápidos de data (Hoje / Ontem) */
.atalhos-data {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.5rem;
  margin-top: 0.25rem;
}

.atalhos-data .botao {
  width: 100%;
}

.botao--atalho-ativo {
  background-color: var(--cds-interactive-bg);
  border-color: var(--cds-interactive);
  color: var(--cds-info-text);
}

/* Prévia de dose por hectare ao preencher produto */
.produto__dica-dose {
  margin: 0;
  padding: 0.625rem 0.75rem;
  background-color: var(--cds-info-bg);
  color: var(--cds-info-text);
  border-left: 4px solid var(--cds-interactive);
  font-size: 0.9375rem;
  font-weight: 600;
}

.produto__dica-dose--alerta {
  background-color: var(--cds-warning-bg);
  color: var(--cds-warning-text);
  border-left-color: var(--cds-warning);
}

/* Chips de motivo rápido de recusa em /aprovacoes */
.motivos-rapidos {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
}

.motivo-chip {
  font-family: inherit;
  font-size: 0.9375rem;
  font-weight: 500;
  min-height: 2.5rem;
  padding: 0.375rem 0.75rem;
  background-color: var(--cds-layer-01);
  border: 1px solid var(--cds-border-strong);
  color: var(--cds-text-primary);
  cursor: pointer;
}

.motivo-chip:hover {
  background-color: var(--cds-danger-bg);
  border-color: var(--cds-danger);
  color: var(--cds-danger-text);
}

.motivo-chip:focus-visible {
  outline: 3px solid var(--cds-interactive);
  outline-offset: 2px;
}

/* Busca e estado vazio da fila de aprovações */
.barra-fila__busca {
  flex: 2 1 18rem;
}

.fila-vazia {
  border-left: 4px solid var(--cds-interactive);
}

.fila-vazia__titulo {
  margin: 0 0 0.25rem;
  font-size: 1.125rem;
  font-weight: 600;
  color: var(--cds-text-primary);
}

.fila-vazia__texto {
  margin: 0;
  font-size: 1rem;
  color: var(--cds-text-secondary);
}

/* Indicador visual de preenchimento no formulário do celular */
.progresso-form {
  margin: 0;
  padding: 0.75rem 1rem;
  background-color: var(--cds-layer-01);
  border: 1px solid var(--cds-border-subtle);
  border-left: 4px solid var(--cds-interactive);
  font-size: 1rem;
  font-weight: 600;
  color: var(--cds-text-primary);
}

.progresso-form--ok {
  background-color: var(--cds-success-bg);
  border-color: var(--cds-success);
  color: var(--cds-success-text);
}

.grupo--pronto {
  border-left-color: var(--cds-success);
}

/* Aviso imediato de chuva logo após aplicar */
.aviso-chuva {
  margin: 0;
  padding: 0.75rem 0.875rem;
  background-color: var(--cds-warning-bg);
  color: var(--cds-warning-text);
  border-left: 5px solid var(--cds-warning);
  font-size: 0.9375rem;
  font-weight: 600;
}

/* Filtros simples na tela Meus lançamentos */
.filtros-meus {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-bottom: 1rem;
}

.filtro-chip {
  font-family: inherit;
  font-size: 0.9375rem;
  font-weight: 600;
  min-height: 2.75rem;
  padding: 0.5rem 0.875rem;
  background-color: var(--cds-layer-01);
  border: 2px solid var(--cds-border-strong);
  color: var(--cds-text-primary);
  cursor: pointer;
}

.filtro-chip[aria-pressed="true"] {
  background-color: var(--cds-interactive);
  border-color: var(--cds-interactive);
  color: var(--cds-text-inverse);
}

.filtro-chip:focus-visible {
  outline: 3px solid var(--cds-interactive);
  outline-offset: 2px;
}

/* Indicador de sinal no topo do celular */
.topo__direita {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}

.topo__sinal {
  display: inline-flex;
  align-items: center;
  padding: 0.25rem 0.625rem;
  border-radius: 9999px;
  font-size: 0.875rem;
  font-weight: 700;
  border: 1px solid transparent;
}

.topo__sinal--online {
  background-color: var(--cds-success-bg);
  color: var(--cds-success-text);
  border-color: var(--cds-success);
}

.topo__sinal--offline {
  background-color: var(--cds-offline-bg);
  color: var(--cds-offline);
  border-color: var(--cds-offline);
}

@media (max-width: 26rem) {
  .par-campos {
    grid-template-columns: 1fr;
  }

  .par-campos .campo-form__rotulo {
    min-height: 0;
  }
}

/* Feedback tátil nítido sob sol forte e acessibilidade de movimento */
.botao:active,
.motivo-chip:active,
.filtro-chip:active {
  transform: translateY(1px);
  filter: brightness(0.92);
}

.marcar:active {
  background-color: var(--cds-layer-hover-01);
}

@media (prefers-reduced-motion: reduce) {
  *,
  *::before,
  *::after {
    animation-duration: 0.01ms !important;
    animation-iteration-count: 1 !important;
    transition-duration: 0.01ms !important;
    scroll-behavior: auto !important;
  }
}

/* Impressão limpa de aprovações para arquivo ou agrônomo */
@media print {
  .topo,
  .abas-admin,
  .barra-fila,
  .cartao__decisao,
  .menu-baixo,
  .botao {
    display: none !important;
  }

  body.campo {
    background-color: #ffffff;
    color: #000000;
    padding-bottom: 0;
  }

  .conteudo {
    max-width: none;
    padding: 0;
  }

  .cartao {
    break-inside: avoid;
    border-color: #999999;
  }
}

/* Tela de ajuda (celular e aprovações) */
.ajuda-bloco {
  margin-bottom: 1rem;
  display: grid;
  gap: 0.75rem;
}

.ajuda-bloco__titulo {
  margin: 0;
  font-size: 1.0625rem;
}

.ajuda-bloco__dica {
  margin: 0;
  color: var(--cds-text-secondary);
  font-size: 0.9375rem;
}

.ajuda-faq {
  display: grid;
  gap: 0.5rem;
}

.ajuda-faq__item {
  border: 1px solid var(--cds-border-subtle);
  background-color: var(--cds-layer-02);
  padding: 0.625rem 0.75rem;
}

.ajuda-faq__pergunta {
  cursor: pointer;
  font-weight: 600;
  min-height: 2.25rem;
  display: list-item;
}

.ajuda-faq__resposta {
  margin: 0.5rem 0 0;
  color: var(--cds-text-primary);
  line-height: 1.45;
}

.ajuda-conversa {
  display: grid;
  gap: 0.625rem;
}

.ajuda-conversa:empty {
  display: none;
}

.ajuda-msg {
  padding: 0.625rem 0.875rem;
  border-left: 4px solid var(--cds-border-strong);
  background-color: var(--cds-layer-02);
}

.ajuda-msg--eu {
  border-left-color: var(--cds-interactive);
}

.ajuda-msg--ia {
  border-left-color: var(--cds-success);
}

.ajuda-msg__rotulo {
  display: block;
  font-size: 0.8125rem;
  color: var(--cds-text-secondary);
  margin-bottom: 0.25rem;
}

.ajuda-msg__texto {
  margin: 0;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
  line-height: 1.45;
}

.ajuda-acoes {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}
''';
