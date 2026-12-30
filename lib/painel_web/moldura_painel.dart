/// A moldura das telas do painel: a página inteira com o menu na lateral
/// esquerda (gaveta no celular).
library;

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/logo.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

/// Quem está usando o painel, para o menu: o nome no rodapé, as anotações do
/// celular esperando aprovação e a Folha, que só o dono vê.
typedef ContextoMenu = ({
  String? usuarioLogado,
  int pendentesCampo,
  bool mostrarFolha,
});

/// A página inteira de uma tela do painel: cabeça do HTML, menu e o
/// [conteudo] dentro do `main`.
String emoldurarPagina({
  required String titulo,
  required String abaAtiva,
  required String conteudo,
  ContextoMenu menu = (
    usuarioLogado: null,
    pendentesCampo: 0,
    mostrarFolha: false,
  ),
}) {
  return '''
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${esc(titulo)} | SystemAgro</title>
  <link rel="icon" type="image/svg+xml" href="${enderecoDoAtivo('favicon.svg')}">
  <link rel="stylesheet" href="${enderecoDoAtivo('painel.css')}">
  <script src="${enderecoDoAtivo('ui-shell.js')}" defer></script>
  <noscript><style>.cc-topo{display:none}.cc-menu{position:static;transform:none;visibility:visible;width:auto;height:auto}</style></noscript>
</head>
<body class="cc-corpo">
${renderizarMenuLateral(abaAtiva: abaAtiva, menu: menu)}
<main id="main-content" class="cc-main" tabindex="-1">
<div class="cc-impresso">${logoSystemAgro(classe: 'cc-impresso__sinal')} SystemAgro <span>${formatarData(hojeEmBrasilia())}</span></div>
$conteudo
</main>
</body>
</html>
''';
}

/// Uma tela do menu.
typedef ItemMenu = ({String codigo, String rotulo, String href});

/// Um grupo do menu, que abre e fecha no clique. Sem [titulo], os itens ficam
/// sempre à vista (Início, Aprovações, Ajuda).
typedef GrupoMenu = ({String? titulo, List<ItemMenu> itens});

/// O menu, na ordem do dia de quem administra: primeiro o que se abre todo
/// dia, por último os ajustes.
const List<GrupoMenu> gruposDoMenu = [
  (
    titulo: null,
    itens: [
      (codigo: 'inicio', rotulo: 'Início', href: '/?aba=inicio'),
      (codigo: 'aprovacoes', rotulo: 'Aprovações', href: '/?aba=aprovacoes'),
    ],
  ),
  (
    titulo: 'Campo',
    itens: [
      (codigo: 'aplicar', rotulo: 'Nova aplicação', href: '/?aba=aplicar'),
      (codigo: 'servicos', rotulo: 'Serviços', href: '/?aba=servicos'),
      (codigo: 'colheita', rotulo: 'Colheita', href: '/?aba=colheita'),
      (codigo: 'historico', rotulo: 'Histórico', href: '/?aba=historico'),
    ],
  ),
  (
    titulo: 'Galpão',
    itens: [
      (codigo: 'estoque', rotulo: 'Estoque', href: '/?aba=estoque'),
      (codigo: 'compras', rotulo: 'Compras e notas', href: '/compras/'),
    ],
  ),
  (
    titulo: 'Relatórios',
    itens: [
      (codigo: 'consumo', rotulo: 'Talhão e safra', href: '/?aba=consumo'),
      (codigo: 'preco', rotulo: 'Preço', href: '/?aba=preco'),
      (codigo: 'desperdicio', rotulo: 'Desperdício', href: '/?aba=desperdicio'),
    ],
  ),
  (
    titulo: 'Dinheiro',
    itens: [(codigo: 'despesas', rotulo: 'Gastos', href: '/?aba=despesas')],
  ),
  (
    titulo: 'Ajustes',
    itens: [
      (codigo: 'cadastros', rotulo: 'Cadastros', href: '/?aba=cadastros'),
      (codigo: 'equipe', rotulo: 'Equipe', href: '/?aba=equipe'),
      (codigo: 'correcoes', rotulo: 'Correções', href: '/?aba=correcoes'),
      (codigo: 'parametros', rotulo: 'Parâmetros', href: '/?aba=parametros'),
      (codigo: 'copia', rotulo: 'Cópia dos dados', href: '/?aba=copia'),
    ],
  ),
  (
    titulo: null,
    itens: [(codigo: 'ajuda', rotulo: 'Ajuda', href: '/?aba=ajuda')],
  ),
];

