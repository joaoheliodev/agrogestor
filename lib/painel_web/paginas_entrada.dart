/// As páginas da porta de entrada do SystemAgro online: a tela inicial, com o
/// botão Iniciar, e o login do administrador. O login do funcionário (nome e
/// PIN) é a tela do celular, em `/campo/`, com a mesma cara desta.
///
/// São leves de propósito: abrem rápido no celular com sinal fraco.
library;

import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/painel_web/app_instalavel.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/logo.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

String _pagina({
  required String titulo,
  required String corpo,
  bool appInstalavel = true,
}) =>
    '''<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(titulo)}</title>
<link rel="icon" type="image/svg+xml" href="${enderecoDoAtivo('favicon.svg')}">
<link rel="stylesheet" href="${enderecoDoAtivo('entrada.css')}">
${appInstalavel ? '$tagsDoAppInstalavel\n' : ''}</head>
<body class="porta">
<main class="porta__quadro" id="conteudo">
$corpo
</main>
</body>
</html>
''';

/// A tela inicial. O texto é o que o dono pediu, com o nome AgroGestor, que só
/// aparece aqui: no resto do sistema o nome é SystemAgro.
///
/// No celular quem entra quase sempre é o funcionário, então Iniciar abre o
/// login dele; no computador, o do administrador. Nos dois dá para trocar.
String renderizarPaginaEntrada({
  bool noCelular = false,
  bool appInstalavel = true,
}) => _pagina(
  titulo: 'Bem-vindo ao sistema AgroGestor',
  appInstalavel: appInstalavel,
  corpo:
      '''
${logoSystemAgro(classe: 'porta__logo')}
<h1 class="porta__boas-vindas">Bem-vindo ao sistema AgroGestor</h1>
<a class="porta__botao porta__botao--iniciar" href="${noCelular ? '/campo/' : '/entrar'}">Iniciar</a>''',
);

/// O login do administrador. Mostra [erro] quando a última tentativa não deu
/// certo e deixa marcado quem tentou ([escolhido]).
String renderizarPaginaLogin({
  required List<UsuarioCampo> administradores,
  String? erro,
  int? escolhido,
  bool appInstalavel = true,
}) {
  final opcoes = StringBuffer();
  if (administradores.length != 1) {
    opcoes.writeln('<option value="">Escolha o seu nome</option>');
  }
  escreverOpcoes(
    opcoes,
    administradores,
    valor: (a) => a.id,
    texto: (a) => a.nome,
    escolhida: administradores.length == 1
        ? administradores.first.id
        : escolhido,
  );
  final aviso =
      erro ??
      (administradores.isEmpty
          ? 'Ainda não há administrador cadastrado. '
                'Quem instalou o sistema cria o primeiro.'
          : null);
  final instalar = appInstalavel
      ? '''

<div class="porta__instalar">
  <button type="button" class="porta__botao porta__botao--secundario" data-instalar hidden>Instalar neste aparelho</button>
  <p class="porta__nota" data-dica-iphone hidden>Para instalar no iPhone, toque em Compartilhar e depois em Adicionar à Tela de Início.</p>
</div>'''
      : '';
  return _pagina(
    titulo: 'Entrar | SystemAgro',
    appInstalavel: appInstalavel,
    corpo:
        '''
<p class="porta__marca">${logoSystemAgro(classe: 'porta__sinal')} SystemAgro</p>
<nav class="porta__quem" aria-label="Quem vai entrar">
  <a href="/campo/">Funcionário</a>
  <a href="/entrar" aria-current="page">Administrador</a>
</nav>
<h1 class="porta__titulo">Entrar como administrador</h1>
${aviso == null ? '' : '<p class="porta__erro" role="alert">${esc(aviso)}</p>'}
<form method="post" action="/entrar" class="porta__formulario">
  <label for="usuario_id">Seu nome</label>
  <select id="usuario_id" name="usuario_id" required>
$opcoes  </select>
  <label for="senha">Senha</label>
  <input id="senha" name="senha" type="password" autocomplete="current-password" required minlength="8">
  <button type="submit" class="porta__botao">Entrar</button>
</form>
<p class="porta__nota">Esqueceu a senha? Peça a outro administrador para trocar.</p>$instalar''',
  );
}

/// Uma página só com um recado: a sessão acabou, a página não existe, o banco
/// caiu. O [link] é o próximo passo, quando há um.
String renderizarPaginaAviso({
  required String titulo,
  required String texto,
  ({String href, String texto})? link,
  bool appInstalavel = true,
}) => _pagina(
  titulo: '$titulo | SystemAgro',
  appInstalavel: appInstalavel,
  corpo:
      '''
<p class="porta__marca">${logoSystemAgro(classe: 'porta__sinal')} SystemAgro</p>
<h1 class="porta__titulo">${esc(titulo)}</h1>
<p>${esc(texto)}</p>
${link == null ? '' : '<a class="porta__botao" href="${esc(link.href)}">${esc(link.texto)}</a>'}''',
);

/// Mensagem do login do painel a partir da mensagem da autenticação (que
/// fala em PIN, porque nasceu no celular).
String mensagemDeLoginDoPainel(String mensagem) {
  if (mensagem.contains('travado')) {
    return 'Acesso travado por muitas senhas erradas. Peça a outro '
        'administrador para trocar a sua senha.';
  }
  if (mensagem.startsWith('Usuário ou PIN errado')) {
    return 'Nome ou senha errados.';
  }
  return mensagem.replaceAll('errar o PIN', 'errar a senha');
}
