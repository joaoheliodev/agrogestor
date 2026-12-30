import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/galpao/contagem_service.dart';
import 'package:caderno_fazenda/painel_web/acoes/campos_do_formulario.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/contagem_do_galpao.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';

/// Contar o que tem no galpão, pela tela de Estoque.
class AcoesEstoque {
  final Repositorios _repos;
  final ContagemService _contagem;
  final DateTime Function() _agora;

  AcoesEstoque(this._repos, {required this._agora})
    : _contagem = ContagemService(_repos);

  /// O recado que aparece enquanto a pessoa preenche a contagem.
  Future<Map<String, String>> previa(Map<String, List<String>> form) async {
    final ({Tom tom, String titulo, String texto}) recado;
    try {
      recado = recadoDaContagem(
        await _contagem.conferir(_pedido(form), agora: _agora()),
      );
    } on DadoInvalidoException catch (erro) {
      return _recado(Tom.pendente, 'Confira antes de guardar', erro.frase);
    } on FormatException catch (erro) {
      return _recado(Tom.pendente, 'Confira antes de guardar', erro.message);
    }
    return _recado(recado.tom, recado.titulo, recado.texto);
  }

  static Map<String, String> _recado(Tom tom, String titulo, String texto) => {
    'tom': tom.name,
    'titulo': titulo,
    'texto': texto,
  };

  Future<String> contar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final previa = await _contagem.guardar(
      _pedido(form),
      agora: _agora(),
      por: por,
      confirmado: form.confirmado,
    );
    _repos.auditoria.registrar(
      tabela: 'contagem_galpao',
      chaveRegistro: '${previa.contagem.id}',
      acao: 'CADASTRO',
      resumo: 'Contagem de ${previa.insumo.nome}',
      origem: por,
    );
    return contagemGuardada(previa);
  }

  Future<String> desfazer(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final (:insumo, :contagem) = await _contagem.desfazer(
      form.id('contagem_id', 'a contagem'),
      insumoId: form.id('insumo_id', 'o produto'),
      por: por,
    );
    _repos.auditoria.registrar(
      tabela: 'contagem_galpao',
      chaveRegistro: '${contagem.id}',
      acao: 'EXCLUSAO',
      resumo: 'Contagem de ${insumo.nome} desfeita',
      origem: por,
    );
    return 'Contagem de ${insumo.nome} desfeita. O saldo voltou a ser contado '
        'sem ela.';
  }

  static PedidoDeContagem _pedido(Map<String, List<String>> form) => (
    insumoId: form.id('insumo_id', 'o produto'),
    quantidade:
        form.numero('quantidade', 'em "Quanto tem"', exemplo: '37,5') ??
        (throw const FormatException(
          'Escreva quanto tem. Se acabou, escreva 0.',
        )),
    unidade: form.texto('unidade') ?? '',
    dia: form.data('dia', 'o dia da contagem'),
    antesDoServico: form.texto('momento') == 'antes',
  );
}
