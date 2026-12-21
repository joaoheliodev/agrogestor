/// Visual das telas do celular e de aprovações (`/campo.css`).
///
/// Identidade visual "placa de talhão": fundo claro calmo para leitura sob sol
/// forte, letra Atkinson Hyperlegible Next servida localmente (OFL), alvos de
/// toque de pelo menos 56 px no celular, bordas de 1 px com raio de 8 px e um
/// único elemento forte — a placa verde-escura do serviço e do talhão.
const estiloCampo = r'''
@font-face {
  font-family: 'Atkinson Hyperlegible Next';
  font-style: normal;
  font-display: swap;
  font-weight: 400;
  src: url('/assets/fonts/atkinson-hyperlegible-next-latin-ext-400-normal.woff2') format('woff2');
  unicode-range: U+0100-02BA,U+02BD-02C5,U+02C7-02CC,U+02CE-02D7,U+02DD-02FF,U+0304,U+0308,U+0329,U+1D00-1DBF,U+1E00-1E9F,U+1EF2-1EFF,U+2020,U+20A0-20AB,U+20AD-20C0,U+2113,U+2C60-2C7F,U+A720-A7FF;
}

@font-face {
  font-family: 'Atkinson Hyperlegible Next';
  font-style: normal;
  font-display: swap;
  font-weight: 400;
  src: url('/assets/fonts/atkinson-hyperlegible-next-latin-400-normal.woff2') format('woff2');
  unicode-range: U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+0304,U+0308,U+0329,U+2000-206F,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD;
}

@font-face {
  font-family: 'Atkinson Hyperlegible Next';
  font-style: normal;
  font-display: swap;
  font-weight: 700;
  src: url('/assets/fonts/atkinson-hyperlegible-next-latin-ext-700-normal.woff2') format('woff2');
  unicode-range: U+0100-02BA,U+02BD-02C5,U+02C7-02CC,U+02CE-02D7,U+02DD-02FF,U+0304,U+0308,U+0329,U+1D00-1DBF,U+1E00-1E9F,U+1EF2-1EFF,U+2020,U+20A0-20AB,U+20AD-20C0,U+2113,U+2C60-2C7F,U+A720-A7FF;
}

@font-face {
  font-family: 'Atkinson Hyperlegible Next';
  font-style: normal;
  font-display: swap;
  font-weight: 700;
  src: url('/assets/fonts/atkinson-hyperlegible-next-latin-700-normal.woff2') format('woff2');
  unicode-range: U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+0304,U+0308,U+0329,U+2000-206F,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD;
}

@font-face {
  font-family: 'IBM Plex Mono';
  font-style: normal;
  font-display: swap;
  font-weight: 400;
  src: url('/assets/fonts/ibm-plex-mono-latin-ext-400-normal.woff2') format('woff2');
  unicode-range: U+0100-02BA,U+02BD-02C5,U+02C7-02CC,U+02CE-02D7,U+02DD-02FF,U+0304,U+0308,U+0329,U+1D00-1DBF,U+1E00-1E9F,U+1EF2-1EFF,U+2020,U+20A0-20AB,U+20AD-20C4,U+2113,U+2C60-2C7F,U+A720-A7FF;
}

@font-face {
  font-family: 'IBM Plex Mono';
  font-style: normal;
  font-display: swap;
  font-weight: 400;
  src: url('/assets/fonts/ibm-plex-mono-latin-400-normal.woff2') format('woff2');
  unicode-range: U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+0304,U+0308,U+0329,U+2000-206F,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD;
}

/* Tokens "placa de talhão" — hex para navegador antigo, OKLCH quando suportado */
:root {
  --sa-fundo: #f3f8f4; /* oklch(0.975 0.008 150) */
  --sa-superficie: #fcfefc; /* oklch(0.995 0.004 150) */
  --sa-superficie-suave: #edf3ee; /* oklch(0.955 0.010 150) */
  --sa-borda: #cdd3cd; /* oklch(0.86 0.01 150) */
  --sa-borda-forte: #6a756b; /* oklch(0.55 0.02 150) */
  --sa-tinta: #19221a; /* oklch(0.24 0.02 150) */
  --sa-tinta-secundaria: #4e594f; /* oklch(0.45 0.02 150) */
  --sa-placa: #17552e; /* oklch(0.40 0.09 152) */
  --sa-placa-hover: #0a4723; /* oklch(0.35 0.085 152) */
  --sa-placa-suave: #e0f0e3; /* oklch(0.94 0.025 152) */
  --sa-texto-placa: #ffffff;
  --sa-pendente: #e7bf4a; /* oklch(0.82 0.14 90) */
  --sa-pendente-fundo: #fbeec9; /* oklch(0.95 0.05 90) */
  --sa-pendente-texto: #2d220b; /* oklch(0.26 0.04 85) */
  --sa-erro: #a83634; /* oklch(0.50 0.15 25) */
  --sa-erro-hover: #942124; /* oklch(0.44 0.15 25) */
  --sa-erro-fundo: #ffe7e4; /* oklch(0.95 0.03 25) */
  --sa-erro-texto: #651818; /* oklch(0.34 0.11 25) */
  --sa-aprovado: #397949; /* oklch(0.52 0.10 150) */
  --sa-aprovado-fundo: #def1e1; /* oklch(0.94 0.03 150) */
  --sa-aprovado-texto: #133c1f; /* oklch(0.32 0.07 150) */
  --sa-raio: 0.5rem;

  /* Mapeamento de compatibilidade para as regras das telas existentes */
  --cds-background: var(--sa-fundo);
  --cds-layer-01: var(--sa-superficie);
  --cds-layer-02: var(--sa-superficie-suave);
  --cds-layer-accent-01: #e4ebe5;
  --cds-layer-hover-01: #e6eee7;
  --cds-shell-bg: var(--sa-superficie);
  --cds-shell-layer: var(--sa-superficie-suave);
  --cds-shell-border: var(--sa-borda);
  --cds-shell-text: var(--sa-tinta);
  --cds-shell-text-muted: var(--sa-tinta-secundaria);
  --cds-text-primary: var(--sa-tinta);
  --cds-text-secondary: var(--sa-tinta-secundaria);
  --cds-text-inverse: var(--sa-texto-placa);
  --cds-border-subtle: var(--sa-borda);
  --cds-border-strong: var(--sa-borda-forte);
  --cds-interactive: var(--sa-placa);
  --cds-interactive-hover: var(--sa-placa-hover);
  --cds-interactive-bg: var(--sa-placa-suave);
  --cds-danger: var(--sa-erro);
  --cds-danger-hover: var(--sa-erro-hover);
  --cds-danger-bg: var(--sa-erro-fundo);
  --cds-danger-text: var(--sa-erro-texto);
  --cds-success: var(--sa-aprovado);
  --cds-success-bg: var(--sa-aprovado-fundo);
  --cds-success-text: var(--sa-aprovado-texto);
  --cds-warning: var(--sa-pendente);
  --cds-warning-bg: var(--sa-pendente-fundo);
  --cds-warning-text: var(--sa-pendente-texto);
  --cds-offline: #8a4b00;
  --cds-offline-bg: var(--sa-pendente-fundo);
  --cds-info-bg: var(--sa-placa-suave);
  --cds-info-text: var(--sa-tinta);
}

@supports (color: oklch(0 0 0)) {
  :root {
    --sa-fundo: oklch(0.975 0.008 150); /* #f3f8f4 */
    --sa-superficie: oklch(0.995 0.004 150); /* #fcfefc */
    --sa-superficie-suave: oklch(0.955 0.010 150); /* #edf3ee */
    --sa-borda: oklch(0.86 0.01 150); /* #cdd3cd */
    --sa-borda-forte: oklch(0.55 0.02 150); /* #6a756b */
    --sa-tinta: oklch(0.24 0.02 150); /* #19221a */
    --sa-tinta-secundaria: oklch(0.45 0.02 150); /* #4e594f */
    --sa-placa: oklch(0.40 0.09 152); /* #17552e */
    --sa-placa-hover: oklch(0.35 0.085 152); /* #0a4723 */
    --sa-placa-suave: oklch(0.94 0.025 152); /* #e0f0e3 */
    --sa-pendente: oklch(0.82 0.14 90); /* #e7bf4a */
    --sa-pendente-fundo: oklch(0.95 0.05 90); /* #fbeec9 */
    --sa-pendente-texto: oklch(0.26 0.04 85); /* #2d220b */
    --sa-erro: oklch(0.50 0.15 25); /* #a83634 */
    --sa-erro-hover: oklch(0.44 0.15 25); /* #942124 */
    --sa-erro-fundo: oklch(0.95 0.03 25); /* #ffe7e4 */
    --sa-erro-texto: oklch(0.34 0.11 25); /* #651818 */
    --sa-aprovado: oklch(0.52 0.10 150); /* #397949 */
    --sa-aprovado-fundo: oklch(0.94 0.03 150); /* #def1e1 */
    --sa-aprovado-texto: oklch(0.32 0.07 150); /* #133c1f */
  }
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
  font-family: 'Atkinson Hyperlegible Next', system-ui, -apple-system, 'Segoe UI', sans-serif;
  font-size: 1.125rem; /* 18px no celular */
  line-height: 1.45;
  color: var(--sa-tinta);
  background-color: var(--sa-fundo);
  padding-bottom: calc(6rem + env(safe-area-inset-bottom, 0px));
}

body.campo--admin {
  font-size: 1rem; /* 16px no painel de aprovações */
  padding-bottom: 3rem;
}

/* Cabeçalho calmo no tema claro */
.topo {
  background-color: var(--sa-superficie);
  color: var(--sa-tinta);
  border-bottom: 1px solid var(--sa-borda);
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
  font-size: 0.9375rem;
  font-weight: 700;
  color: var(--sa-tinta-secundaria);
}

.topo__titulo {
  margin: 0;
  font-size: 1.375rem;
  font-weight: 700;
  line-height: 1.2;
  color: var(--sa-tinta);
}

.topo__usuario {
  margin: 0;
  padding: 0.375rem 0.875rem;
  background-color: var(--sa-superficie-suave);
  border: 1px solid var(--sa-borda);
  color: var(--sa-tinta);
  font-size: 0.9375rem;
  font-weight: 700;
  border-radius: var(--sa-raio);
}

/* Placa de talhão — único elemento visual forte */
.placa-talhao {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  padding: 1rem 1.125rem;
  background-color: var(--sa-placa);
  color: var(--sa-texto-placa);
  border-radius: var(--sa-raio);
  border: 1px solid var(--sa-placa);
}

.placa-talhao__etiqueta {
  font-size: 0.875rem;
  font-weight: 400;
  color: rgba(255, 255, 255, 0.9);
}

.placa-talhao__titulo {
  margin: 0;
  font-size: 1.375rem;
  font-weight: 700;
  line-height: 1.2;
  color: var(--sa-texto-placa);
}

.placa-talhao__local {
  font-size: 1rem;
  font-weight: 400;
  line-height: 1.35;
  color: rgba(255, 255, 255, 0.94);
  font-variant-numeric: tabular-nums;
}

#placa-conferir {
  margin-bottom: 1rem;
}

/* Avisos de fila pendente e sem sinal */
.aviso {
  max-width: 34rem;
  margin: 0 auto;
  padding: 0.875rem 1rem;
  color: var(--sa-tinta);
  font-size: 1rem;
  font-weight: 700;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  border-top: 1px solid var(--sa-borda);
  border-left: 4px solid var(--sa-pendente);
}

.aviso--fila {
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border-left-color: var(--sa-pendente);
}

.aviso--offline {
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border-left-color: var(--sa-offline);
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

/* Mensagem de feedback manipulada por script (apenas textContent) */
.mensagem {
  margin: 0 0 1rem;
  padding: 1rem;
  background-color: var(--sa-placa-suave);
  color: var(--sa-tinta);
  border: 1px solid var(--sa-placa);
  border-left: 5px solid var(--sa-placa);
  border-radius: var(--sa-raio);
  font-size: 1.0625rem;
  font-weight: 700;
}

.mensagem--erro {
  position: sticky;
  top: 0;
  z-index: 400;
  background-color: var(--sa-erro-fundo);
  color: var(--sa-erro-texto);
  border-color: var(--sa-erro);
}

.erro-bloco {
  margin: 0 0 0.75rem;
  padding: 0.75rem 0.875rem;
  background-color: var(--sa-erro-fundo);
  color: var(--sa-erro-texto);
  border: 1px solid var(--sa-erro);
  border-left: 5px solid var(--sa-erro);
  border-radius: var(--sa-raio);
  font-size: 1rem;
  font-weight: 700;
}

.mensagem--ok {
  background-color: var(--sa-aprovado-fundo);
  color: var(--sa-aprovado-texto);
  border-color: var(--sa-aprovado);
}

/* Cabeçalho da Tela e Blocos */
.tela__cabecalho {
  margin-bottom: 1rem;
}

.tela__titulo {
  margin: 0 0 0.25rem;
  font-size: 1.5rem;
  font-weight: 700;
  line-height: 1.25;
  color: var(--sa-tinta);
}

.tela__subtitulo {
  margin: 0;
  font-size: 1rem;
  color: var(--sa-tinta-secundaria);
}

.painel-bloco {
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  padding: 1.125rem;
}

.painel-bloco--estreito {
  max-width: 30rem;
}

/* Formulários e Entradas (Toque >= 56px no celular, letra >= 18px) */
.formulario {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.formulario__ajuda {
  margin: 0;
  font-size: 1.0625rem;
  color: var(--sa-tinta);
}

.campo-form {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  min-width: 0;
}

.campo-form__rotulo {
  font-size: 1rem;
  font-weight: 700;
  color: var(--sa-tinta);
}

.campo-form__dica {
  font-size: 0.9375rem;
  color: var(--sa-tinta-secundaria);
}

.campo-form__entrada {
  font-family: inherit;
  font-size: 1.125rem;
  line-height: 1.35;
  color: var(--sa-tinta);
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  padding: 0.75rem 0.875rem;
  min-height: 3.5rem; /* 56px */
  width: 100%;
  appearance: auto;
}

body.campo--admin .campo-form__entrada {
  font-size: 1rem;
  min-height: 3rem;
}

.campo-form__entrada--mono {
  font-variant-numeric: tabular-nums;
}

#pin.campo-form__entrada--mono,
#cad-trab-pin.campo-form__entrada--mono,
#trocar-pin-novo.campo-form__entrada--mono {
  font-family: 'IBM Plex Mono', ui-monospace, SFMono-Regular, monospace;
  letter-spacing: 0.08em;
}

.campo-form__entrada:focus {
  outline: 3px solid var(--sa-placa);
  outline-offset: -1px;
  border-color: var(--sa-placa);
}

.grupo {
  margin: 0;
  padding: 1rem;
  min-width: 0;
  max-width: 100%;
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
}

.grupo__titulo {
  font-size: 1.125rem;
  font-weight: 700;
  color: var(--sa-tinta);
  padding: 0 0.375rem;
}

/* Checkboxes de Talhão e listas amplas */
.lista-marcar {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.marcar {
  display: flex;
  align-items: center;
  gap: 0.875rem;
  min-height: 3.5rem; /* 56px */
  padding: 0.625rem 0.875rem;
  background-color: var(--sa-superficie-suave);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  font-size: 1.0625rem;
  font-weight: 400;
  color: var(--sa-tinta);
  cursor: pointer;
  transition: transform 120ms ease, opacity 120ms ease;
}

.marcar:has(input:checked) {
  background-color: var(--sa-placa-suave);
  border-color: var(--sa-placa);
  font-weight: 700;
}

.marcar input {
  width: 1.5rem;
  height: 1.5rem;
  flex: 0 0 auto;
  accent-color: var(--sa-placa);
}

/* Botões (Toque >= 56px no celular) */
.lista-botoes {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.botao {
  font-family: inherit;
  font-size: 1.0625rem;
  font-weight: 700;
  line-height: 1.25;
  min-height: 3.5rem; /* 56px */
  padding: 0.75rem 1.25rem;
  border: 1px solid var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie);
  color: var(--sa-tinta);
  cursor: pointer;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  text-align: center;
  width: 100%;
  transition: transform 120ms ease, opacity 120ms ease;
}

body.campo--admin .botao {
  min-height: 3rem;
}

.botao:hover {
  background-color: var(--sa-superficie-suave);
}

.botao:focus-visible {
  outline: 3px solid var(--sa-placa);
  outline-offset: 2px;
}

.botao--principal {
  background-color: var(--sa-placa);
  border-color: var(--sa-placa);
  color: var(--sa-texto-placa);
}

.botao--principal:hover {
  background-color: var(--sa-placa-hover);
  border-color: var(--sa-placa-hover);
}

.botao--secundario {
  background-color: var(--sa-superficie);
  border-color: var(--sa-borda-forte);
  color: var(--sa-tinta);
}

.botao--grande {
  min-height: 4rem;
  font-size: 1.1875rem;
  justify-content: space-between;
  text-align: left;
  border: 1px solid var(--sa-borda);
  border-left: 4px solid var(--sa-placa);
  padding: 1rem 1.25rem;
}

.botao--grande::after {
  content: '›';
  font-size: 1.5rem;
  line-height: 1;
  color: var(--sa-placa);
  margin-left: 0.75rem;
}

.botao--perigo {
  background-color: var(--sa-superficie);
  border-color: var(--sa-erro);
  color: var(--sa-erro);
}

.botao--perigo:hover {
  background-color: var(--sa-erro);
  color: var(--sa-texto-placa);
}

/* Produtos no formulário do celular (1 coluna no celular) */
.produto {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  padding: 0.875rem;
  background-color: var(--sa-superficie-suave);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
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

/* Barra fixa inferior do celular (tema claro, ícones Tabler) */
.menu-baixo {
  position: fixed;
  left: 0;
  right: 0;
  bottom: 0;
  z-index: 500;
  display: grid;
  grid-auto-flow: column;
  grid-auto-columns: 1fr;
  background-color: var(--sa-superficie);
  border-top: 1px solid var(--sa-borda);
  box-shadow: 0 -2px 10px rgba(25, 34, 26, 0.08);
  padding-bottom: env(safe-area-inset-bottom, 0px);
}

.botao--menu {
  border: 0;
  border-top: 3px solid transparent;
  border-right: 1px solid var(--sa-borda);
  border-radius: 0;
  min-height: 4rem;
  padding: 0.5rem 0.25rem;
  background-color: var(--sa-superficie);
  color: var(--sa-tinta-secundaria);
  font-size: 0.9375rem;
  font-weight: 700;
  display: inline-flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 0.1875rem;
}

.botao--menu:last-child {
  border-right: 0;
}

.botao--menu:hover {
  background-color: var(--sa-superficie-suave);
  color: var(--sa-tinta);
}

.botao--ativo {
  background-color: var(--sa-placa-suave);
  color: var(--sa-tinta);
  border-top-color: var(--sa-placa);
}

.icone-tabler {
  width: 1.375rem;
  height: 1.375rem;
  flex-shrink: 0;
}

/* Lista "Meus lançamentos" + Estados com cor e texto */
.lista-lancamentos {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
}

.lancamento {
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda);
  border-left: 5px solid var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  padding: 1rem;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.lancamento__situacao {
  display: inline-block;
  align-self: flex-start;
  padding: 0.25rem 0.75rem;
  border-radius: var(--sa-raio);
  font-size: 0.9375rem;
  font-weight: 700;
  border: 1px solid var(--sa-borda);
  background-color: var(--sa-superficie-suave);
  color: var(--sa-tinta);
}

.lancamento__texto {
  margin: 0;
  font-size: 1.0625rem;
  font-weight: 700;
  color: var(--sa-tinta);
  font-variant-numeric: tabular-nums;
}

.lancamento__detalhe {
  margin: 0;
  font-size: 0.9375rem;
  color: var(--sa-tinta-secundaria);
  font-variant-numeric: tabular-nums;
}

.lancamento--guardado {
  border-left-color: var(--sa-pendente);
}
.lancamento--guardado .lancamento__situacao {
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border-color: var(--sa-pendente);
}

.lancamento--pendente {
  border-left-color: var(--sa-pendente);
}
.lancamento--pendente .lancamento__situacao {
  background-color: var(--sa-pendente);
  color: var(--sa-tinta);
  border-color: var(--sa-pendente);
}

.lancamento--aprovado {
  border-left-color: var(--sa-aprovado);
}
.lancamento--aprovado .lancamento__situacao {
  background-color: var(--sa-aprovado-fundo);
  color: var(--sa-aprovado-texto);
  border-color: var(--sa-aprovado);
}

.lancamento--recusado {
  border-left-color: var(--sa-erro);
}
.lancamento--recusado .lancamento__situacao {
  background-color: var(--sa-erro-fundo);
  color: var(--sa-erro-texto);
  border-color: var(--sa-erro);
}

.lancamento--erro {
  background-color: var(--sa-erro-fundo);
  border-left-color: var(--sa-erro);
}
.lancamento--erro .lancamento__situacao {
  background-color: var(--sa-erro);
  color: var(--sa-texto-placa);
  border-color: var(--sa-erro);
}
.lancamento--erro .lancamento__detalhe {
  color: var(--sa-erro-texto);
  font-weight: 700;
}

/* Tela de Aprovações (/aprovacoes) */
.barra {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem 1rem;
  align-items: flex-end;
}

.barra-fila {
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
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
  background-color: var(--sa-placa-suave);
  color: var(--sa-tinta);
  border: 1px solid var(--sa-placa);
  border-radius: var(--sa-raio);
  font-size: 0.9375rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
}

.lista-cartoes {
  display: flex;
  flex-direction: column;
  gap: 1.25rem;
}

.cartao {
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  padding: 1.125rem;
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.cartao--pendente {
  border-color: var(--sa-borda);
}

.cartao--aprovado {
  border-color: var(--sa-aprovado);
}

.cartao--recusado {
  border-color: var(--sa-erro);
}

.cartao--guardado {
  border-color: var(--sa-pendente);
}

.cartao--erro {
  border-color: var(--sa-erro);
  background-color: var(--sa-erro-fundo);
}

.cartao__topo {
  display: flex;
  flex-wrap: wrap;
  flex-direction: row;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem 1rem;
}

.cartao__titulo {
  margin: 0;
  font-size: 1.1875rem;
  font-weight: 700;
  color: var(--sa-tinta);
}

.cartao__topo.placa-talhao .cartao__titulo {
  color: var(--sa-texto-placa);
  font-size: 1.25rem;
}

.etiqueta {
  display: inline-flex;
  align-items: center;
  padding: 0.25rem 0.75rem;
  border-radius: var(--sa-raio);
  border: 1px solid var(--sa-borda);
  background-color: var(--sa-superficie);
  color: var(--sa-tinta);
  font-size: 0.9375rem;
  font-weight: 700;
  text-transform: capitalize;
  font-variant-numeric: tabular-nums;
}

.cartao--pendente .etiqueta {
  background-color: var(--sa-pendente);
  color: var(--sa-tinta);
  border-color: var(--sa-pendente);
}

.cartao--aprovado .etiqueta {
  background-color: var(--sa-aprovado-fundo);
  color: var(--sa-aprovado-texto);
  border-color: var(--sa-aprovado);
}

.cartao--recusado .etiqueta {
  background-color: var(--sa-erro-fundo);
  color: var(--sa-erro-texto);
  border-color: var(--sa-erro);
}

.cartao--guardado .etiqueta {
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border-color: var(--sa-pendente);
}

.cartao--erro .etiqueta {
  background-color: var(--sa-erro);
  color: var(--sa-texto-placa);
  border-color: var(--sa-erro);
}

.cartao__dados {
  margin: 0;
  display: grid;
  grid-template-columns: 1fr;
  gap: 0.375rem 1.25rem;
}

.cartao__dados dt {
  font-size: 0.9375rem;
  font-weight: 700;
  color: var(--sa-tinta-secundaria);
}

.cartao__dados dd {
  margin: 0 0 0.5rem;
  font-size: 1rem;
  color: var(--sa-tinta);
  font-variant-numeric: tabular-nums;
}

@media (min-width: 44rem) {
  .cartao__dados {
    grid-template-columns: minmax(10rem, max-content) 1fr;
    gap: 0.5rem 1.5rem;
  }

  .cartao__dados dt,
  .cartao__dados dd {
    margin: 0;
    padding-bottom: 0.5rem;
    border-bottom: 1px solid var(--sa-borda);
  }
}

.cartao__talhoes {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(15rem, 1fr));
  gap: 0.625rem;
}

/* Tabela na fila de aprovações */
.tabela-scroll {
  overflow-x: auto;
  max-width: 100%;
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie);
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
  border-bottom: 1px solid var(--sa-borda);
  font-size: 0.9375rem;
  font-variant-numeric: tabular-nums;
}

.tabela thead th {
  background-color: var(--sa-superficie-suave);
  color: var(--sa-tinta);
  font-weight: 700;
  border-bottom: 1px solid var(--sa-borda-forte);
  white-space: nowrap;
}

.linha-produto__dose {
  font-variant-numeric: tabular-nums;
  font-weight: 700;
  color: var(--sa-tinta);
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
  background-color: var(--sa-superficie-suave);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  padding: 1rem;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 0.875rem;
}

.decisao-bloco--aprovar {
  border-top: 3px solid var(--sa-placa);
}

.decisao-bloco--recusar {
  border-top: 3px solid var(--sa-erro);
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
  background-color: var(--sa-superficie);
  border-color: var(--sa-borda-forte);
  color: var(--sa-tinta);
}

.botao--topo:hover {
  background-color: var(--sa-superficie-suave);
  color: var(--sa-tinta);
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
  min-height: 3.5rem; /* 56px no celular */
  padding: 0.625rem 1rem;
  font-size: 1rem;
}

body.campo--admin .botao--compacto {
  min-height: 2.75rem;
}

.resumo-selecao {
  margin: 0;
  padding: 0.625rem 0.875rem;
  background-color: var(--sa-placa-suave);
  color: var(--sa-tinta);
  border-left: 4px solid var(--sa-placa);
  border-radius: var(--sa-raio);
  font-size: 1rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
}

.aviso-vazio {
  margin: 0;
  padding: 0.875rem 1rem;
  background-color: var(--sa-superficie-suave);
  border: 1px dashed var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  color: var(--sa-tinta-secundaria);
  font-size: 1rem;
}

/* Abas da administração */
.abas-admin {
  display: flex;
  flex-wrap: wrap;
  gap: 0;
  margin-bottom: 1.25rem;
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie);
  overflow: hidden;
}

.aba-admin {
  font-family: inherit;
  font-size: 1rem;
  font-weight: 700;
  min-height: 3.25rem;
  padding: 0.75rem 1.5rem;
  border: 0;
  border-bottom: 3px solid transparent;
  background-color: transparent;
  color: var(--sa-tinta-secundaria);
  cursor: pointer;
  transition: transform 120ms ease, opacity 120ms ease;
}

.aba-admin:hover {
  background-color: var(--sa-superficie-suave);
  color: var(--sa-tinta);
}

.aba-admin--ativa {
  color: var(--sa-tinta);
  border-bottom-color: var(--sa-placa);
  background-color: var(--sa-placa-suave);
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
  background-color: var(--sa-superficie-suave);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  padding: 0.75rem;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.grupo-area__titulo {
  margin: 0;
  font-size: 1rem;
  font-weight: 700;
  color: var(--sa-tinta);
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
}

.cartao-cadastro__topo {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  padding-bottom: 0.5rem;
  border-bottom: 1px solid var(--sa-borda);
}

.lista-itens-cadastro {
  list-style: none;
  margin: 0;
  padding: 0;
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie-suave);
  max-height: 14rem;
  overflow-y: auto;
}

.item-cadastro {
  padding: 0.5rem 0.75rem;
  font-size: 0.9375rem;
  color: var(--sa-tinta);
  border-bottom: 1px solid var(--sa-borda);
  font-variant-numeric: tabular-nums;
}

.item-cadastro:last-child {
  border-bottom: 0;
}

.item-cadastro--vazio {
  color: var(--sa-tinta-secundaria);
}

[hidden] { display: none !important; }

/* Alertas de PIN errado na fila do administrador */
.aviso--alerta {
  max-width: none;
  margin: 0 0 1rem;
  background-color: var(--sa-erro-fundo);
  color: var(--sa-erro-texto);
  border: 1px solid var(--sa-erro);
  border-left: 5px solid var(--sa-erro);
  border-radius: var(--sa-raio);
}

/* "Outro": item fora da lista, com campo de texto embaixo */
.marcar--outro {
  border-style: dashed;
  color: var(--sa-tinta-secundaria);
}

.campo-outro {
  padding: 0.75rem;
  background-color: var(--sa-pendente-fundo);
  border: 1px solid var(--sa-pendente);
  border-left: 4px solid var(--sa-pendente);
  border-radius: var(--sa-raio);
}

/* Campo com problema apontado pela conferência */
.com-erro {
  outline: 3px solid var(--sa-erro);
  outline-offset: 3px;
}

.aviso-rascunho {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem 1rem;
  margin: 0 0 1rem;
  padding: 0.75rem 1rem;
  background-color: var(--sa-placa-suave);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  color: var(--sa-tinta);
  font-weight: 700;
}

/* Tela de conferir */
.lista-avisos {
  margin: 0 0 1rem;
  padding: 0.75rem 1rem 0.75rem 2rem;
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border: 1px solid var(--sa-pendente);
  border-left: 5px solid var(--sa-pendente);
  border-radius: var(--sa-raio);
  font-weight: 700;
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
  color: var(--sa-tinta-secundaria);
  font-size: 0.9375rem;
}

.resumo-conferir dd {
  margin: 0;
  font-weight: 700;
  overflow-wrap: anywhere;
  font-variant-numeric: tabular-nums;
}

.botoes-conferir {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.lancamento--outro {
  border-left: 5px solid var(--sa-borda-forte);
  opacity: 0.85;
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
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border: 1px solid var(--sa-pendente);
}

.resolver-outro {
  margin: 0.75rem 0 0;
  padding: 0.75rem;
  background-color: var(--sa-pendente-fundo);
  border: 1px solid var(--sa-pendente);
  border-left: 4px solid var(--sa-pendente);
  border-radius: var(--sa-raio);
  display: grid;
  gap: 0.625rem;
}

.resolver-outro__titulo {
  margin: 0;
  font-weight: 700;
  color: var(--sa-pendente-texto);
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
  background-color: var(--sa-aprovado-fundo);
  border-color: var(--sa-aprovado);
  border-left-color: var(--sa-aprovado);
}

.resolver-outro--ok .resolver-outro__titulo {
  color: var(--sa-aprovado-texto);
}

.confirmar-fora-do-comum {
  padding: 0.75rem;
  background-color: var(--sa-pendente-fundo);
  border: 1px solid var(--sa-pendente);
  border-left: 5px solid var(--sa-pendente);
  border-radius: var(--sa-raio);
  font-weight: 700;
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
  background-color: var(--sa-placa-suave);
  border-color: var(--sa-placa);
  color: var(--sa-tinta);
}

/* Prévia de dose por hectare ao preencher produto */
.produto__dica-dose {
  margin: 0;
  padding: 0.625rem 0.75rem;
  background-color: var(--sa-placa-suave);
  color: var(--sa-tinta);
  border-left: 4px solid var(--sa-placa);
  border-radius: var(--sa-raio);
  font-size: 0.9375rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
}

.produto__dica-dose--alerta {
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border-left-color: var(--sa-pendente);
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
  font-weight: 400;
  min-height: 2.75rem;
  padding: 0.375rem 0.75rem;
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  color: var(--sa-tinta);
  cursor: pointer;
  transition: transform 120ms ease, opacity 120ms ease;
}

.motivo-chip:hover {
  background-color: var(--sa-erro-fundo);
  border-color: var(--sa-erro);
  color: var(--sa-erro-texto);
}

.motivo-chip:focus-visible {
  outline: 3px solid var(--sa-placa);
  outline-offset: 2px;
}

/* Busca e estado vazio da fila de aprovações */
.barra-fila__busca {
  flex: 2 1 18rem;
}

.fila-vazia {
  border-color: var(--sa-borda);
}

.fila-vazia__titulo {
  margin: 0 0 0.25rem;
  font-size: 1.125rem;
  font-weight: 700;
  color: var(--sa-tinta);
}

.fila-vazia__texto {
  margin: 0;
  font-size: 1rem;
  color: var(--sa-tinta-secundaria);
}

/* Indicador de preenchimento no formulário do celular */
.progresso-form {
  margin: 0;
  padding: 0.75rem 1rem;
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  font-size: 1rem;
  font-weight: 700;
  color: var(--sa-tinta);
  font-variant-numeric: tabular-nums;
}

.progresso-form--ok {
  background-color: var(--sa-aprovado-fundo);
  border-color: var(--sa-aprovado);
  color: var(--sa-aprovado-texto);
}

.grupo--pronto {
  border-color: var(--sa-aprovado);
}

/* Aviso imediato de chuva logo após aplicar */
.aviso-chuva {
  margin: 0;
  padding: 0.75rem 0.875rem;
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border: 1px solid var(--sa-pendente);
  border-left: 5px solid var(--sa-pendente);
  border-radius: var(--sa-raio);
  font-size: 0.9375rem;
  font-weight: 700;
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
  font-weight: 700;
  min-height: 3.5rem; /* 56px no celular */
  padding: 0.5rem 0.875rem;
  background-color: var(--sa-superficie);
  border: 1px solid var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  color: var(--sa-tinta);
  cursor: pointer;
  transition: transform 120ms ease, opacity 120ms ease;
}

.filtro-chip[aria-pressed="true"] {
  background-color: var(--sa-placa);
  border-color: var(--sa-placa);
  color: var(--sa-texto-placa);
}

.filtro-chip:focus-visible {
  outline: 3px solid var(--sa-placa);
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
  border-radius: var(--sa-raio);
  font-size: 0.875rem;
  font-weight: 700;
  border: 1px solid transparent;
}

.topo__sinal--online {
  background-color: var(--sa-aprovado-fundo);
  color: var(--sa-aprovado-texto);
  border-color: var(--sa-aprovado);
}

.topo__sinal--offline {
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border-color: var(--sa-pendente);
}

@media (max-width: 26rem) {
  .par-campos {
    grid-template-columns: 1fr;
  }

  .par-campos .campo-form__rotulo {
    min-height: 0;
  }
}

/* Feedback tátil curto (120 ms) apenas em resposta a toque */
.botao:active,
.motivo-chip:active,
.filtro-chip:active {
  transform: scale(0.985);
  opacity: 0.92;
}

.marcar:active {
  background-color: var(--sa-placa-suave);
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
  font-size: 1.125rem;
  font-weight: 700;
}

.ajuda-bloco__dica {
  margin: 0;
  color: var(--sa-tinta-secundaria);
  font-size: 0.9375rem;
}

.ajuda-faq {
  display: grid;
  gap: 0.5rem;
}

.ajuda-faq__item {
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie-suave);
  padding: 0.625rem 0.75rem;
}

.ajuda-faq__pergunta {
  cursor: pointer;
  font-weight: 700;
  min-height: 3.5rem;
  display: list-item;
  align-content: center;
}

.ajuda-faq__resposta {
  margin: 0.5rem 0 0;
  color: var(--sa-tinta);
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
  border: 1px solid var(--sa-borda);
  border-left: 4px solid var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie-suave);
}

.ajuda-msg--eu {
  border-left-color: var(--sa-placa);
}

.ajuda-msg--ia {
  border-left-color: var(--sa-aprovado);
}

.ajuda-msg__rotulo {
  display: block;
  font-size: 0.875rem;
  color: var(--sa-tinta-secundaria);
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

/* Cartões de serviço ("O que você fez?") */
.servicos-categorias {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.servico-grupo {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.servico-grupo__titulo {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 700;
  color: var(--sa-tinta-secundaria);
}

.servico-grade {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(9.5rem, 1fr));
  gap: 0.625rem;
}

.servico-cartao {
  font-family: inherit;
  min-height: 4.5rem;
  padding: 0.75rem 0.875rem;
  border: 1px solid var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie-suave);
  color: var(--sa-tinta);
  font-size: 1rem;
  font-weight: 700;
  line-height: 1.25;
  text-align: left;
  cursor: pointer;
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  justify-content: center;
  gap: 0.375rem;
  transition: transform 120ms ease, opacity 120ms ease;
}

.servico-cartao:hover {
  background-color: var(--sa-placa-suave);
  border-color: var(--sa-placa);
}

.servico-cartao:focus-visible {
  outline: 3px solid var(--sa-placa);
  outline-offset: 2px;
}

.servico-cartao:active {
  transform: scale(0.985);
  opacity: 0.92;
}

.servico-cartao--ativo {
  background-color: var(--sa-placa);
  border-color: var(--sa-placa);
  color: var(--sa-texto-placa);
}

.servico-cartao--ativo:hover {
  background-color: var(--sa-placa-hover);
  border-color: var(--sa-placa-hover);
  color: var(--sa-texto-placa);
}

.servico-cartao--outro {
  border-style: dashed;
}

.servico-cartao__meta {
  font-size: 0.875rem;
  font-weight: 400;
  color: var(--sa-tinta-secundaria);
}

.servico-cartao--ativo .servico-cartao__meta {
  color: rgba(255, 255, 255, 0.9);
}

.campo-outro--bloco {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.campo-operacao-lista {
  padding-top: 0.25rem;
}

/* Pessoa com caixa de quantidade opcional */
.pessoa-linha {
  display: flex;
  flex-direction: column;
  padding: 0 0.875rem;
  background-color: var(--sa-superficie-suave);
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
}

.pessoa-linha--marcada {
  background-color: var(--sa-placa-suave);
  border-color: var(--sa-placa);
}

.pessoa-linha .marcar {
  border: 0;
  padding: 0.625rem 0;
  min-height: 3.5rem;
  background: transparent;
}

.pessoa-linha .marcar:has(input:checked) {
  background: transparent;
}

.pessoa-qtd {
  display: grid;
  grid-template-columns: 1fr auto;
  align-items: center;
  gap: 0.5rem 0.75rem;
  padding: 0.5rem 0 0.625rem;
  border-top: 1px solid var(--sa-borda);
}

.pessoa-qtd__rotulo {
  grid-column: 1 / -1;
  font-size: 0.9375rem;
  font-weight: 700;
  color: var(--sa-tinta);
}

.pessoa-qtd__entrada {
  font-family: inherit;
  font-size: 1.125rem;
  font-variant-numeric: tabular-nums;
  min-height: 3.5rem;
  padding: 0.625rem 0.875rem;
  border: 1px solid var(--sa-borda-forte);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie);
  color: var(--sa-tinta);
  width: 100%;
}

.pessoa-qtd__entrada:focus {
  outline: 3px solid var(--sa-placa);
  outline-offset: -1px;
  border-color: var(--sa-placa);
}

.pessoa-qtd__medida {
  font-size: 1rem;
  font-weight: 700;
  color: var(--sa-tinta-secundaria);
  white-space: nowrap;
}

.aviso-multi-talhao {
  margin: 0;
  padding: 0.75rem 0.875rem;
  background-color: var(--sa-pendente-fundo);
  color: var(--sa-pendente-texto);
  border: 1px solid var(--sa-pendente);
  border-left: 5px solid var(--sa-pendente);
  border-radius: var(--sa-raio);
  font-size: 0.9375rem;
  font-weight: 700;
}

.total-turma {
  margin: 0;
  padding: 0.75rem 1rem;
  background-color: var(--sa-placa-suave);
  color: var(--sa-tinta);
  border: 1px solid var(--sa-placa);
  border-left: 5px solid var(--sa-placa);
  border-radius: var(--sa-raio);
  font-size: 1.0625rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
}

/* Linhas dinâmicas de "Outra pessoa" */
.lista-outras-pessoas {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.outra-pessoa {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0.75rem;
  background-color: var(--sa-pendente-fundo);
  border: 1px solid var(--sa-pendente);
  border-left: 4px solid var(--sa-pendente);
  border-radius: var(--sa-raio);
}

.outra-pessoa__cabecalho {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.outra-pessoa__titulo {
  font-size: 0.9375rem;
  font-weight: 700;
  color: var(--sa-pendente-texto);
}

.outra-pessoa__remover {
  width: auto;
  min-height: 3.5rem;
  padding: 0.375rem 0.875rem;
  font-size: 0.9375rem;
}

/* Equipamento opcional em <details> */
.equip-opcional {
  border: 1px solid var(--sa-borda);
  border-radius: var(--sa-raio);
  background-color: var(--sa-superficie-suave);
  padding: 0.25rem 0.75rem;
}

.equip-opcional__resumo {
  min-height: 3.5rem;
  display: flex;
  align-items: center;
  cursor: pointer;
  font-weight: 700;
  color: var(--sa-tinta);
}

.equip-opcional__corpo {
  padding: 0.5rem 0 0.75rem;
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

/* Pós-envio: lançar o mesmo serviço em outro talhão */
.pos-envio {
  margin-bottom: 1rem;
  padding: 0.875rem 1rem;
  background-color: var(--sa-aprovado-fundo);
  border: 1px solid var(--sa-aprovado);
  border-left: 5px solid var(--sa-aprovado);
  border-radius: var(--sa-raio);
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.pos-envio__texto {
  margin: 0;
  font-weight: 700;
  color: var(--sa-aprovado-texto);
}

/* Tabela compacta de produção (conferir e aprovações) */
.bloco-producao-conferir {
  margin-bottom: 1rem;
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.tabela--compacta {
  min-width: 0;
}

.tabela--compacta tfoot td,
.tabela--compacta tfoot th {
  font-weight: 700;
  background-color: var(--sa-placa-suave);
  border-bottom: 0;
  font-variant-numeric: tabular-nums;
}

.linha-pessoa-producao--outro {
  background-color: var(--sa-pendente-fundo);
}

.linha-pessoa-producao--resolvido {
  background-color: var(--sa-aprovado-fundo);
}

.pessoa-outro-acoes {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-top: 0.5rem;
  align-items: end;
}

.pessoa-outro-acoes .campo-form {
  flex: 1 1 10rem;
}

.pessoa-outro-acoes .botao {
  width: auto;
  min-height: 2.75rem;
}

/* Filtros rápidos por categoria em /aprovacoes */
.filtros-categoria {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-bottom: 1rem;
}

.cartao__placa-textos {
  display: flex;
  flex-direction: column;
  gap: 0.1875rem;
}

.cartao__placa-local {
  font-size: 0.9375rem;
  color: rgba(255, 255, 255, 0.94);
  font-variant-numeric: tabular-nums;
}

.cartao__topo-tags {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
}

.cartao__total-producao {
  margin: 0.5rem 0 0;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  color: var(--sa-tinta);
}

.cartao__aviso-producao {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 700;
  color: var(--sa-pendente-texto);
}

/* No celular da página de aprovações, chips de filtro seguem legíveis */
body.campo--admin .filtro-chip {
  min-height: 2.75rem;
}
''';
