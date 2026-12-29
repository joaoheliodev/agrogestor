import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/gravador_despesas.dart';
import 'package:caderno_fazenda/despesas/juntar_planilha.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/novo_gasto.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

export 'package:caderno_fazenda/despesas/novo_gasto.dart';

/// Resumo de uma aba lida para prévia de importação CSV.
class ResumoAbaImportacao {
  final AbaDespesas aba;
  final int atuais;
  final int naPlanilha;
  final int novos;
  final int alterados;

  /// O que veio da planilha antes, não está mais nela e vai sair daqui.
  final List<String> saem;
  final List<String> avisos;

  const ResumoAbaImportacao({
    required this.aba,
    required this.atuais,
    required this.naPlanilha,
    required this.novos,
    required this.alterados,
    required this.saem,
    required this.avisos,
  });
}

/// Prévia completa de importação CSV antes de gravar no repositório.
class PreviaImportacaoDespesas {
  final Map<AbaDespesas, LeituraDespesas> leituras;
  final List<ResumoAbaImportacao> resumos;
  final List<String> abasMantidas;

  /// Quantos gastos foram lançados aqui: a planilha não mexe neles.
  final int gastosDoSistema;

  const PreviaImportacaoDespesas({
    required this.leituras,
    required this.resumos,
    required this.abasMantidas,
    required this.gastosDoSistema,
  });
}

/// Resultado da importação confirmada.
class ResultadoImportacaoDespesas {
  final int contas;
  final int contasDoMes;
  final int pagamentos;
  final int problemas;

  const ResultadoImportacaoDespesas({
    required this.contas,
    required this.contasDoMes,
    required this.pagamentos,
    required this.problemas,
  });
}

/// Lê uma data (`dd/mm/aaaa`, `aaaa-mm-dd` ou `dd/mm` sem ano).
///
/// Quando vier sem ano (`dd/mm`) e [confirmarSemAno] for `false`, lança
/// [ValorForaDoComumException] pedindo confirmação para usar o ano de [hoje].
DateTime lerDataDespesa(
  String texto,
  DateTime hoje, {
  required String campo,
  bool confirmarSemAno = false,
}) {
  final limpo = texto.trim();
  if (limpo.isEmpty) {
    throw DadoInvalidoException(campo, 'preencha a data');
  }
  final semAno = RegExp(r'^(\d{1,2})/(\d{1,2})$').firstMatch(limpo);
  if (semAno != null) {
    final data = lerDataBr('$limpo/${hoje.year}');
    if (data == null) {
      throw DadoInvalidoException(
        campo,
        'data inválida (use dia/mês/ano, ex.: 05/10/${hoje.year})',
      );
    }
    if (!confirmarSemAno) {
      throw ValorForaDoComumException(
        campo,
        'Data sem ano: você quis dizer ${dataBr(data)}?',
      );
    }
    return data;
  }
  final data = lerDataBr(limpo);
  if (data == null) {
    throw DadoInvalidoException(
      campo,
      'data inválida (use dia/mês/ano, ex.: 05/10/${hoje.year})',
    );
  }
  return data;
}

/// Um valor tantas vezes maior que o maior já lançado naquele tipo é quase
/// sempre vírgula esquecida.
const int _vezesOMaiorValorComum = 10;

/// Com menos gastos que isto num tipo ainda não dá para saber o que é comum.
const int _gastosParaSaberOComum = 3;

/// Uma data mais longe que isto de hoje é quase sempre o ano digitado errado.
/// Um prazo pode ir até a outra safra.
const int _diasNoFuturoComuns = 62;
const int _diasDePrazoComuns = 366;
const int _diasNoPassadoComuns = 366;

/// As regras de lançar, corrigir, pagar e apagar gastos, e de dar baixa em
/// cheque.
///
/// Tudo o que muda alguma coisa passa pelo [gravador], um pedido por vez:
/// recarrega os dados, confere as regras, muda e grava só a diferença.
class DespesasService {
  /// Por onde passa tudo o que muda os gastos.
  final GravadorDespesas gravador;

  DespesasService(DespesasRepository repo, {DateTime Function()? agora})
    : gravador = GravadorDespesas(repo, agora: agora);

  DateTime get _hoje => gravador.hoje;

  String get origem => gravador.origem;

  Future<DadosDespesas> carregar() => gravador.carregar();

  // -------------------------------------------------------------------------
  // Tipos de gasto
  // -------------------------------------------------------------------------

  /// Cadastra um tipo de gasto novo.
  Future<ContaDespesa> cadastrarConta({
    required String nome,
    required TipoConta tipo,
    String observacao = '',
    String por = '',
  }) async {
    late ContaDespesa nova;
    final salvo = await gravador.mudar(por, (dados) {
      nova = tipoNovo(dados, nome, tipo: tipo, observacao: observacao);
      dados.contas.add(nova);
    });
    return salvo.conta(nova.nome)!;
  }

