import 'dart:convert';

const _htmlEsc = HtmlEscape();

String _esc(Object? valor) => _htmlEsc.convert(valor?.toString() ?? '');

/// Itens de navegação principal exibidos no Carbon UI Shell Header (topo fixo).
const List<({String codigo, String rotulo, String href})> itensNavegacaoCarbon =
    [
      (codigo: 'aplicar', rotulo: 'Nova Aplicação', href: '/?aba=aplicar'),
      (codigo: 'aprovacoes', rotulo: 'Aprovações', href: '/?aba=aprovacoes'),
      (codigo: 'estoque', rotulo: 'Estoque', href: '/?aba=estoque'),
      (codigo: 'consumo', rotulo: 'Talhão e Safra', href: '/?aba=consumo'),
      (codigo: 'desperdicio', rotulo: 'Desperdício', href: '/?aba=desperdicio'),
      (codigo: 'historico', rotulo: 'Histórico', href: '/?aba=historico'),
      (codigo: 'cadastros', rotulo: 'Cadastros', href: '/?aba=cadastros'),
      (codigo: 'correcoes', rotulo: 'Correções', href: '/?aba=correcoes'),
      (codigo: 'despesas', rotulo: 'Despesas', href: '/?aba=despesas'),
      (codigo: 'compras', rotulo: 'Compras e Notas', href: '/compras/'),
      (codigo: 'parametros', rotulo: 'Parâmetros', href: '/?aba=parametros'),
      (codigo: 'ajuda', rotulo: 'Ajuda', href: '/?aba=ajuda'),
    ];

