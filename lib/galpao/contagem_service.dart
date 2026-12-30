import 'dart:math';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/galpao/contagem_galpao.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/logica/calculos_calda.dart';
import 'package:caderno_fazenda/logica/limites_de_bom_senso.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart'
    show arredondar;
import 'package:caderno_fazenda/repositories/repositorios.dart';

/// O que a pessoa escreveu para contar um produto, na [unidade] que escolheu
/// (`L`, `mL`, `kg`, `g` ou `ton`).
typedef PedidoDeContagem = ({
  int insumoId,
  double quantidade,
  String unidade,
  DateTime dia,
  bool antesDoServico,
});

/// O que muda se a contagem for guardada.
class PreviaDaContagem {
  final Insumo insumo;
  final ContagemConferida conferida;

  /// Como o saldo fica hoje, com o que entrou e saiu depois da contagem.
  final double saldo;

  /// Por que parece engano de digitação. Nulo no comum.
  final String? foraDoComum;

  const PreviaDaContagem({
    required this.insumo,
    required this.conferida,
    required this.saldo,
    required this.foraDoComum,
  });

  ContagemGalpao get contagem => conferida.contagem;
}

/// Contar o que tem no galpão, ver quanto faltou e desfazer.
class ContagemService {
  final Repositorios _repos;

  ContagemService(this._repos);

  /// Vê o que a contagem muda, sem guardar nada.
  Future<PreviaDaContagem> conferir(
    PedidoDeContagem pedido, {
    required DateTime agora,
    String por = '',
  }) async {
    final insumo = await _produto(pedido.insumoId);
    final (:quantidade, :medida) = _naMedidaDoGalpao(pedido);
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final dia = pedido.dia;
    if (dia.isAfter(hoje)) {
      throw DadoInvalidoException('dia da contagem', 'ainda não chegou');
    }
    if (dia.year < anoMinimoAplicacao) {
      throw DadoInvalidoException('dia da contagem', 'confira o ano');
    }

    final anterior = [
      for (final c in await _repos.contagens.listar(insumoId: insumo.id))
        if (c.medida == medida) c,
    ].lastOrNull;
    final movimentos = await movimentosDoGalpao(_repos, {
      insumo.id!,
    }, desde: anterior?.dia);
    final contagem = ContagemGalpao(
      insumoId: insumo.id!,
      medida: medida,
      quantidade: quantidade,
      dia: dia,
      antesDoServico: pedido.antesDoServico,
      // Hoje, o que já foi anotado já estava no galpão. De um dia que passou
      // não dá para saber: antes do serviço é cedo, e o caminhão veio depois.
      ultimaEntrada: pedido.antesDoServico && dia != hoje
          ? 0
          : movimentos.map((m) => m.entrada ?? 0).fold(0, max),
      por: por,
      quando: agora,
    );
    if (anterior != null && contagem.compararCom(anterior) < 0) {
      throw DadoInvalidoException(
        'dia da contagem',
        'esse produto já foi contado depois disso, em '
            '${formatarData(anterior.dia)}. Conte de novo com o dia de hoje, '
            'ou desfaça aquela contagem antes',
      );
    }

    final conferida = conferirContagens([?anterior, contagem], movimentos).last;
    final depois = depoisDaContagem(contagem, movimentos);
    return PreviaDaContagem(
      insumo: insumo,
      conferida: conferida,
      saldo: quantidade + depois.entrou - depois.usou,
      foraDoComum: _foraDoComum(conferida, hoje),
    );
  }

  /// Guarda a contagem. Sem [confirmado], lança [ValorForaDoComumException]
  /// quando parece engano de digitação.
  Future<PreviaDaContagem> guardar(
    PedidoDeContagem pedido, {
    required DateTime agora,
    required String por,
    required bool confirmado,
  }) async {
    final previa = await conferir(pedido, agora: agora, por: por);
    final motivo = previa.foraDoComum;
    if (motivo != null && !confirmado) {
      throw ValorForaDoComumException('quanto tem', motivo);
    }
    await _repos.contagens.incluir(
      previa.contagem,
      produto: previa.insumo.nome,
    );
    return previa;
  }

  /// Apaga a contagem [id] do produto: o saldo volta a ser contado sem ela.
  Future<({Insumo insumo, ContagemGalpao contagem})> desfazer(
    int id, {
    required int insumoId,
    required String por,
  }) async {
    final insumo = await _produto(insumoId);
    final contagem = (await _repos.contagens.listar(insumoId: insumoId))
        .where((c) => c.id == id)
        .firstOrNull;
    if (contagem == null) {
      throw const FormatException('Essa contagem já tinha sido desfeita.');
    }
    await _repos.contagens.remover(contagem, produto: insumo.nome, por: por);
    return (insumo: insumo, contagem: contagem);
  }