  /// Marca um tipo de gasto como em uso ou fora de uso.
  Future<ContaDespesa> alternarEmUsoConta({
    required String nome,
    required bool emUso,
    String por = '',
  }) async {
    final salvo = await gravador.mudar(por, (dados) {
      final conta = _contaDoCadastro(dados, nome);
      dados.contas[dados.contas.indexOf(conta)] = conta.copiar(emUso: emUso);
    });
    return salvo.conta(nome)!;
  }

  static ContaDespesa _contaDoCadastro(DadosDespesas dados, String nome) =>
      dados.conta(nome) ??
      (throw DadoInvalidoException(
        'tipo de gasto',
        'não achei "$nome" nos tipos de gasto',
      ));

  // -------------------------------------------------------------------------
  // Gastos
  // -------------------------------------------------------------------------

  /// Lança um gasto e, se ele já foi pago, o pagamento junto.
  ///
  /// Sem [confirmado], lança [ValorForaDoComumException] quando parece engano:
  /// gasto que já está lançado, cheque com número repetido, valor muito maior
  /// que o de costume ou data longe de hoje.
  Future<ResultadoGasto> lancarGasto(
    NovoGasto gasto, {
    required String por,
    bool confirmado = false,
  }) async =>
      (await lancarGastos([gasto], por: por, confirmado: confirmado)).single;

  /// Lança vários gastos de uma vez, todos ou nenhum. Ver [lancarGasto].
  Future<List<ResultadoGasto>> lancarGastos(
    List<NovoGasto> gastos, {
    required String por,
    bool confirmado = false,
  }) async {
    late List<ContaDoMes> novos;
    final salvo = await gravador.mudar(por, (dados) {
      final avisos = <String>[];
      novos = _acrescentar(dados, gastos, por, avisos);
      perguntarSeEstranho('gasto', avisos, confirmado);
    });
    return [for (final g in novos) _resultado(salvo, g.conta, g.mes, g.numero)];
  }

  /// O que [lancarGastos] perguntaria sobre os [gastos], sem gravar nada.
  Future<List<String>> conferirGastos(List<NovoGasto> gastos) async {
    final avisos = <String>[];
    _acrescentar((await carregar()).copiar(), gastos, '', avisos);
    return avisos;
  }

  /// Põe os [gastos] nos [dados], cada um com o pagamento dele, e junta aos
  /// [avisos] o que parece engano.
  List<ContaDoMes> _acrescentar(
    DadosDespesas dados,
    List<NovoGasto> gastos,
    String por,
    List<String> avisos,
  ) {
    // Um índice só para a turma toda: com anos de gastos, refazer pesa.
    final indice = dados.indice;
    final semSaida = <Pagamento>[];
    final novos = [
      for (final g in gastos)
        _acrescentarUm(dados, indice, g, por, avisos, semSaida),
    ];
    // Todos juntos: um por vez, o Pix de um pegava a saída do banco de outro
    // que recebeu o mesmo valor.
    ligarSozinho(dados, pagamentos: semSaida);
    return novos;
  }

  /// Um dos gastos de [_acrescentar]. O pagamento que não diz qual é a saída
  /// do banco vai para [semSaida].
  ContaDoMes _acrescentarUm(
    DadosDespesas dados,
    IndiceDespesas indice,
    NovoGasto gasto,
    String por,
    List<String> avisos,
    List<Pagamento> semSaida,
  ) {
    final origem = gasto.origem;
    // Sem número, o acerto ainda vai ser gravado: é só uma conferência.
    if (origem?.id != null && _daOrigem(dados, origem!) != null) {
      throw DadoInvalidoException('gasto', 'este acerto já foi lançado');
    }
    final cadastro = _contaParaLancar(dados, gasto);
    final mes = gasto.mes ?? Competencia.de(gasto.data);
    final novo = _montarGasto(
      gasto,
      cadastro: cadastro,
      mes: mes,
      numero: dados.proximoNumero(cadastro.nome, mes),
      lancadoPor: por,
      lancadoEm: gravador.agora(),
      explicadoPor: por,
    );
    avisos.addAll(_avisosDoGasto(dados, indice, novo));
    Pagamento? pago;
    if (gasto.pagamento case final pagamento?) {
      final List<String> avisosDoPagamento;
      (pago, avisosDoPagamento) = _montarPagamento(
        dados,
        novo,
        pagamento,
        valor: novo.valor,
      );
      avisos.addAll(avisosDoPagamento);
    }
    dados.contasDoMes.add(novo);
    if (pago != null) {
      dados.pagamentos.add(pago);
      if (gasto.idSaida case final saida?) {
        ligarOsEscolhidos(dados, saida, [pago]);
      } else {
        semSaida.add(pago);
      }
    }
    return novo;
  }

  ResultadoGasto _resultado(
    DadosDespesas dados,
    String conta,
    Competencia mes,
    int numero,
  ) {
    final gasto = dados
        .gastosDe(conta, mes)
        .firstWhere((g) => g.numero == numero);
    return ResultadoGasto(
      gasto,
      dados.pagamentosDe(gasto).lastOrNull,
      fixoDiferente: GastosFixos(dados, _hoje)
          .doMes(mes)
          .where((f) => f.alerta && normalizar(f.conta) == normalizar(conta))
          .firstOrNull,
    );
  }

