/// A tela "Compras e notas" (`/compras/`).
///
/// Aqui fica só a estrutura. Quem pede os dados à API (`servidor_compras.dart`)
/// e desenha cada parte é o `compras.js`.
library;

import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/moldura_painel.dart';

/// A página inteira, com o [menu] do painel.
String paginaDeCompras({ContextoMenu? menu}) => emoldurarPagina(
  titulo: 'Compras e notas',
  abaAtiva: 'compras',
  menu: menu ?? (usuarioLogado: null, pendentesCampo: 0, mostrarFolha: false),
  conteudo: '''
<header class="cc-cabeca">
  <div><h1>Compras e notas</h1></div>
  <div class="cc-cabeca__acoes cc-no-print">
    <a class="cc-btn cc-btn--principal" href="#importar">Trazer nota</a>
    <button type="button" class="cc-btn cc-btn--secundario" data-imprimir-pagina>Imprimir</button>
  </div>
</header>
<nav class="cc-tabs-bar" aria-label="Partes das compras">
  <ul class="cc-tabs-nav">
    <li><a class="cc-tabs-link" href="#resumo">Resumo</a></li>
    <li><a class="cc-tabs-link" href="#notas">Notas</a></li>
    <li><a class="cc-tabs-link" href="#gastos">Gastos</a></li>
    <li><a class="cc-tabs-link" href="#preco">Preços</a></li>
    <li><a class="cc-tabs-link" href="#importar">Trazer e levar</a></li>
    <li><a class="cc-tabs-link" href="#conferir">Conferir</a></li>
  </ul>
</nav>
<div class="cc-filtros cc-periodo cc-no-print" id="filtro-periodo" hidden>
  <div class="cc-field">
    <label class="cc-label" for="periodo">Período</label>
    <select id="periodo" class="cc-select">
      <option value="doze">Últimos 12 meses</option>
      <option value="mes">Este mês</option>
      <option value="mesPassado">Mês passado</option>
      <option value="tudo">Desde o começo</option>
      <option value="datas">Escolher as datas</option>
    </select>
  </div>
  <div class="cc-field" data-datas hidden>
    <label class="cc-label" for="inicio">De</label>
    <input type="date" id="inicio" class="cc-input">
  </div>
  <div class="cc-field" data-datas hidden>
    <label class="cc-label" for="fim">Até</label>
    <input type="date" id="fim" class="cc-input">
  </div>
</div>
<div id="conteudo" class="cc-stack" tabindex="-1" aria-live="polite"></div>
<noscript><p>Esta tela só funciona com o JavaScript do navegador ligado.</p></noscript>
<script src="${enderecoDoAtivo('compras.js')}" defer></script>''',
);