  /// As contagens de um produto, da mais nova para a mais antiga.
  Future<List<ContagemConferida>> doProduto(int insumoId) async {
    final contagens = await _repos.contagens.listar(insumoId: insumoId);
    if (contagens.isEmpty) {
      return const [];
    }
    return conferirContagens(
      contagens,
      await movimentosDoGalpao(_repos, {insumoId}),
    ).reversed.toList();
  }

  /// As contagens em que faltou produto, da mais nova para a mais antiga. Sem
  /// [inicio] e [fim], todas.
  Future<List<ContagemConferida>> comFalta({
    DateTime? inicio,
    DateTime? fim,
  }) async {
    final todas = await _repos.contagens.listar();
    bool noPeriodo(ContagemGalpao c) =>
        !(inicio != null && c.dia.isBefore(inicio)) &&
        !(fim != null && c.dia.isAfter(fim));
    final produtos = {
      for (final c in todas)
        if (noPeriodo(c)) c.insumoId,
    };
    if (produtos.isEmpty) {
      return const [];
    }
    final conferidas = conferirContagens(
      todas.where((c) => produtos.contains(c.insumoId)),
      await movimentosDoGalpao(_repos, produtos),
    );
    return [
      for (final c in conferidas.reversed)
        if (noPeriodo(c.contagem) && c.faltou > 0) c,
    ];
  }

  /// O produto já entrou no galpão ou já foi contado.
  Future<bool> temRegistro(int insumoId) async =>
      (await _repos.contagens.listar(insumoId: insumoId)).isNotEmpty ||
      (await movimentosDoGalpao(_repos, {
        insumoId,
      })).any((m) => m.entrada != null);

  /// Outra pessoa pode ter apagado o produto com a tela aberta.
  Future<Insumo> _produto(int id) async =>
      await _repos.insumos.buscarPorId(id) ??
      (throw DadoInvalidoException('produto', 'não está mais no cadastro'));

  static ({double quantidade, String medida}) _naMedidaDoGalpao(
    PedidoDeContagem pedido,
  ) {
    const campo = 'quanto tem';
    final quantidade = pedido.quantidade;
    if (!quantidade.isFinite || quantidade < 0) {
      throw DadoInvalidoException(campo, 'não pode ser menor que zero');
    }
    // A conversão recusa zero, que aqui quer dizer que acabou.
    final base = normalizarEntradaEstoque(
      quantidade == 0 ? 1 : quantidade,
      pedido.unidade,
    );
    if (base == null) {
      throw DadoInvalidoException('medida', 'use L, mL, kg, g ou ton');
    }
    final convertida = quantidade == 0 ? 0.0 : base.quantidadeBase;
    cabeNaColuna(convertida, campo, casas: 3, maximo: 999999999.999);
    return (
      quantidade: arredondar(convertida, 3),
      medida: base.unidadeDoseBase.split('/').first,
    );
  }

  static String? _foraDoComum(ContagemConferida c, DateTime hoje) {
    final dias = hoje.difference(c.contagem.dia).inDays;
    if (dias > diasAtrasContagemComum) {
      return 'esse dia já faz $dias dias';
    }
    final esperado = c.esperado ?? 0;
    final medida = c.contagem.medida;
    if (esperado <= 0 ||
        c.diferenca.abs() < contagemDiferencaMinima ||
        c.diferenca.abs() <= esperado * contagemDiferencaMaximaComum) {
      return null;
    }
    return 'o sistema dizia ${formatarCompacto(esperado, 2)} $medida e você '
        'contou ${formatarCompacto(c.contagem.quantidade, 3)} $medida. Confira '
        'a vírgula e a medida';
  }
}

/// O que entrou no galpão e o que foi aplicado dos [insumos], do dia [desde]
/// em diante (ou desde sempre), do banco ou da memória.
Future<List<MovimentoGalpao>> movimentosDoGalpao(
  Repositorios repos,
  Set<int> insumos, {
  DateTime? desde,
}) async {
  final leitor = repos.leitorConsultaMysql;
  if (leitor != null) {
    return leitor.movimentosDoGalpao(insumos, desde: desde);
  }
  bool conta(int? insumoId, DateTime dia) =>
      insumos.contains(insumoId) && !(desde != null && dia.isBefore(desde));
  return [
    for (final e in repos.entradasEstoque.listar())
      if (conta(e.insumoId, e.data))
        MovimentoGalpao(
          insumoId: e.insumoId,
          medida: e.unidadeBase.split('/').first,
          dia: e.data,
          entrada: e.id,
          quantidade: e.quantidadeBase,
        ),
    for (final a in await repos.aplicacoes.listarTodos())
      for (final item in a.insumos)
        if (item.doseRealizada case final dose?
            when conta(item.insumo.id, a.data))
          MovimentoGalpao(
            insumoId: item.insumo.id!,
            medida: item.unidade.texto.split('/').first,
            dia: a.data,
            quantidade: quantidadeProdutoPorHa(a.areaTotalHa, dose),
          ),
  ];
}