  /// O tipo do gasto no cadastro. Cria quando foi pedido, ou quando o gasto
  /// vem de outra parte do sistema.
  static ContaDespesa _contaParaLancar(DadosDespesas dados, NovoGasto gasto) {
    final existente = dados.conta(gasto.conta);
    if (existente != null) {
      return existente;
    }
    if (!gasto.contaNova && gasto.origem == null) {
      return _contaDoCadastro(dados, gasto.conta);
    }
    final nova = tipoNovo(dados, gasto.conta);
    dados.contas.add(nova);
    return nova;
  }

  /// O gasto pronto para guardar, com tudo conferido.
  static ContaDoMes _montarGasto(
    NovoGasto g, {
    int? id,
    required ContaDespesa cadastro,
    required Competencia mes,
    required int numero,
    required String lancadoPor,
    required DateTime? lancadoEm,
    required String explicadoPor,
    OrigemGasto? origem,
  }) {
    exigirPositivo(g.valor, 'valor do gasto');
    final descricao = textoAte(g.descricao, 'o que foi', 160);
    if (descricao.isEmpty &&
        cadastro.tipo == TipoConta.variavel &&
        !g.naoIdentificado) {
      throw DadoInvalidoException(
        'o que foi',
        'escreva o que foi comprado ou pago, por exemplo "200 litros de '
            'diesel". Se ninguém souber, marque "Não sei o que foi"',
      );
    }
    final valor = centavos(g.valor);
    final explicacao = g.naoIdentificado
        ? textoAte(g.explicacao, 'explicação', 255)
        : '';
    return ContaDoMes(
      id: id,
      conta: cadastro.nome,
      mes: mes,
      numero: numero,
      valor: valor,
      vencimento: g.vencimento,
      observacao: textoAte(g.observacao, 'observação', 255),
      descricao: descricao,
      data: g.data,
      pessoas: dividirEntre(valor, g.pessoas),
      naoIdentificado: g.naoIdentificado,
      explicacao: explicacao,
      explicadoPor: explicacao.isEmpty ? '' : explicadoPor,
      explicadoEm: explicacao.isEmpty ? null : lancadoEm,
      origem: origem ?? g.origem,
      lancadoPor: lancadoPor,
      lancadoEm: lancadoEm,
    );
  }

  /// O que parece engano em [novo], perto do que há em [dados]. Do [indice] só
  /// se usam os nomes.
  List<String> _avisosDoGasto(
    DadosDespesas dados,
    IndiceDespesas indice,
    ContaDoMes novo,
  ) {
    final avisos = <String>[];
    final conta = indice.nome(novo.conta);
    final doTipo = [
      for (final g in dados.contasDoMes)
        if (!_mesmo(g.id, novo.id) && indice.nome(g.conta) == conta) g,
    ];
    final noMes = doTipo.where((g) => g.mes == novo.mes);
    final identidade = identidadeDoGasto(indice, novo);
    final igual = noMes.where(
      (g) => identidadeDoGasto(indice, g) == identidade,
    );
    final fixa = dados.conta(novo.conta)?.tipo == TipoConta.fixa;
    if (igual.isNotEmpty) {
      avisos.add(
        'Este gasto parece já lançado: ${_descrever(igual.first)}. Se é '
        'outro, confirme.',
      );
    } else if (fixa && novo.id == null && noMes.isNotEmpty) {
      avisos.add(
        '${novo.conta} de ${novo.mes.porExtenso} já foi lançado: '
        '${_descrever(noMes.first)}. Se é mais um, confirme.',
      );
    }
    // O valor que vem de outra parte do sistema é conta feita: não tem vírgula
    // para esquecer.
    if (novo.origem == null && doTipo.length >= _gastosParaSaberOComum) {
      final maior = doTipo.fold(0.0, (m, g) => g.valor > m ? g.valor : m);
      if (maior > 0 && novo.valor > maior * _vezesOMaiorValorComum) {
        avisos.add(
          '${reais(novo.valor)} é muito mais que o maior gasto de '
          '${novo.conta} até hoje (${reais(maior)}). Confira a vírgula.',
        );
      }
    }
    final data = novo.data!;
    _estranharOAno(avisos, 'dia do gasto', data);
    _estranharOAno(
      avisos,
      'vencimento',
      novo.vencimento,
      noFuturo: _diasDePrazoComuns,
    );
    final meses = (novo.mes.ano - data.year) * 12 + novo.mes.mes - data.month;
    if (meses.abs() > 12) {
      avisos.add(
        'O gasto do dia ${dataBr(data)} está como de ${novo.mes.porExtenso}. '
        'Confira o mês.',
      );
    }
    return avisos;
  }

  /// Recusa o ano que não existe e põe nos [avisos] a data que está longe de
  /// hoje.
  void _estranharOAno(
    List<String> avisos,
    String campo,
    DateTime? dia, {
    int noFuturo = _diasNoFuturoComuns,
  }) {
    if (dia == null) {
      return;
    }
    exigirAnoPossivel(dia, campo);
    final dias = diasEntre(_hoje, dia);
    if (dias > noFuturo || dias < -_diasNoPassadoComuns) {
      avisos.add(
        '${dataBr(dia)}, no $campo, está longe de hoje. Confira o ano.',
      );
    }
  }

