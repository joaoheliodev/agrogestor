/// Páginas da porta de entrada do SystemAgro online: escolher entre o
/// caderno do campo (PIN) e o painel (senha de administrador), e o
/// formulário de senha do administrador.
///
/// São leves de propósito (sem o CSS grande do Carbon): abrem rápido no
/// celular com sinal fraco.
library;

import 'dart:convert';

import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/painel_web/app_instalavel.dart';

const _html = HtmlEscape();

String _esc(Object? valor) => _html.convert(valor?.toString() ?? '');

String _pagina(String titulo, String corpo) =>
    '''<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${_esc(titulo)} - SystemAgro</title>
<link rel="icon" type="image/svg+xml" href="/assets/favicon.svg">
<link rel="stylesheet" href="/assets/entrada.css">
$tagsDoAppInstalavel
</head>
<body>
<header class="entrada-topo"><span class="entrada-marca">SystemAgro</span><span class="entrada-sub">Caderno de Campo</span></header>
<main class="entrada" id="conteudo">
$corpo
</main>
</body>
</html>
''';

const _dicasDeInstalar = '''
<div class="entrada-instalar">
  <button type="button" class="entrada-botao entrada-botao--secundario" data-instalar hidden>Instalar o app neste aparelho</button>
  <p class="entrada-dica" data-dica-iphone hidden>No iPhone: toque em <strong>Compartilhar</strong> e depois em <strong>Adicionar à Tela de Início</strong> para instalar o app.</p>
</div>''';

/// A porta de entrada: quem é do campo vai para o PIN, quem administra vai
/// para a senha.
String renderizarPaginaEntrada() => _pagina('Entrar', '''
<h1>Quem vai usar?</h1>
<a class="entrada-escolha" href="/campo/">
  <span class="entrada-escolha__titulo">Sou do campo</span>
  <span class="entrada-escolha__texto">Anotar aplicação com o meu nome e PIN. Funciona sem sinal.</span>
</a>
<a class="entrada-escolha" href="/entrar">
  <span class="entrada-escolha__titulo">Sou administrador</span>
  <span class="entrada-escolha__texto">Painel, aprovações, estoque, cadastros e compras, com senha.</span>
</a>
$_dicasDeInstalar
''');

/// Formulário de senha do administrador. Mostra [erro] quando a última
/// tentativa não deu certo e deixa marcado quem tentou ([escolhido]).
String renderizarPaginaLogin({
  required List<UsuarioCampo> administradores,
  String? erro,
  int? escolhido,
}) {
  final opcoes = StringBuffer();
  if (administradores.length != 1) {
    opcoes.writeln('<option value="">Escolha o seu nome</option>');
  }
  for (final a in administradores) {
    final marcado = a.id == escolhido || administradores.length == 1
        ? ' selected'
        : '';
    opcoes.writeln('<option value="${a.id}"$marcado>${_esc(a.nome)}</option>');
  }
  final aviso = erro == null
      ? ''
      : '<p class="entrada-erro" role="alert">${_esc(erro)}</p>';
  final semAdministrador = administradores.isEmpty
      ? '<p class="entrada-erro" role="alert">Ainda não há administrador '
            'cadastrado. Quem instalou o servidor cria o primeiro.</p>'
      : '';
  return _pagina('Entrar no painel', '''
<h1>Entrar no painel</h1>
$aviso$semAdministrador
<form method="post" action="/entrar" class="entrada-formulario">
  <label for="usuario_id">Seu nome</label>
  <select id="usuario_id" name="usuario_id" required>
$opcoes  </select>
  <label for="senha">Senha</label>
  <input id="senha" name="senha" type="password" autocomplete="current-password" required minlength="8">
  <button type="submit" class="entrada-botao">Entrar</button>
</form>
<p class="entrada-rodape">Esqueceu a senha? Peça a outro administrador para trocar.</p>
<p class="entrada-rodape"><a href="/campo/">Sou do campo: entrar com PIN</a></p>
$_dicasDeInstalar
''');
}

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