/// A folha de pagamento: só aparece para o dono, no painel online.
const ItemMenu itemMenuFolha = (
  codigo: 'folha',
  rotulo: 'Folha',
  href: '/?aba=folha',
);

/// A seta do grupo: para baixo quando está fechado; aberto, o CSS a vira.
const String _setaDoGrupo =
    '<svg class="cc-menu__seta" width="18" height="18" viewBox="0 0 24 24" '
    'fill="none" stroke="currentColor" stroke-width="2.2" '
    'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
    '<path d="M6 9.5l6 6 6-6"/></svg>';

/// O menu lateral do painel, com a barra que o abre no celular.
///
/// No computador ele fica sempre à vista, à esquerda. Em tela estreita vira
/// uma gaveta (`ui-shell.js` abre e fecha pelo `#btn-menu`).
///
/// A página chega com um grupo aberto só, o da tela atual: o menu mostra onde
/// a pessoa está e não enche de novo com o que ela abriu antes. Abrir um grupo
/// não fecha os outros, para a linha clicada não fugir do mouse.
String renderizarMenuLateral({
  required String abaAtiva,
  required ContextoMenu menu,
}) {
  final (:usuarioLogado, :pendentesCampo, :mostrarFolha) = menu;
  final buffer = StringBuffer();
  buffer.writeln('''
<a class="cc-pular" href="#main-content">Ir para o conteúdo</a>
<header class="cc-topo">
  <button type="button" id="btn-menu" class="cc-topo__botao" aria-controls="menu-painel" aria-expanded="false">
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><path d="M4 7h16M4 12h16M4 17h16"/></svg>
    Menu
  </button>
  <a class="cc-marca" href="/">${logoSystemAgro(classe: 'cc-marca__sinal')} SystemAgro</a>
</header>
<div id="menu-fundo" class="cc-menu-fundo" hidden></div>
<nav id="menu-painel" class="cc-menu" aria-label="Menu do painel">
  <div class="cc-menu__cabeca">
    <a class="cc-marca" href="/">${logoSystemAgro(classe: 'cc-marca__sinal')} SystemAgro</a>
    <button type="button" id="btn-fechar-menu" class="cc-menu__fechar">Fechar</button>
  </div>
  <div class="cc-menu__rolagem">''');

  String linha(ItemMenu item) {
    final atual = item.codigo == abaAtiva ? ' aria-current="page"' : '';
    final pendentes = item.codigo == 'aprovacoes' && pendentesCampo > 0
        ? ' <span class="cc-menu__conta" title="$pendentesCampo para conferir">$pendentesCampo</span>'
        : '';
    return '<li><a href="${item.href}"$atual>${esc(item.rotulo)}$pendentes</a></li>';
  }

  buffer.writeln('    <ul class="cc-menu__lista">');
  for (final (:titulo, :itens) in gruposDoMenu) {
    final telas = [
      ...itens,
      if (mostrarFolha && titulo == 'Dinheiro') itemMenuFolha,
    ];
    // Um grupo de uma tela só seria um clique a mais para nada: sem a Folha,
    // Gastos fica direto no menu.
    if (titulo == null || telas.length == 1) {
      for (final tela in telas) {
        buffer.writeln('      ${linha(tela)}');
      }
      continue;
    }
    final daTelaAtual = telas.any((tela) => tela.codigo == abaAtiva);
    buffer.writeln('''
      <li>
        <details class="cc-menu__grupo${daTelaAtual ? ' cc-menu__grupo--atual' : ''}"${daTelaAtual ? ' open' : ''}>
          <summary>${esc(titulo)}$_setaDoGrupo</summary>
          <ul>''');
    for (final tela in telas) {
      buffer.writeln('            ${linha(tela)}');
    }
    buffer.writeln('''
          </ul>
        </details>
      </li>''');
  }
  buffer.writeln('    </ul>');
  buffer.writeln('  </div>');

  if (usuarioLogado != null) {
    // Sair é um POST: uma página de outro site não consegue deslogar ninguém
    // com um link.
    buffer.writeln('''
  <form method="post" action="/sair" class="cc-menu__pe">
    <span class="cc-menu__nome">${esc(usuarioLogado)}</span>
    <button type="submit">Sair</button>
  </form>''');
  }
  buffer.writeln('</nav>');
  return buffer.toString();
}