  /// Se os dois números são do mesmo registro. Sem número é outro, que ainda
  /// vai ser gravado.
  static bool _mesmo(int? a, int? b) => a != null && a == b;

  static String _descrever(ContaDoMes g) => [
    if (g.descricao.isNotEmpty) g.descricao,
    reais(g.valor),
    if (g.data != null) 'do dia ${dataBr(g.data!)}',
    if (g.lancadoPor.isNotEmpty) 'por ${g.lancadoPor}',
  ].join(', ');

  /// Corrige um gasto. [novo] traz como ele deve ficar; a parte do pagamento é
  /// ignorada (ver [mudarPagamento]).
  ///
  /// Se o gasto tinha um pagamento só, do valor inteiro, o pagamento acompanha
  /// o valor novo.
  ///
  /// [visto] é o [retratoDoGasto] que a tela mostrou (ver [exigirComoVisto]).
  Future<ContaDoMes> mudarGasto(
    int id,
    NovoGasto novo, {
    required String por,
    bool confirmado = false,
    String? visto,
  }) async {
    final salvo = await gravador.mudar(por, (dados) {
      final antigo = _gastoQuePodeMudar(dados, id);
      exigirComoVisto(visto, retratoDoGasto(antigo), 'gasto');
      final cadastro = _contaParaLancar(dados, novo);
      final mes = novo.mes ?? Competencia.de(novo.data);
      final mesmoLugar =
          mes == antigo.mes &&
          normalizar(cadastro.nome) == normalizar(antigo.conta);
      final mudado = _montarGasto(
        novo,
        id: id,
        cadastro: cadastro,
        mes: mes,
        numero: mesmoLugar
            ? antigo.numero
            : dados.proximoNumero(cadastro.nome, mes),
        lancadoPor: antigo.lancadoPor,
        lancadoEm: antigo.lancadoEm,
        explicadoPor: por,
        origem: antigo.origem,
      );
      final avisos = _avisosDoGasto(dados, dados.indice, mudado);
      perguntarSeEstranho('gasto', avisos, confirmado);
      _trocarGasto(dados, antigo, mudado);
    });
    return salvo.gastoComId(id)!;
  }

  /// Põe [mudado] no lugar de [antigo]. Os pagamentos vão junto com o gasto que
  /// mudou de tipo, de mês ou de valor.
  static void _trocarGasto(
    DadosDespesas dados,
    ContaDoMes antigo,
    ContaDoMes mudado,
  ) {
    final pagamentos = dados.pagamentosDe(antigo);
    final pago = centavos(pagamentos.fold(0.0, (s, p) => s + p.valor));
    final mudouOValor = (mudado.valor - antigo.valor).abs() > 0.005;
    final acompanha =
        mudouOValor &&
        pagamentos.length == 1 &&
        (pago - antigo.valor).abs() <= 0.005;
    if (acompanha && pagamentos.single.conferidoNoBanco) {
      throw DadoInvalidoException(
        'valor do gasto',
        'o pagamento de ${reais(pago)} já foi conferido com o extrato do '
            'banco. Desfaça a ligação na aba Banco antes de mudar o valor',
      );
    }
    if (mudouOValor && !acompanha && pago - mudado.valor > 0.005) {
      throw DadoInvalidoException(
        'valor do gasto',
        'já foram pagos ${reais(pago)}. Corrija o pagamento primeiro',
      );
    }
    for (final p in pagamentos) {
      final levado = p.copiar(
        conta: mudado.conta,
        mesDaConta: mudado.mes,
        numeroDaConta: mudado.numero,
      );
      dados.pagamentos[dados.pagamentos.indexOf(p)] = acompanha
          ? levado.comValor(mudado.valor)
          : levado;
    }
    dados.contasDoMes[dados.contasDoMes.indexOf(antigo)] = mudado;
    if (acompanha) {
      ligarSozinho(dados, pagamentos: dados.pagamentosDe(mudado));
    }
  }

  /// Apaga um gasto com os pagamentos e os recibos dele.
  ///
  /// [visto] é o [retratoDoGasto] que a tela mostrou, com os pagamentos.
  Future<ContaDoMes> apagarGasto(
    int id, {
    required String por,
    String? visto,
  }) async {
    late ContaDoMes apagado;
    await gravador.mudar(por, (dados) {
      apagado = _gastoQuePodeMudar(dados, id);
      exigirComoVisto(
        visto,
        retratoDoGasto(apagado, pagamentos: dados.pagamentosDe(apagado)),
        'gasto',
      );
      _tirar(dados, apagado);
    });
    return apagado;
  }

  static void _tirar(DadosDespesas dados, ContaDoMes gasto) {
    dados.pagamentosDe(gasto).forEach(dados.pagamentos.remove);
    dados.contasDoMes.remove(gasto);
  }

