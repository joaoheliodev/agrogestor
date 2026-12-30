import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/models/unidade_dose.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/painel_web/acoes/campos_do_formulario.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_preco.dart';
import 'package:caderno_fazenda/preco/preco_insumo.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';

/// Guardar o preço dos produtos, pela tela **Preço**.
class AcoesPreco {
  final Repositorios _repos;

  AcoesPreco(this._repos);

  /// Grava os preços em que a pessoa mexeu. Campo apagado tira o preço.
  Future<String> salvar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final guardados = await _repos.precos.listar();
    final mudancas = <ProdutoEMedida, double?>{};
    final nomes = <int, String>{};
    final altos = <String>[];
    for (final insumo in await _repos.insumos.listarTodos()) {
      final id = insumo.id!;
      for (final (:campo, :unidade) in _camposDe(id, form)) {
        final preco = _preco(form, campo, insumo.nome);
        final mostrado = form.numero('era_$campo', 'no preço');
        if (mesmoPreco(preco, mostrado)) {
          continue;
        }
        final produto = (insumoId: id, unidade: unidade);
        final guardado = guardados[produto];
        if (mesmoPreco(preco, guardado)) {
          continue;
        }
        if (!mesmoPreco(guardado, mostrado)) {
          throw FormatException(
            'O preço de ${insumo.nome} mudou enquanto você escrevia: agora '
            '${guardado == null ? 'está sem preço' : 'é R\$ ${escreverPreco(guardado)}'}. '
            'Confira e escreva de novo.',
          );
        }
        if (preco != null && preco > precoInsumoMaximoComum) {
          altos.add(
            '${insumo.nome} a R\$ ${escreverPreco(preco)} por '
            '${unidade.porExtenso}',
          );
        }
        mudancas[produto] = preco;
        nomes[id] = insumo.nome;
      }
    }
    if (mudancas.isEmpty) {
      return 'Nenhum preço mudou.';
    }
    if (altos.isNotEmpty && !form.confirmado) {
      throw ValorForaDoComumException('confira a vírgula', nomesJuntos(altos));
    }
    await _repos.precos.salvar(mudancas, nomes: nomes, por: por);
    final feito = _oQueFez(mudancas, nomes);
    _repos.auditoria.registrar(
      tabela: 'preco_insumo',
      chaveRegistro: mudancas.keys.map((p) => p.insumoId).toSet().join(', '),
      acao: 'ALTERACAO',
      resumo: feito,
      origem: por,
    );
    return feito;
  }

  /// Os campos de preço do produto que vieram no formulário. Produto que ainda
  /// não teve entrada nem aplicação vem com a medida para escolher.
  static List<({String campo, UnidadeDose unidade})> _camposDe(
    int id,
    Map<String, List<String>> form,
  ) => [
    for (final unidade in UnidadeDose.values)
      if (form.containsKey(campoDoPreco(id, unidade)))
        (campo: campoDoPreco(id, unidade), unidade: unidade),
    if (form.texto(campoDoPreco(id)) != null)
      (
        campo: campoDoPreco(id),
        unidade: UnidadeDose.values.firstWhere(
          (u) => u.medida == form.texto('medida_$id'),
          orElse: () => throw const FormatException(
            'Escolha se o preço é por litro ou por quilo.',
          ),
        ),
      ),
  ];

  static double? _preco(
    Map<String, List<String>> form,
    String campo,
    String nome,
  ) {
    final preco = form.numero(campo, 'no preço de $nome', exemplo: '45,90');
    final oQue = 'preço de $nome';
    if (preco == null) {
      return null;
    }
    if (preco <= 0) {
      throw DadoInvalidoException(
        oQue,
        'escreva um número maior que zero, ou deixe em branco',
      );
    }
    cabeNaColuna(preco, oQue, casas: casasDoPreco, maximo: precoMaximoNoBanco);
    return preco;
  }

  static String _oQueFez(
    Map<ProdutoEMedida, double?> mudancas,
    Map<int, String> nomes,
  ) {
    String quais(bool Function(double? preco) escolhe) {
      final ids = {
        for (final MapEntry(:key, :value) in mudancas.entries)
          if (escolhe(value)) key.insumoId,
      };
      return ids.length > 3
          ? '${ids.length} produtos'
          : ids.map((id) => nomes[id]).join(', ');
    }

    final salvos = quais((p) => p != null);
    final tirados = quais((p) => p == null);
    return [
      if (salvos.isNotEmpty) 'Preço salvo: $salvos.',
      if (tirados.isNotEmpty) 'Preço tirado: $tirados.',
    ].join(' ');
  }
}
