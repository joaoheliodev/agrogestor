import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/gravador_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// O valor combinado de cada gasto fixo e o que fazer quando um mês vem
/// diferente.
class FixosService {
  final GravadorDespesas gravador;

  FixosService(this.gravador);

  /// [conta] passa a vir todo mês com [valor], a partir de [aPartirDe]. Os
  /// meses antes disso continuam comparados com o valor da época.
  ///
  /// Com [contaNova], o tipo de gasto é criado agora. [visto] é o
  /// [retratoDoCombinado] que a tela mostrou (ver [exigirComoVisto]).
  Future<void> definir({
    required String conta,
    bool contaNova = false,
    String observacao = '',
    required double valor,
    required Competencia aPartirDe,
    int? diaVencimento,
    double variacao = 0,
    required String por,
    String? visto,
  }) async {
    exigirPositivo(valor, 'valor de todo mês');
    if (diaVencimento != null && (diaVencimento < 1 || diaVencimento > 31)) {
      throw DadoInvalidoException('dia do vencimento', 'use de 1 a 31');
    }
    if (!variacao.isFinite || variacao < 0) {
      throw DadoInvalidoException(
        'quanto pode variar',
        'não pode ser negativo',
      );
    }
    if (variacao >= valor) {
      throw DadoInvalidoException(
        'quanto pode variar',
        'precisa ser menor que o valor de todo mês, senão nunca avisa',
      );
    }
    await gravador.mudar(por, (dados) {
      final ContaDespesa cadastro;
      if (contaNova) {
        cadastro = tipoNovo(dados, conta, observacao: observacao);
        dados.contas.add(cadastro);
      } else {
        cadastro = _contaDoCadastro(dados, conta);
        exigirComoVisto(visto, retratoDoCombinado(dados, conta), 'gasto fixo');
      }
      _trocarValor(
        dados,
        cadastro,
        TipoConta.fixa,
        aPartirDe: aPartirDe,
        valor: valor,
        diaVencimento: diaVencimento,
        variacao: variacao,
      );
    });
  }

  /// [conta] não vem mais todo mês a partir de [aPartirDe].
  ///
  /// [visto] é o [retratoDoFixo] que a tela mostrou, aqui e nos outros dois.
  Future<void> encerrar({
    required String conta,
    required Competencia aPartirDe,
    required String por,
    String? visto,
  }) async {
    await gravador.mudar(por, (dados) {
      if (visto != null) {
        _fixoDoMes(dados, conta, aPartirDe, visto: visto);
      }
      _trocarValor(
        dados,
        _contaDoCadastro(dados, conta),
        TipoConta.variavel,
        aPartirDe: aPartirDe,
        valor: 0,
      );
    });
  }

  /// O que veio em [mes] passa a ser o valor combinado dali para a frente.
  Future<void> mudouDeVez({
    required String conta,
    required Competencia mes,
    required String por,
    String? visto,
  }) async {
    await gravador.mudar(por, (dados) {
      final veio = _fixoDoMes(dados, conta, mes, visto: visto);
      if (veio.vezes == 0) {
        throw DadoInvalidoException(
          'gasto fixo',
          'ainda não há valor lançado em ${mes.porExtenso}',
        );
      }
      _trocarValor(
        dados,
        _contaDoCadastro(dados, conta),
        TipoConta.fixa,
        aPartirDe: mes,
        valor: veio.lancado,
        diaVencimento: veio.fixo.diaVencimento,
        variacao: veio.fixo.variacao < veio.lancado ? veio.fixo.variacao : 0,
      );
    });
  }

  /// Só em [mes] veio diferente (ou não veio): o combinado não muda e o aviso
  /// sai.
  Future<void> foiSoNesteMes({
    required String conta,
    required Competencia mes,
    required String explicacao,
    required String por,
    String? visto,
  }) async {
    final texto = textoCheioAte(explicacao, 'por que veio diferente', 255);
    await gravador.mudar(por, (dados) {
      final veio = _fixoDoMes(dados, conta, mes, visto: visto);
      final nova = ExplicacaoFixo(
        conta: veio.conta,
        mes: mes,
        texto: texto,
        valorVisto: veio.lancado,
        por: por,
        em: gravador.hoje,
      );
      final i = dados.explicacoesFixos.indexWhere(
        (e) => e.mes == mes && normalizar(e.conta) == normalizar(conta),
      );
      if (i < 0) {
        dados.explicacoesFixos.add(nova);
      } else {
        final id = dados.explicacoesFixos[i].id;
        dados.explicacoesFixos[i] = id == null ? nova : nova.comId(id);
      }
    });
  }

  FixoDoMes _fixoDoMes(
    DadosDespesas dados,
    String conta,
    Competencia mes, {
    String? visto,
  }) {
    final fixo =
        GastosFixos(dados, gravador.hoje)
            .doMes(mes)
            .where((f) => normalizar(f.conta) == normalizar(conta))
            .firstOrNull ??
        (throw DadoInvalidoException(
          'gasto fixo',
          '"$conta" não é fixo em ${mes.porExtenso}',
        ));
    exigirComoVisto(visto, retratoDoFixo(fixo), 'gasto fixo');
    return fixo;
  }

  static ContaDespesa _contaDoCadastro(DadosDespesas dados, String nome) =>
      dados.conta(nome) ??
      (throw DadoInvalidoException(
        'tipo de gasto',
        'não achei "$nome" nos tipos de gasto',
      ));

  /// Põe o valor combinado de [conta] a partir de um mês, no lugar do que já
  /// houver nesse mês.
  static void _trocarValor(
    DadosDespesas dados,
    ContaDespesa conta,
    TipoConta tipo, {
    required Competencia aPartirDe,
    required double valor,
    int? diaVencimento,
    double variacao = 0,
  }) {
    if (conta.tipo != tipo) {
      dados.contas[dados.contas.indexOf(conta)] = conta.copiar(tipo: tipo);
    }
    final i = dados.valoresFixos.indexWhere(
      (f) =>
          f.aPartirDe == aPartirDe &&
          normalizar(f.conta) == normalizar(conta.nome),
    );
    final novo = ValorFixo(
      id: i < 0 ? null : dados.valoresFixos[i].id,
      conta: conta.nome,
      aPartirDe: aPartirDe,
      valor: valor,
      diaVencimento: diaVencimento,
      variacao: variacao,
    );
    if (i < 0) {
      dados.valoresFixos.add(novo);
    } else {
      dados.valoresFixos[i] = novo;
    }
  }
}