  /// Escreve o que foi um gasto lançado como "Não sei o que foi".
  ///
  /// Continua marcado como não identificado, mas sai dos avisos: no extrato
  /// aparece com a explicação. Para dizer o tipo certo, use [mudarGasto].
  Future<ContaDoMes> explicarGasto(
    int id,
    String explicacao, {
    required String por,
  }) async {
    final texto = textoCheioAte(explicacao, 'explicação', 255);
    final salvo = await gravador.mudar(por, (dados) {
      final gasto = _gasto(dados, id);
      if (!gasto.naoIdentificado) {
        throw DadoInvalidoException(
          'gasto',
          'este gasto já está identificado (${gasto.titulo})',
        );
      }
      if (!gasto.semExplicacao && gasto.explicacao != texto) {
        throw DadoInvalidoException(
          'explicação',
          'alguém já explicou este gasto: ${entreAspas(gasto.explicacao)}. '
              'Para trocar, abra o gasto e corrija',
        );
      }
      dados.contasDoMes[dados.contasDoMes.indexOf(gasto)] = gasto.copiar(
        explicacao: texto,
        explicadoPor: por,
        explicadoEm: _hoje,
      );
    });
    return salvo.gastoComId(id)!;
  }

  static ContaDoMes _gasto(DadosDespesas dados, int id) =>
      dados.gastoComId(id) ??
      (throw DadoInvalidoException(
        'gasto',
        'não achei esse gasto (talvez outra pessoa já tenha apagado)',
      ));

  static ContaDoMes _gastoQuePodeMudar(DadosDespesas dados, int id) {
    final gasto = _gasto(dados, id);
    if (gasto.origem?.daColheita ?? false) {
      throw DadoInvalidoException(
        'gasto',
        'este gasto veio da colheita. Para mudar, abra o acerto na tela '
            'Colheita',
      );
    }
    return gasto;
  }

  // -------------------------------------------------------------------------
  // Gastos que vêm de outra parte do sistema (o acerto da colheita)
  // -------------------------------------------------------------------------

  static ContaDoMes? _daOrigem(DadosDespesas dados, OrigemGasto origem) {
    for (final g in dados.contasDoMes) {
      if (g.origem == origem && !origem.daPlanilha) {
        return g;
      }
    }
    return null;
  }

  /// Os gastos que vieram de [tipo] (`colheita`), pelo número do registro de
  /// lá, com o que já foi pago de cada um.
  Future<Map<int, SituacaoConta>> gastosDaOrigem(String tipo) async {
    final dados = await carregar();
    return {
      for (final s in situacaoDeTodos(dados, _hoje))
        if (s.conta.origem case OrigemGasto(tipo: final t, id: final id?)
            when t == tipo)
          id: s,
    };
  }

  /// Desfaz os gastos lançados pelas [origens], com os pagamentos deles, todos
  /// ou nenhum. A origem que não tem gasto fica como está.
  ///
  /// Recusa quando o dinheiro já saiu do banco com certeza: cheque descontado
  /// ou pagamento achado no extrato.
  Future<void> cancelarGastosDaOrigem(
    Iterable<OrigemGasto> origens, {
    required String por,
  }) async {
    await gravador.mudar(por, (dados) {
      for (final origem in origens) {
        final gasto = _daOrigem(dados, origem);
        if (gasto != null) {
          dados.pagamentosDe(gasto).forEach(_exigirForaDoBanco);
          _tirar(dados, gasto);
        }
      }
    });
  }

  static void _exigirForaDoBanco(Pagamento p) {
    if (p.conferidoNoBanco) {
      throw DadoInvalidoException(
        'pagamento${p.quemRecebeu.isEmpty ? '' : ' de ${p.quemRecebeu}'}',
        'já foi conferido com o extrato do banco. Desfaça a ligação na aba '
            'Banco antes de cancelar',
      );
    }
    if (p.dataDesconto case final dia?) {
      throw DadoInvalidoException(
        'cheque ${p.numeroCheque}',
        'já foi descontado em ${dataBr(dia)}',
      );
    }
  }

  // -------------------------------------------------------------------------
  // Pagamentos e cheques
  // -------------------------------------------------------------------------

