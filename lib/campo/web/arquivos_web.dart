import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/web/estilo_campo.dart';
import 'package:caderno_fazenda/campo/web/pagina_aprovacoes.dart';
import 'package:caderno_fazenda/campo/web/pagina_celular.dart';
import 'package:caderno_fazenda/campo/web/script_aprovacoes.dart';
import 'package:caderno_fazenda/campo/web/script_celular.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';

/// Um arquivo da parte web (página, estilo ou script).
class ArquivoWeb {
  final String conteudo;
  final ContentType tipo;

  /// O endereço pedido tem no nome a versão deste conteúdo: o aparelho pode
  /// guardar para sempre.
  final bool paraSempre;

  const ArquivoWeb(this.conteudo, this.tipo, {this.paraSempre = false});
}

final _js = ContentType('text', 'javascript', charset: 'utf-8');
final _css = ContentType('text', 'css', charset: 'utf-8');

/// Os arquivos fixos das telas do celular, pelo nome sem a versão.
final Map<String, ({String conteudo, ContentType tipo, String versao})> _fixos =
    {
      for (final (nome, conteudo, tipo) in [
        ('campo.css', estiloCampo, _css),
        ('celular.js', scriptCelular, _js),
        ('aprovacoes.js', scriptAprovacoes, _js),
      ])
        nome: (
          conteudo: conteudo,
          tipo: tipo,
          versao: versaoDoConteudo(utf8.encode(conteudo)),
        ),
    };

/// O endereço de um arquivo fixo do celular para pôr numa página, com a
/// versão no nome (ex.: `campo.1a2b3c4d.css`).
///
/// O celular guarda estes arquivos para abrir sem sinal. Com a versão no nome,
/// a página nova nunca abre com o estilo ou o script de antes de publicar.
String enderecoNoCelular(String arquivo) =>
    nomeComVersao(arquivo, _fixos[arquivo]!.versao);

/// Arquivo servido no [caminho], ou null se não houver. [administrador] é o
/// endereço do login do administrador, para onde a tela do funcionário manda.
ArquivoWeb? arquivoWeb(String caminho, {String administrador = 'aprovacoes'}) {
  switch (caminho) {
    case '/' || '/index.html':
      return ArquivoWeb(
        paginaCelular(
          estilo: enderecoNoCelular('campo.css'),
          script: enderecoNoCelular('celular.js'),
          administrador: administrador,
        ),
        ContentType.html,
      );
    case '/aprovacoes' || '/aprovacoes.html':
      return ArquivoWeb(
        paginaAprovacoes(
          estilo: enderecoNoCelular('campo.css'),
          script: enderecoNoCelular('aprovacoes.js'),
        ),
        ContentType.html,
      );
  }
  final (:semVersao, :versao) = separarVersao(caminho);
  final fixo = _fixos[semVersao.substring(1)];
  return fixo == null
      ? null
      : ArquivoWeb(fixo.conteudo, fixo.tipo, paraSempre: versao == fixo.versao);
}
