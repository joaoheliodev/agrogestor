/// O visual das telas do celular e de aprovações (`campo.css`).
///
/// Fica aqui, e não em `assets/`, para o servidor do celular funcionar sozinho
/// (`bin/campo.dart`).
const estiloCampo = r'''
/* As telas do celular: anotar, conferir, meus lançamentos, ajuda e a fila de
 * aprovações. A porta de entrada (logo, mapa do cafezal, Funcionário ou
 * Administrador) e as cores e a letra vêm de assets/entrada.css, carregada
 * antes desta.
 *
 * É para usar no sol, de pé, com a mão suja: letra grande, nada para tocar
 * com menos de 56 px e uma pergunta embaixo da outra. As perguntas se separam
 * com espaço e uma linha, sem caixa; cor cheia é só a resposta escolhida e a
 * ação principal; amarelo é o que está pendente e cereja, o que deu errado.
 */

:root {
  --folha-clara: #e6f2e9;
  --menu-texto: #e2ebe3;
  --menu-fraco: #aebbb1;
  --amarelo: #eebc4a;
  --amarelo-claro: #fef3d2;
  --amarelo-tinta: #623f0a;
}

.campo {
  margin: 0;
  background: var(--fundo);
  color: var(--tinta);
  font: 1.125rem/1.5 'Atkinson Hyperlegible Next', 'Atkinson Hyperlegible', Verdana, sans-serif;
  -webkit-text-size-adjust: 100%;
  --toque: 3.5rem;
}
.campo--largo { --toque: 3rem; }

h1, h2, h3, p, ul, dl, dd { margin: 0; }
h1, h2, h3 { line-height: 1.2; text-wrap: balance; }
input, select, textarea, button { font: inherit; }

/* ------------------------------------------------------------ topo */

.topo {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  min-height: 4rem;
  padding: 0.5rem 1rem;
  padding-top: max(0.5rem, env(safe-area-inset-top));
  background: var(--logo);
  color: var(--menu-texto);
}
.topo__logo { flex: none; width: auto; height: 2.125rem; color: #f5f4ef; }
.topo__marca { flex: 1; min-width: 0; font-size: 1.1875rem; font-weight: 700; line-height: 1.25; }
.topo__usuario {
  display: block;
  overflow: hidden;
  color: var(--menu-fraco);
  font-size: 1rem;
  font-weight: 400;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.topo__sair {
  min-height: 3rem;
  padding: 0 1rem;
  border: 1px solid var(--menu-fraco);
  border-radius: 6px;
  background: none;
  color: inherit;
  cursor: pointer;
}
.topo :focus-visible, .menu-baixo :focus-visible { outline-color: var(--amarelo); outline-offset: -3px; }

/* ------------------------------------------------------------ página */

.conteudo {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 1.25rem;
  max-width: 40rem;
  margin: 0 auto;
  padding: 1.25rem 1rem 7rem;
}
.tela__titulo { margin-bottom: 1rem; font-size: 1.75rem; letter-spacing: -0.01em; }
.tela__parte { margin: 2rem 0 0.25rem; font-size: 1.3125rem; }
.dica { margin-bottom: 0.75rem; color: var(--tinta-2); }

.recado, .mensagem {
  padding: 0.875rem 1rem;
  border-radius: 6px;
  background: var(--faixa);
}
.recado > * + * { margin-top: 0.75rem; }
.mensagem, .tela > .recado { margin-bottom: 1.25rem; }
.recado--ok, .mensagem--ok { background: var(--folha-clara); }
.recado--atencao { background: var(--amarelo-claro); color: var(--amarelo-tinta); }
.recado--erro, .mensagem--erro { background: var(--cereja-clara); color: var(--cereja); }
ul.recado { padding-left: 2.25rem; }

.lado-a-lado { display: flex; align-items: center; justify-content: space-between; gap: 0.75rem; }
.lado-a-lado .campo-form__rotulo { margin: 0; }
.lado-a-lado .botao { flex: none; }

/* ------------------------------------------------------------ botões */

.botao {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-height: var(--toque);
  padding: 0.5rem 1.125rem;
  border: 1px solid var(--linha-forte);
  border-radius: 6px;
  background: var(--papel);
  color: var(--tinta);
  font-weight: 700;
  line-height: 1.25;
  text-align: center;
  cursor: pointer;
}
.botao:active { background: var(--faixa); }
.botao--principal { border-color: var(--folha); background: var(--folha); color: #fff; }
.botao--principal:active { background: var(--folha-forte); }
.botao--perigo { border-color: var(--cereja); color: var(--cereja); }
.botao[aria-pressed='true'] { border-color: var(--folha); background: var(--folha); color: #fff; }
.botao[disabled], .porta__botao[disabled] { opacity: 0.55; cursor: default; }

.fim-do-formulario { display: grid; gap: 0.75rem; margin-top: 2rem; }
.fim-do-formulario .botao { min-height: 3.75rem; font-size: 1.25rem; }
.fim-do-formulario > p { font-weight: 700; }

/* ------------------------------------------------------------ entrar */

.nomes { display: grid; gap: 0.625rem; }
.nomes__pessoa {
  min-height: 3.5rem;
  padding: 0.625rem 1rem;
  border: 1px solid var(--linha-forte);
  border-radius: 6px;
  background: var(--papel);
  color: var(--tinta);
  font-size: 1.1875rem;
  font-weight: 700;
  line-height: 1.25;
  text-align: left;
  cursor: pointer;
}
.nomes__pessoa:active { background: var(--folha-clara); }
.com-botao { display: grid; grid-template-columns: minmax(0, 1fr) auto; gap: 0.5rem; margin-bottom: 1rem; }
.porta__formulario .com-botao input { margin: 0; }
.porta__formulario .entrada-pin { font-size: 1.5rem; font-variant-numeric: tabular-nums; letter-spacing: 0.25em; }
.porta__botao + .porta__botao { margin-top: 0.375rem; }

/* ------------------------------------------------------------ formulário */

.grupo {
  min-width: 0;
  margin: 1.75rem 0 0;
  padding: 1.5rem 0 0;
  border: 0;
  border-top: 1px solid var(--linha);
}
#bloco-data { margin-top: 0; padding-top: 0; border-top: 0; }
/* A legenda vira bloco comum, senão ela sobe em cima da linha. */
.grupo__titulo { float: left; width: 100%; margin-bottom: 0.75rem; padding: 0; font-size: 1.3125rem; font-weight: 700; line-height: 1.25; }
.grupo__titulo + * { clear: both; }

.campo-form { display: block; margin-bottom: 1rem; }
.campo-form__rotulo { display: block; margin-bottom: 0.25rem; font-weight: 700; }
.campo-form__entrada {
  width: 100%;
  min-width: 0;
  min-height: var(--toque);
  padding: 0.5rem 0.875rem;
  border: 1px solid var(--linha-forte);
  border-radius: 6px;
  background: var(--papel);
  color: inherit;
}
textarea.campo-form__entrada { display: block; padding-block: 0.75rem; resize: vertical; }
select.campo-form__entrada {
  appearance: none;
  padding-right: 2.75rem;
  background: var(--papel) url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%2318221b' stroke-width='2.2' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='M6 9l6 6 6-6'/%3E%3C/svg%3E") right 0.75rem center / 1.5rem no-repeat;
}
.campo-form__entrada--curta { max-width: 11rem; }
::placeholder { color: var(--tinta-2); opacity: 1; }

.dia { display: flex; flex-wrap: wrap; gap: 0.5rem; }
.dia input { flex: 1 1 10rem; width: auto; }

.servicos { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 9.5rem), 1fr)); gap: 0.5rem; }
.servicos__categoria { margin: 1rem 0 0.375rem; color: var(--tinta-2); }
.servicos__categoria:first-child { margin-top: 0; }
.servico-cartao { justify-content: flex-start; text-align: left; }

.escolhido {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  padding: 0.625rem 0.625rem 0.625rem 1rem;
  border-radius: 6px;
  background: var(--folha-clara);
  font-size: 1.25rem;
  line-height: 1.25;
}
.escolhido .botao { font-size: 1.0625rem; }
.campo-outro { margin-top: 1rem; }

.lista-marcar { margin-bottom: 1rem; border-top: 1px solid var(--linha); }
.marcar {
  display: flex;
  align-items: center;
  gap: 0.875rem;
  min-height: var(--toque);
  padding: 0.5rem 0;
  border-bottom: 1px solid var(--linha);
  cursor: pointer;
}
.marcar input { flex: none; width: 1.625rem; height: 1.625rem; margin: 0; accent-color: var(--folha); }
.marcar:has(input:checked) { font-weight: 700; }
.vazio { padding: 0.75rem 0; border-bottom: 1px solid var(--linha); color: var(--tinta-2); }
.soma { margin-top: 0.75rem; font-weight: 700; }

.pessoa-linha { border-bottom: 1px solid var(--linha); }
.pessoa-linha .marcar { border-bottom: 0; }
.pessoa-qtd {
  display: grid;
  grid-template-columns: minmax(0, 1fr) 8rem;
  align-items: center;
  gap: 0.75rem;
  padding: 0 0 0.75rem 2.5rem;
}
.pessoa-qtd__entrada {
  width: 100%;
  min-height: var(--toque);
  padding: 0.375rem 0.75rem;
  border: 1px solid var(--linha-forte);
  border-radius: 6px;
  background: var(--papel);
  color: inherit;
}
/* Na colheita a turma é grande: nome e quantidade na mesma linha. */
.lista-marcar--colheita .pessoa-linha { display: grid; grid-template-columns: minmax(0, 1fr) auto; align-items: center; column-gap: 0.75rem; }
.lista-marcar--colheita .pessoa-qtd { grid-template-columns: 7.5rem; gap: 0; padding: 0.375rem 0; }
.lista-marcar--colheita .pessoa-qtd__rotulo {
  position: absolute;
  overflow: hidden;
  width: 1px;
  height: 1px;
  clip-path: inset(50%);
  white-space: nowrap;
}
.medida { margin-bottom: 1.25rem; }
.medida .botao { flex: 1 1 9rem; }
.medida > p:last-child { margin-top: 0.75rem; }

.outra-pessoa { margin-bottom: 1rem; padding-bottom: 0.25rem; border-bottom: 1px solid var(--linha); }
.outra-pessoa__titulo { font-weight: 700; }
.outra-pessoa .campo-form { margin: 0.5rem 0 0.75rem; }
.outra-pessoa .pessoa-qtd { padding-left: 0; }

.produto { margin-bottom: 1.25rem; padding-bottom: 1.25rem; border-bottom: 1px solid var(--linha); }
.produto:only-child { margin-bottom: 1rem; padding-bottom: 0; border-bottom: 0; }
.produto:only-child .produto__remover { display: none; }
.produto__quantidade, .produto__receita { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.75rem; align-items: end; }
.produto__receita-agua-campo { grid-column: 1 / -1; }
.produto__dica-dose, .produto__dica-receita { color: var(--tinta-2); }
.produto__dica-receita { margin-bottom: 1rem; }
.campo-form .dica { display: block; }
.produto__dica-dose--alerta { padding: 0.75rem 1rem; border-radius: 6px; background: var(--amarelo-claro); color: var(--amarelo-tinta); }
.produto__remover { margin-top: 0.75rem; }

.fotos { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 8.5rem), 1fr)); gap: 0.75rem; margin-block: 0.875rem; }
.fotos:empty { display: none; }
.fotos img { display: block; width: 100%; aspect-ratio: 4 / 3; object-fit: cover; border: 1px solid var(--linha); border-radius: 6px; background: var(--papel); }
.fotos .botao { width: 100%; margin-top: 0.375rem; font-size: 0.9375rem; }
#erro-foto { margin-top: 0.75rem; }

.abrir { border-bottom: 1px solid var(--linha); }
.abrir summary { min-height: var(--toque); padding: 0.875rem 0; font-weight: 700; cursor: pointer; }
.abrir[open] summary { color: var(--folha); }
.abrir > p { padding: 0 0 1rem; white-space: pre-line; }

/* O que está errado: a pergunta inteira ganha o aviso logo abaixo do título. */
.erro-bloco { clear: both; margin-bottom: 0.875rem; padding: 0.75rem 1rem; border-radius: 6px; background: var(--cereja-clara); color: var(--cereja); }
.com-erro .campo-form__entrada:placeholder-shown { border-color: var(--cereja); }

/* ------------------------------------------------------------ conferir */

.dados { display: grid; grid-template-columns: minmax(6.5rem, max-content) minmax(0, 1fr); border-top: 1px solid var(--linha); }
.dados dt, .dados dd { padding: 0.625rem 0; border-bottom: 1px solid var(--linha); }
.dados dt { padding-right: 1.25rem; color: var(--tinta-2); }
.dados dd { font-weight: 700; overflow-wrap: anywhere; }

.tabela { width: 100%; margin-top: 1.5rem; border-collapse: collapse; font-variant-numeric: tabular-nums; }
.tabela th, .tabela td { padding: 0.625rem 0; border-bottom: 1px solid var(--linha); text-align: left; vertical-align: top; }
.tabela thead th { border-bottom: 2px solid var(--tinta); }
.tabela tfoot th, .tabela tfoot td { border-top: 2px solid var(--tinta); border-bottom: 0; font-weight: 700; }
.tabela .numero { padding-left: 1rem; text-align: right; }
.tabela small { display: block; font-size: 1rem; font-weight: 400; }

/* ------------------------------------------------------------ meus */

.filtros { display: flex; flex-wrap: wrap; gap: 0.5rem; margin-bottom: 1rem; }
.filtro-chip {
  min-height: var(--toque);
  padding: 0.25rem 0.875rem;
  border: 1px solid var(--linha-forte);
  border-radius: 6px;
  background: var(--papel);
  color: inherit;
  font-size: 1rem;
  cursor: pointer;
}
.filtro-chip[aria-pressed='true'] { border-color: var(--folha); background: var(--folha); color: #fff; font-weight: 700; }

.lista-lancamentos { padding: 0; border-top: 1px solid var(--linha); list-style: none; }
.lancamento { padding: 1rem 0; border-bottom: 1px solid var(--linha); }
.lancamento__titulo { display: block; font-size: 1.1875rem; line-height: 1.3; }
.lancamento__situacao { display: block; }
.lancamento--erro .lancamento__situacao, .lancamento--recusado .lancamento__situacao { color: var(--cereja); font-weight: 700; }
.lancamento__texto, .lancamento__detalhe { color: var(--tinta-2); }
.lancamento .botao { margin: 0.75rem 0.5rem 0 0; }

.conversa { display: grid; gap: 0.75rem; margin-bottom: 1rem; }
.conversa__fala { padding: 0.75rem 1rem; border-radius: 6px; background: var(--folha-clara); overflow-wrap: anywhere; }
.conversa__fala--minha { margin-left: 2rem; background: var(--faixa); }
.conversa__fala p { white-space: pre-line; }

/* ------------------------------------------------------------ menu de baixo */

.menu-baixo {
  position: fixed;
  inset: auto 0 0;
  z-index: 10;
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  padding-bottom: env(safe-area-inset-bottom);
  background: var(--logo);
  color: var(--menu-texto);
}
.menu-baixo button {
  position: relative;
  display: grid;
  justify-items: center;
  gap: 0.125rem;
  min-height: 4rem;
  padding: 0.5rem 0.25rem;
  border: 0;
  background: none;
  color: inherit;
  font-size: 1.0625rem;
  line-height: 1.25;
  cursor: pointer;
}
.menu-baixo button[aria-current] { background: var(--fundo); color: var(--tinta); font-weight: 700; }
.menu-baixo__conta {
  position: absolute;
  top: 0.3125rem;
  left: calc(50% + 0.625rem);
  min-width: 1.5rem;
  padding: 0 0.375rem;
  border-radius: 1rem;
  background: var(--amarelo);
  color: var(--tinta);
  font-size: 1rem;
  font-weight: 700;
}
/* O teclado aberto ou o celular deitado deixam pouca altura para o formulário. */
@media (max-height: 26rem) {
  .menu-baixo { position: static; }
  .conteudo { padding-bottom: 2rem; }
}

/* ------------------------------------------------------------ aprovações */

.campo--largo .conteudo { max-width: 72rem; padding-bottom: 4rem; }
.tela--estreita { max-width: 40rem; }

.abas { display: flex; background: var(--logo); color: var(--menu-texto); }
.abas button {
  flex: 1;
  max-width: 11rem;
  min-height: 3rem;
  padding: 0.25rem 0.75rem;
  border: 0;
  background: none;
  color: inherit;
  font-size: 1.0625rem;
  cursor: pointer;
}
.abas button[aria-current] { background: var(--fundo); color: var(--tinta); font-weight: 700; }
.abas :focus-visible { outline-color: var(--amarelo); outline-offset: -3px; }

.barra-fila { display: grid; gap: 0 1rem; margin-bottom: 0.75rem; }
.fila-vazia { padding: 1rem 0; border-top: 1px solid var(--linha); }

.cartao { padding: 1.75rem 0 2.25rem; border-top: 2px solid var(--tinta); }
.cartao__titulo { font-size: 1.5rem; }
.cartao__quando { margin: 0.25rem 0 1.25rem; color: var(--tinta-2); }
.cartao .dados dd { font-weight: 400; }
.cartao__area { margin: 0.25rem 0; color: var(--tinta-2); }
.cartao__marcar { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 14rem), 1fr)); column-gap: 1.5rem; }
.cartao__outras-areas { border-bottom: 0; }
.cartao__outras-areas > div { padding-bottom: 1rem; }
.cartao__fim { margin-top: 2rem; }
.cartao__fim > .botao { width: 100%; min-height: 3.5rem; }
.cartao__fora-do-comum, .cartao__pela-receita { margin-bottom: 1rem; }
.cartao__por-ha:not(:empty) { margin-top: 0.5rem; }
.cartao__recusa { margin-top: 0.75rem; }

.etiqueta { display: inline-block; padding: 0 0.5rem; border-radius: 4px; background: var(--faixa); font-size: 1rem; font-weight: 400; }
.etiqueta--outro { background: var(--amarelo-claro); color: var(--amarelo-tinta); }

/* O que veio como "Outro" e precisa de resposta antes de aprovar. */
.resolver-outro { margin-top: 0.75rem; padding: 0.875rem 1rem; border-radius: 6px; background: var(--amarelo-claro); }
.resolver-outro--ok { background: var(--folha-clara); }
.resolver-outro__titulo { font-weight: 700; }
.resolver-outro__linha { display: flex; flex-wrap: wrap; align-items: end; gap: 0 0.75rem; margin-top: 0.5rem; }
.resolver-outro__linha .campo-form { flex: 1 1 11rem; margin-bottom: 0.75rem; }
.resolver-outro__linha .botao { margin-bottom: 0.75rem; }
.resolver-outro .marcar { min-height: 2.75rem; border-bottom: 0; }

.linha-pessoa-producao--outro td { background: var(--amarelo-claro); }
.linha-pessoa-producao--outro td { border-bottom: 0; }
.linha-pessoa-producao--outro td:first-child { padding-left: 0.75rem; }
.linha-pessoa-producao--outro td:last-child { padding-right: 0.75rem; }
.pessoa-outro-acoes { display: flex; flex-wrap: wrap; gap: 0.5rem; }
.pessoa-outro-acoes select { flex: 1 1 9rem; width: auto; }
.linha-pessoa__qtd { max-width: 8rem; }
.cartao__pessoas td:first-child { padding-right: 0.75rem; }
.cartao__aviso-producao { margin-bottom: 1rem; }

.linha-produto, .linha-parte { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.75rem; padding: 0.75rem 0 1.25rem; border-bottom: 1px solid var(--linha); }
.linha-produto__campo { display: block; }
.linha-produto__campo > span:first-child { display: block; margin-bottom: 0.125rem; color: var(--tinta-2); }
.linha-produto__campo--nome, .linha-parte__nome { grid-column: 1 / -1; }
.linha-parte__nome { font-weight: 700; }
.linha-parte__por-ha { grid-column: 1 / -1; }
.linha-parte__por-ha:empty { display: none; }
.cartao__soma { padding: 0.75rem 0 0.25rem; }
.linha-produto__fora { grid-column: 1 / -1; }
.linha-produto__fora:empty { display: none; }
.linha-produto__fora .resolver-outro { margin-top: 0; }
.linha-produto__dose { display: block; padding: 0.75rem 0; font-weight: 700; }

.par-campos { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); align-items: end; column-gap: 0.75rem; }
.cadastros { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 24rem), 1fr)); gap: 2.5rem 3rem; align-items: start; margin-top: 1.5rem; }
.cadastro h2 { margin-bottom: 0.75rem; padding-top: 1rem; border-top: 2px solid var(--tinta); font-size: 1.3125rem; }
.cadastro h3 { margin: 1.5rem 0 0.75rem; font-size: 1.125rem; }
.cadastro .abrir ul { padding: 0 0 1rem 1.25rem; }
.cadastro .abrir { margin-top: 1rem; }

/* No celular, "Não conta produção" não cabe em meia linha. */
@media (max-width: 30rem) {
  .par-campos--largos { grid-template-columns: minmax(0, 1fr); }
}

@media (min-width: 48rem) {
  .barra-fila { grid-template-columns: 13rem minmax(0, 1fr) auto; align-items: end; }
  .barra-fila .botao { margin-bottom: 1rem; }
  .linha-produto { grid-template-columns: minmax(0, 1fr) 7rem 6rem 8.5rem 8rem; }
  .linha-produto__campo--nome { grid-column: auto; }
  .linha-produto__campo--receita { grid-column: span 2; }
  .linha-parte { grid-template-columns: minmax(0, 1fr) 8rem 8rem 9rem; align-items: end; }
  .linha-parte__nome, .linha-parte__por-ha { grid-column: auto; padding-bottom: 0.75rem; }
}

/* No computador, o que veio do campo fica ao lado do que se confirma. */
@media (min-width: 64rem) {
  .cartao { display: grid; grid-template-columns: 21rem minmax(0, 1fr); gap: 0 3rem; }
  .cartao__topo { grid-column: 1 / -1; }
  .cartao__dados { align-self: start; }
  .cartao__decisao > .grupo:first-child { margin-top: 0; padding-top: 0; border-top: 0; }
}

@media (hover: hover) and (pointer: fine) {
  .botao:hover, .filtro-chip:hover, .nomes__pessoa:hover { background: var(--faixa); }
  .botao--principal:hover, .botao[aria-pressed='true']:hover, .filtro-chip[aria-pressed='true']:hover { background: var(--folha-forte); }
  .topo__sair:hover, .abas button:not([aria-current]):hover, .menu-baixo button:not([aria-current]):hover { background: #28503b; }
}
''';