  /// Paga um gasto já lançado, inteiro ou em parte.
  ///
  /// Sem [confirmado], lança [ValorForaDoComumException] quando o número do
  /// cheque já existe ou quando passa do que falta pagar. Ao confirmar, o
  /// gasto passa a valer o total pago (juros, multa).
  Future<ResultadoGasto> pagarGasto(
    int idGasto,
    NovoPagamento pagamento, {
    required String por,
    bool confirmado = false,
  }) async {
    late Pagamento novo;
    late ContaDoMes gasto;
    final salvo = await gravador.mudar(por, (dados) {
      gasto = _gasto(dados, idGasto);
      final s = situacaoDaConta(dados, gasto, _hoje);
      if (s.falta <= 0 && pagamento.valor == null) {
        throw DadoInvalidoException('pagamento', 'este gasto já está pago');
      }
      final valor = pagamento.valor ?? s.falta;
      final List<String> avisos;
      (novo, avisos) = _montarPagamento(dados, gasto, pagamento, valor: valor);
      final total = centavos(s.pago + novo.valor);
      if (total - gasto.valor > 0.005) {
        avisos.add(
          s.falta > 0
              ? 'Falta pagar ${reais(s.falta)} e você pôs ${reais(novo.valor)}. '
                    'Se pagou juros ou multa, confirme: o gasto passa a valer '
                    '${reais(total)}.'
              : 'Este gasto já está pago (${reais(s.pago)}). Se pagou mais '
                    '${reais(novo.valor)}, confirme: o gasto passa a valer '
                    '${reais(total)}.',
        );
      }
      perguntarSeEstranho('pagamento', avisos, confirmado);
      dados.pagamentos.add(novo);
      if (total - gasto.valor > 0.005) {
        dados.contasDoMes[dados.contasDoMes.indexOf(gasto)] = gasto.copiar(
          valor: total,
          pessoas: dividirEntre(total, gasto.pessoas.map((p) => p.idPessoa)),
        );
      }
      if (pagamento.idSaida case final saida?) {
        ligarOsEscolhidos(dados, saida, [novo]);
      } else {
        ligarSozinho(dados, pagamentos: [novo]);
      }
    });
    return _resultado(salvo, gasto.conta, gasto.mes, gasto.numero);
  }

  /// Corrige um pagamento. [novo] traz como ele deve ficar.
  ///
  /// [visto] é o [retratoDoPagamento] que a tela mostrou.
  Future<Pagamento> mudarPagamento(
    int id,
    NovoPagamento novo, {
    required String por,
    bool confirmado = false,
    String? visto,
  }) async {
    final salvo = await gravador.mudar(por, (dados) {
      final antigo = _pagamentoSolto(dados, id);
      exigirComoVisto(visto, retratoDoPagamento(antigo), 'pagamento');
      final gasto = _gastoDoPagamento(dados, antigo);
      _gastoQuePodeMudar(dados, gasto.id!);
      final (montado, avisos) = _montarPagamento(
        dados,
        gasto,
        novo,
        id: id,
        valor: novo.valor ?? antigo.valor,
        // A baixa continua valendo se continua sendo cheque.
        dataDesconto: antigo.dataDesconto,
      );
      final outros = dados
          .pagamentosDe(gasto)
          .where((p) => p.id != id)
          .fold(0.0, (s, p) => s + p.valor);
      if (centavos(outros + montado.valor) - gasto.valor > 0.005) {
        throw DadoInvalidoException(
          'valor pago',
          'passa do valor do gasto (${reais(gasto.valor)}). Corrija o valor '
              'do gasto primeiro',
        );
      }
      perguntarSeEstranho('pagamento', avisos, confirmado);
      dados.pagamentos[dados.pagamentos.indexOf(antigo)] = montado;
      // Trocar só um nome não refaz uma ligação que alguém desfez.
      if (montado.forma != antigo.forma ||
          montado.valor != antigo.valor ||
          montado.data != antigo.data ||
          montado.numeroCheque != antigo.numeroCheque) {
        ligarSozinho(dados, pagamentos: [montado]);
      }
    });
    return salvo.pagamentos.firstWhere((p) => p.id == id);
  }

  /// Tira um pagamento lançado por engano. O gasto volta a ficar por pagar.
  ///
  /// [visto] é o [retratoDoPagamento] que a tela mostrou.
  Future<Pagamento> apagarPagamento(
    int id, {
    required String por,
    String? visto,
  }) async {
    late Pagamento apagado;
    await gravador.mudar(por, (dados) {
      apagado = _pagamentoSolto(dados, id);
      exigirComoVisto(visto, retratoDoPagamento(apagado), 'pagamento');
      _gastoQuePodeMudar(dados, _gastoDoPagamento(dados, apagado).id!);
      dados.pagamentos.remove(apagado);
    });
    return apagado;
  }

  static Pagamento _pagamento(DadosDespesas dados, int id) {
    for (final p in dados.pagamentos) {
      if (p.id == id) {
        return p;
      }
    }
    throw DadoInvalidoException(
      'pagamento',
      'não achei esse pagamento (talvez outra pessoa já tenha mudado)',
    );
  }

  /// Um pagamento que ainda não foi achado no extrato do banco.
  static Pagamento _pagamentoSolto(DadosDespesas dados, int id) {
    final p = _pagamento(dados, id);
    if (p.conferidoNoBanco) {
      throw DadoInvalidoException(
        'pagamento',
        'já foi conferido com o extrato do banco. Desfaça a ligação na aba '
            'Banco antes de mudar',
      );
    }
    return p;
  }

  static ContaDoMes _gastoDoPagamento(DadosDespesas dados, Pagamento p) =>
      dados
          .gastosDe(p.conta, p.mesDaConta)
          .where((g) => g.numero == p.numeroDaConta)
          .firstOrNull ??
      (throw DadoInvalidoException(
        'pagamento',
        'está sem o gasto dele (${p.chave})',
      ));