/// Gera o Carbon UI Shell Header fixo no topo (sem menu lateral no desktop e
/// com menu hambúrguer recolhível em telas pequenas).
String renderizarCabecalhoCarbon({
  required String abaAtiva,
  String? badgeStatus,
  bool statusAlerta = false,
  int pendentesCampo = 0,
  String? usuarioLogado,
}) {
  final buffer = StringBuffer();
  buffer.writeln(
    '<a class="cds--skip-to-content" href="#main-content">Ir para o conteúdo principal</a>',
  );
  buffer.writeln(
    '<header class="cds--header cds--g100" role="banner" aria-label="Caderno de Campo">',
  );
  buffer.writeln('''
  <button
    type="button"
    id="btn-menu-mobile"
    class="cc-header-menu-trigger"
    aria-label="Abrir menu de navegação"
    aria-controls="menu-mobile-painel"
    aria-expanded="false">
    <svg data-icon="open" width="20" height="20" viewBox="0 0 32 32" fill="currentColor" aria-hidden="true">
      <path d="M4 6h24v2H4zm0 9h24v2H4zm0 9h24v2H4z"/>
    </svg>
    <svg data-icon="close" style="display:none" width="20" height="20" viewBox="0 0 32 32" fill="currentColor" aria-hidden="true">
      <path d="M24 9.4L22.6 8 16 14.6 9.4 8 8 9.4l6.6 6.6L8 22.6 9.4 24l6.6-6.6 6.6 6.6 1.4-1.4-6.6-6.6L24 9.4z"/>
    </svg>
  </button>
  <a class="cds--header__name" href="/">
    Caderno de Campo
  </a>
  <nav class="cds--header__nav" aria-label="Navegação principal">
    <ul class="cds--header__menu-bar" role="menubar">
''');

  for (final item in itensNavegacaoCarbon) {
    final ativo = item.codigo == abaAtiva;
    final current = ativo ? ' aria-current="page"' : '';
    final badgePendentes = item.codigo == 'aprovacoes' && pendentesCampo > 0
        ? ' <span class="cds--tag cds--tag--sm cds--tag--blue cc-nav-badge"><span class="cds--tag__label">$pendentesCampo</span></span>'
        : '';
    buffer.writeln(
      '      <li role="none"><a class="cds--header__menu-item" role="menuitem" href="${item.href}"$current>${_esc(item.rotulo)}$badgePendentes</a></li>',
    );
  }

  buffer.writeln('    </ul>');
  buffer.writeln('  </nav>');

  if (badgeStatus != null && badgeStatus.trim().isNotEmpty) {
    final tagClasse = statusAlerta ? 'cds--tag--warm-gray' : 'cds--tag--green';
    buffer.writeln(
      '  <div class="cds--header__global cc-header-global-status">'
      '<span class="cds--tag cds--tag--sm $tagClasse"><span class="cds--tag__label">${_esc(badgeStatus)}</span></span>'
      '</div>',
    );
  }

  if (usuarioLogado != null) {
    // Painel online: quem está logado e o botão de sair (POST, para uma
    // página de outro site não conseguir deslogar ninguém com um link).
    buffer.writeln(
      '  <form method="post" action="/sair" class="cds--header__global cc-header-sair" '
      'style="align-items:center;gap:8px;padding:0 8px;color:#f4f4f4">'
      '<span class="cc-header-sair__nome">${_esc(usuarioLogado)}</span>'
      '<button type="submit" class="cds--btn cds--btn--ghost cds--btn--sm">Sair</button>'
      '</form>',
    );
  }

  buffer.writeln('</header>');
  buffer.writeln(
    '<div id="menu-mobile-backdrop" class="cc-mobile-backdrop" hidden></div>',
  );
  buffer.writeln(
    '<nav id="menu-mobile-painel" class="cc-mobile-menu cds--g100" aria-label="Menu no celular" hidden>',
  );
  buffer.writeln('  <ul class="cc-mobile-menu__list">');
  for (final item in itensNavegacaoCarbon) {
    final ativo = item.codigo == abaAtiva;
    final current = ativo ? ' aria-current="page"' : '';
    final badgePendentes = item.codigo == 'aprovacoes' && pendentesCampo > 0
        ? '<span class="cds--tag cds--tag--sm cds--tag--blue cc-nav-badge"><span class="cds--tag__label">$pendentesCampo</span></span>'
        : '';
    final badgeAtual = ativo
        ? '<span class="cds--tag cds--tag--sm cds--tag--blue"><span class="cds--tag__label">Atual</span></span>'
        : '';
    buffer.writeln(
      '    <li><a class="cc-mobile-menu__link" href="${item.href}"$current>'
      '<span>${_esc(item.rotulo)}</span>'
      '<span class="cc-mobile-menu__badges">$badgePendentes$badgeAtual</span>'
      '</a></li>',
    );
  }
  buffer.writeln('  </ul>');
  buffer.writeln('</nav>');
  return buffer.toString();
}

/// Ícones SVG inline do estilo IBM Carbon para notificações e ações.
const String iconeCarbonAlerta =
    '<svg class="cds--inline-notification__icon" width="20" height="20" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">'
    '<path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-.8 4h1.6v6.5H9.2V5zm.8 10.5c-.6 0-1.1-.5-1.1-1.1s.5-1.1 1.1-1.1 1.1.5 1.1 1.1-.5 1.1-1.1 1.1z"/>'
    '</svg>';

const String iconeCarbonSucesso =
    '<svg class="cds--inline-notification__icon" width="20" height="20" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">'
    '<path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-1.4 13L4.4 9.8l1.1-1.1 3.1 3.1 6-6 1.1 1.1-7.1 7.1z"/>'
    '</svg>';

const String iconeCarbonErro =
    '<svg class="cds--inline-notification__icon" width="20" height="20" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">'
    '<path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm3.5 11.4l-1.1 1.1L10 11.1l-2.4 2.4-1.1-1.1L8.9 10 6.5 7.6l1.1-1.1L10 8.9l2.4-2.4 1.1 1.1L11.1 10l2.4 2.4z"/>'
    '</svg>';

const String iconeCarbonInfo =
    '<svg class="cds--inline-notification__icon" width="20" height="20" viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">'
    '<path d="M10 1c-5 0-9 4-9 9s4 9 9 9 9-4 9-9-4-9-9-9zm-.8 4h1.6v1.8H9.2V5zm0 3.5h1.6V15H9.2V8.5z"/>'
    '</svg>';
