import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/gravador_despesas.dart';
import 'package:caderno_fazenda/despesas/leitor_extrato.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';

/// O extrato do banco: trazer, conferir com o que foi lançado e resolver o que
/// ninguém lançou.
///
/// Lançar um gasto a partir de uma saída do banco é com o `DespesasService`
/// (`NovoGasto.idSaida`).
class BancoService {
  final GravadorDespesas gravador;

  BancoService(this.gravador);

  /// Lê o arquivo que a pessoa escolheu.
  ExtratoLido ler(List<int> arquivo) =>
      lerExtratoOfx(arquivo, hoje: gravador.hoje);

  /// O que vai acontecer se o [extrato] for guardado. Não grava nada.
  Future<ResultadoDoExtrato> previa(ExtratoLido extrato) async {
    final dados = await gravador.carregar();
    return guardarExtrato(dados.copiar(), extrato, por: '', agora: _agora);
  }

  Future<ResultadoDoExtrato> guardar(
    ExtratoLido extrato, {
    required String por,
  }) async {
    late ResultadoDoExtrato resultado;
    await gravador.mudar(por, (dados) {
      resultado = guardarExtrato(dados, extrato, por: por, agora: _agora);
    });
    return resultado;
  }

  /// Agora, sem os milissegundos: o banco guarda só até o segundo.
  DateTime get _agora {
    final a = gravador.agora();
    return DateTime(a.year, a.month, a.day, a.hour, a.minute, a.second);
  }

  /// Tira tudo o que veio num extrato trazido por engano. Os gastos lançados
  /// continuam; os cheques que ele tinha dado baixa voltam a ficar em aberto.
  ///
  /// Devolve os pagamentos que estavam ligados a ele.
  Future<List<Pagamento>> desfazer(
    DateTime trazidoEm, {
    required String por,
  }) async {
    late List<Pagamento> soltos;
    await gravador.mudar(por, (dados) {
      final extrato = extratosTrazidos(dados)
          .where((e) => e.em == trazidoEm)
          .firstOrNull;
      if (extrato == null) {
        throw DadoInvalidoException('extrato', 'este extrato já foi tirado');
      }
      soltos = tirarExtrato(dados, extrato);
    });
    return soltos;
  }

  /// Diz por que uma saída não é um gasto da fazenda ("foi para a poupança").
  /// Ela sai dos avisos e aparece no extrato com a explicação.
  Future<SaidaDoBanco> explicar(
    int idSaida,
    String explicacao, {
    required String por,
  }) async {
    final texto = textoCheioAte(explicacao, 'explicação', 255);
    return _mudarSaida(idSaida, por, (situacao) {
      if (!situacao.pendente) {
        throw DadoInvalidoException(
          'extrato do banco',
          'essa saída já está resolvida',
        );
      }
      return situacao.saida.explicadaCom(texto, por: por, em: gravador.hoje);
    });
  }

  /// Volta uma saída para a lista do que falta resolver.
  Future<SaidaDoBanco> tirarExplicacao(int idSaida, {required String por}) =>
      _mudarSaida(idSaida, por, (situacao) => situacao.saida.explicadaCom(''));

  Future<SaidaDoBanco> _mudarSaida(
    int id,
    String por,
    SaidaDoBanco Function(SituacaoDaSaida) mudar,
  ) async {
    late SaidaDoBanco mudada;
    await gravador.mudar(por, (dados) {
      final situacao = saidaComId(dados, id);
      mudada = mudar(situacao);
      final i = dados.saidasDoBanco.indexOf(situacao.saida);
      dados.saidasDoBanco[i] = mudada;
    });
    return mudada;
  }

  /// Diz quais pagamentos já lançados uma saída pagou. Podem ser vários: a
  /// fatura do cartão, o dinheiro sacado para pagar três pessoas.
  Future<SituacaoDaSaida> ligar(
    int idSaida,
    Set<int> idsPagamentos, {
    required String por,
  }) async {
    if (idsPagamentos.isEmpty) {
      throw DadoInvalidoException(
        'pagamento',
        'marque pelo menos um pagamento da lista',
      );
    }
    final salvo = await gravador.mudar(por, (dados) {
      final escolhidos = [
        for (final p in dados.pagamentos)
          if (idsPagamentos.contains(p.id)) p,
      ];
      if (escolhidos.length != idsPagamentos.length ||
          escolhidos.any((p) => p.conferidoNoBanco)) {
        throw DadoInvalidoException(
          'pagamento',
          'um dos pagamentos marcados já mudou. Abra a lista de novo',
        );
      }
      ligarOsEscolhidos(dados, idSaida, escolhidos);
    });
    return saidaComId(salvo, idSaida);
  }

  /// Desfaz a ligação de um pagamento com o extrato. O cheque volta a ficar em
  /// aberto e a saída volta para a lista do que falta resolver.
  Future<Pagamento> desligar(int idPagamento, {required String por}) async {
    late Pagamento solto;
    await gravador.mudar(por, (dados) {
      final pagamento = dados.pagamentos
          .where((p) => p.id == idPagamento && p.conferidoNoBanco)
          .firstOrNull;
      if (pagamento == null) {
        throw DadoInvalidoException(
          'pagamento',
          'esse pagamento já não está ligado ao extrato',
        );
      }
      solto = desligarDaSaida(dados, pagamento);
    });
    return solto;
  }

  /// Anota quanto tem no banco hoje, para saber quanto já está comprometido com
  /// cheques.
  Future<SaldoDoBanco> anotarSaldoDeHoje({
    String contaBanco = '',
    required double valor,
    required String por,
  }) async {
    if (!valor.isFinite || valor.abs() >= 1e12) {
      throw DadoInvalidoException('saldo', 'confira o valor');
    }
    final saldo = SaldoDoBanco(
      contaBanco: textoAte(contaBanco, 'conta do banco', 60),
      data: gravador.hoje,
      valor: valor,
      por: por,
    );
    await gravador.mudar(por, (dados) => anotarSaldo(dados, saldo));
    return saldo;
  }
}