  /// O pagamento pronto para guardar e os avisos dele.
  (Pagamento, List<String>) _montarPagamento(
    DadosDespesas dados,
    ContaDoMes gasto,
    NovoPagamento novo, {
    int? id,
    required double valor,
    DateTime? dataDesconto,
  }) {
    exigirPositivo(valor, 'valor pago');
    final cheque = novo.forma == FormaPagamento.cheque;
    final numero = cheque
        ? textoAte(novo.numeroCheque, 'número do cheque', 20)
        : '';
    if (cheque && numero.isEmpty) {
      throw DadoInvalidoException(
        'número do cheque',
        'escreva o número que está no cheque',
      );
    }
    final data = novo.data ?? gasto.data;
    if (data == null) {
      throw DadoInvalidoException('data do pagamento', 'preencha a data');
    }
    final pagamento = Pagamento(
      id: id,
      conta: gasto.conta,
      mesDaConta: gasto.mes,
      numeroDaConta: gasto.numero,
      forma: novo.forma,
      valor: centavos(valor),
      data: data,
      numeroCheque: numero,
      chequeBanco: cheque
          ? textoAte(novo.chequeBanco, 'banco do cheque', 60)
          : '',
      bomPara: cheque ? novo.bomPara : null,
      quemRecebeu: textoAte(novo.quemRecebeu, 'quem recebeu', 120),
      dataDesconto: cheque ? dataDesconto : null,
      observacao: textoAte(novo.observacao, 'observação', 255),
    );
    final avisos = <String>[];
    if (data != gasto.data) {
      _estranharOAno(avisos, 'dia do pagamento', data);
    }
    if (cheque) {
      final semZeros = numeroDoChequeSemZeros(numero);
      final repetidos = [
        for (final p in dados.pagamentos)
          if (p.eCheque &&
              !_mesmo(p.id, id) &&
              p.numeroCheque.trim().isNotEmpty &&
              numeroDoChequeSemZeros(p.numeroCheque) == semZeros &&
              (p.chequeBanco.isEmpty ||
                  pagamento.chequeBanco.isEmpty ||
                  normalizar(p.chequeBanco) ==
                      normalizar(pagamento.chequeBanco)))
            p,
      ];
      if (repetidos.isNotEmpty) {
        avisos.add(
          'Já existe cheque com o nº $numero: '
          '${repetidos.map((p) => '${reais(p.valor)} em ${p.conta}').join('; ')}. '
          'Se é a mesma folha pagando os dois, confirme.',
        );
      }
      final bomPara = pagamento.bomPara;
      _estranharOAno(
        avisos,
        '"bom para" do cheque',
        bomPara,
        noFuturo: _diasDePrazoComuns,
      );
      if (bomPara != null && diasEntre(data, bomPara) < 0) {
        avisos.add(
          'O "bom para" (${dataBr(bomPara)}) é antes da entrega do cheque '
          '(${dataBr(data)}).',
        );
      }
    }
    return (pagamento, avisos);
  }

  /// Dá baixa num cheque pelo dia em que caiu no banco. Se a mesma folha pagou
  /// outros gastos, eles caem junto.
  ///
  /// Avisos que exigem [confirmado]:
  /// - cheque já tem data de desconto;
  /// - [valorExtrato] informado difere em mais de meio centavo do cheque;
  /// - [diaDesconto] é anterior à data de entrega do cheque.
  Future<Pagamento> darBaixaCheque({
    required int idPagamento,
    required DateTime diaDesconto,
    double? valorExtrato,
    String por = '',
    bool confirmado = false,
  }) async {
    if (valorExtrato != null) {
      exigirPositivo(valorExtrato, 'valor no extrato');
    }
    exigirAnoPossivel(diaDesconto, 'dia em que o cheque caiu');
    final salvo = await gravador.mudar(por, (dados) {
      final cheque = _cheque(dados, idPagamento);
      final partes = _partesSoltas(dados, cheque);
      final valor = centavos(partes.fold(0.0, (s, p) => s + p.valor));
      final avisos = <String>[];
      if (cheque.dataDesconto != null) {
        avisos.add(
          'Esse cheque já tem desconto em ${dataBr(cheque.dataDesconto!)}. '
          'Ao confirmar, a data será trocada para ${dataBr(diaDesconto)}.',
        );
      }
      if (valorExtrato != null && (valorExtrato - valor).abs() > 0.005) {
        avisos.add(
          'O extrato (${reais(valorExtrato)}) não bate com o cheque '
          '(${reais(valor)}). Pode ser outro cheque.',
        );
      }
      if (cheque.data != null && diasEntre(cheque.data!, diaDesconto) < 0) {
        avisos.add(
          'O dia do desconto (${dataBr(diaDesconto)}) é antes da entrega '
          '(${dataBr(cheque.data!)}).',
        );
      }
      if (diasEntre(_hoje, diaDesconto) > 0) {
        avisos.add('O dia ${dataBr(diaDesconto)} ainda não chegou.');
      }
      perguntarSeEstranho('baixa de cheque', avisos, confirmado);
      _descontar(dados, partes, diaDesconto);
    });
    return salvo.pagamentos.firstWhere((p) => p.id == idPagamento);
  }

