import 'package:caderno_fazenda/painel_web/moldura_painel.dart';
import 'package:caderno_fazenda/painel_web/paginas_painel.dart';
import 'package:test/test.dart';

String _menu(String aba, {bool folha = false}) => renderizarMenuLateral(
  abaAtiva: aba,
  menu: (usuarioLogado: 'Fulana', pendentesCampo: 0, mostrarFolha: folha),
);

final _grupo = RegExp(
  r'<details class="[^"]*"( open)?>\s*<summary>([^<]+)<.*?</details>',
  dotAll: true,
);

/// Os nomes das telas que têm link em [html].
List<String> _telas(String html) => [
  for (final link in RegExp('<li><a [^>]*>([^<]+)').allMatches(html)) link[1]!,
];

/// Cada grupo do menu com as telas dele.
Map<String, List<String>> _grupos(String menu) => {
  for (final g in _grupo.allMatches(menu)) g[2]!: _telas(g[0]!),
};

/// As telas que ficam sempre à vista, fora dos grupos.
List<String> _soltas(String menu) => _telas(menu.replaceAll(_grupo, ''));

List<String> _abertos(String menu) => [
  for (final g in _grupo.allMatches(menu))
    if (g[1] != null) g[2]!,
];

void main() {
  test('no Início o menu chega curto, com os grupos fechados', () {
    final menu = _menu('inicio');
    expect(_soltas(menu), ['Início', 'Aprovações', 'Gastos', 'Ajuda']);
    expect(_grupos(menu), {
      'Campo': ['Nova aplicação', 'Serviços', 'Colheita', 'Histórico'],
      'Galpão': ['Estoque', 'Compras e notas'],
      'Relatórios': ['Talhão e safra', 'Preço', 'Desperdício'],
      'Ajustes': [
        'Cadastros',
        'Equipe',
        'Correções',
        'Parâmetros',
        'Cópia dos dados',
      ],
    });
    expect(_abertos(menu), isEmpty);
  });

  test('Dinheiro só vira grupo para quem tem a Folha', () {
    final menu = _menu('inicio', folha: true);
    expect(_soltas(menu), ['Início', 'Aprovações', 'Ajuda']);
    expect(_grupos(menu)['Dinheiro'], ['Gastos', 'Folha']);
  });

  test('cada tela chega marcada, com só o grupo dela aberto', () {
    for (final (:titulo, :itens) in gruposDoMenu) {
      for (final tela in [...itens, if (titulo == 'Dinheiro') itemMenuFolha]) {
        final menu = _menu(tela.codigo, folha: true);
        expect(_abertos(menu), [?titulo], reason: tela.rotulo);
        expect('aria-current'.allMatches(menu), hasLength(1));
        expect(
          menu,
          contains(
            '<a href="${tela.href}" aria-current="page">${tela.rotulo}</a>',
          ),
        );
      }
    }
  });

  test('toda tela do painel tem um lugar no menu, e um só', () {
    final menu = _menu('inicio', folha: true);
    // "Mandar para o sistema" só se abre pelo aviso do Início.
    for (final aba in abasDoPainel.difference({'guardado'})) {
      expect('href="/?aba=$aba"'.allMatches(menu), hasLength(1), reason: aba);
    }
    expect('href="/compras/"'.allMatches(menu), hasLength(1));
  });
}