  /// Os pagamentos da mesma folha que o extrato do banco ainda não confirmou.
  static List<Pagamento> _partesSoltas(DadosDespesas dados, Pagamento cheque) =>
      [
        for (final p in partesDoCheque(dados.pagamentos, cheque))
          if (!p.conferidoNoBanco) p,
      ];

  static void _descontar(
    DadosDespesas dados,
    List<Pagamento> partes,
    DateTime? dia,
  ) {
    for (final p in partes) {
      dados.pagamentos[dados.pagamentos.indexOf(p)] = p.descontadoEm(dia);
    }
  }

  /// Desfaz a baixa de um cheque marcado por engano: ele volta a ficar
  /// esperando, com tudo o que pagou.
  Future<Pagamento> desfazerBaixa(int idPagamento, {String por = ''}) async {
    final salvo = await gravador.mudar(por, (dados) {
      final cheque = _cheque(dados, idPagamento);
      _descontar(dados, _partesSoltas(dados, cheque), null);
    });
    return salvo.pagamentos.firstWhere((p) => p.id == idPagamento);
  }

  static Pagamento _cheque(DadosDespesas dados, int id) {
    final p = _pagamentoSolto(dados, id);
    if (!p.eCheque) {
      throw DadoInvalidoException('cheque', 'esse pagamento não é cheque');
    }
    return p;
  }

  // -------------------------------------------------------------------------
  // Planilha do Google
  // -------------------------------------------------------------------------

  /// Lê os CSVs enviados e calcula o que vai mudar antes de gravar.
  Future<PreviaImportacaoDespesas> prepararImportacaoCsv(
    List<({String nome, String conteudo})> arquivos,
  ) async {
    if (arquivos.isEmpty) {
      throw DadoInvalidoException(
        'arquivo CSV',
        'escolha pelo menos um arquivo .csv',
      );
    }
    final lidas = <AbaDespesas, LeituraDespesas>{};
    for (final arq in arquivos) {
      if (arq.conteudo.trim().isEmpty) {
        throw DadoInvalidoException(
          'arquivo CSV',
          'o arquivo "${arq.nome}" está vazio',
        );
      }
      final leitura = lerAbaDespesas(arq.conteudo);
      lidas[leitura.aba] = leitura;
    }
    final atuais = await carregar();
    final faltam = ligacoesQueFaltam(juntarPlanilha(atuais, lidas).dados);
    if (faltam.isNotEmpty) {
      throw FormatException(
        'A planilha ainda não pode entrar. Falta: '
        '${nomesJuntos(faltam)}. Traga junto a aba que falta, ou acerte na '
        'planilha.',
      );
    }
    return previaDaPlanilha(atuais, lidas);
  }

  /// O que muda ao trazer as abas [lidas] para os dados [atuais].
  static PreviaImportacaoDespesas previaDaPlanilha(
    DadosDespesas atuais,
    Map<AbaDespesas, LeituraDespesas> lidas,
  ) {
    final junta = juntarPlanilha(atuais, lidas);
    return PreviaImportacaoDespesas(
      leituras: lidas,
      resumos: [
        for (final MapEntry(key: aba, value: mudanca) in junta.mudancas.entries)
          ResumoAbaImportacao(
            aba: aba,
            atuais: switch (aba) {
              AbaDespesas.cadastro => atuais.contas.length,
              AbaDespesas.contasDoMes => atuais.contasDoMes.length,
              AbaDespesas.pagamentos => atuais.pagamentos.length,
            },
            naPlanilha: lidas[aba]?.linhas ?? 0,
            novos: mudanca.novas,
            alterados: mudanca.alteradas,
            saem: mudanca.saem,
            avisos: lidas[aba]?.avisos ?? const [],
          ),
      ],
      abasMantidas: [
        for (final aba in AbaDespesas.values)
          if (!lidas.containsKey(aba)) aba.titulo,
      ],
      gastosDoSistema: junta.gastosDoSistema,
    );
  }

  /// Aplica uma prévia de importação CSV previamente conferida.
  Future<ResultadoImportacaoDespesas> confirmarImportacaoCsv(
    PreviaImportacaoDespesas previa, {
    String por = '',
  }) async {
    final salvo = await gravador.mudar(por, (dados) {
      final junto = juntarPlanilha(dados, previa.leituras).dados;
      _trocar(dados.contas, junto.contas);
      _trocar(dados.contasDoMes, junto.contasDoMes);
      _trocar(dados.pagamentos, junto.pagamentos);
    });
    return ResultadoImportacaoDespesas(
      contas: salvo.contas.length,
      contasDoMes: salvo.contasDoMes.length,
      pagamentos: salvo.pagamentos.length,
      problemas: conferirDespesas(salvo, _hoje).length,
    );
  }

  static void _trocar<T>(List<T> lista, List<T> nova) {
    final copia = List.of(nova);
    lista
      ..clear()
      ..addAll(copia);
  }
}
