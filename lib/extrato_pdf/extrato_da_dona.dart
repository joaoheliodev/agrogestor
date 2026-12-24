/// O extrato que a dona da fazenda lê: o que aconteceu no período em frases
/// simples, o sinal de cada assunto e os números dos gráficos.
///
/// Aqui não tem desenho: quem põe no papel é o `pdf_da_dona.dart`.
library;

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/gastos_por_pessoa.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/saldo_livre.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Verde, amarelo ou vermelho, sempre com a palavra junto.
enum Sinal {
  certo('Tudo certo'),
  atencao('Atenção'),
  resolver('Para resolver');

  final String texto;

  const Sinal(this.texto);
}

/// Um assunto da primeira página: o sinal e a frase que explica.
class Assunto {
  final Sinal sinal;
  final String titulo;
  final String frase;

  const Assunto(this.sinal, this.titulo, this.frase);

  @override
  String toString() => '${sinal.name}: $titulo: $frase';
}

/// Uma coluna do gráfico de mês a mês. Com mais de doze meses escolhidos, cada
/// coluna é um ano.
typedef GastoDoTempo = ({String nome, double valor, bool doPeriodo});

/// Quanto foi em um tipo de gasto.
typedef GastoDoTipo = ({String nome, double valor});

/// Acima disto, o período gastou mais que o normal.
const double _folgaDoNormal = 0.10;

/// Até isto de diferença, dois períodos gastaram quase o mesmo.
const double _quaseIgual = 0.05;

/// Com menos meses que isto antes, ainda não se sabe o que é normal.
const int _mesesParaSaberONormal = 3;

/// Quantos tipos de gasto cabem no gráfico sem virar uma lista.
const int _tiposNoGrafico = 10;

class ExtratoDaDona {
  final DateTime hoje;
  final ExtratoDeGastos extrato;

  /// "Dezembro de 2026, até o dia 24".
  final String periodo;

  /// O período ainda não acabou.
  final bool emAndamento;

  /// Passa de doze meses: cada coluna do gráfico do tempo é um ano.
  final bool porAno;

  /// O que aconteceu. A primeira frase é a mais importante.
  final List<String> resumo;
  final List<Assunto> assuntos;

  /// O salário fica na Folha, fora dos gastos. Falso quando alguém lançou
  /// salário como gasto.
  final bool semSalario;

  /// Do que gastou mais para o que gastou menos, com os menores juntos.
  final List<GastoDoTipo> tipos;

  /// Sem os meses de antes de a fazenda lançar gasto aqui.
  final List<GastoDoTempo> tempo;

  /// A média por mês que serve de comparação. Null quando não dá para saber.
  final double? media;

  /// Os gastos fixos dos meses do período que já chegaram.
  final List<FixoDoMes> fixos;

  /// O que cada funcionário custou no período, sem salário nem colheita.
  final List<ResumoDaPessoa> funcionarios;

  /// De onde sai a média por mês de cada um. Quando o período é de um mês só,
  /// são os últimos doze.
  final GastosPorPessoa mediaPorPessoa;

  /// O que falta pagar, do que venceu primeiro para o que não tem dia.
  final List<SituacaoConta> aPagar;
  final List<ChequeAguardando> cheques;

  /// Quanto tem no banco hoje. Null num período que já passou faz tempo.
  final SaldoLivre? saldo;
  final ResumoColheita? colheita;

  const ExtratoDaDona._({
    required this.hoje,
    required this.extrato,
    required this.periodo,
    required this.emAndamento,
    required this.porAno,
    required this.resumo,
    required this.assuntos,
    required this.semSalario,
    required this.tipos,
    required this.tempo,
    required this.media,
    required this.fixos,
    required this.funcionarios,
    required this.mediaPorPessoa,
    required this.aPagar,
    required this.cheques,
    required this.saldo,
    required this.colheita,
  });

  FiltroGastos get filtro => extrato.filtro;

  /// Os lançados sem ninguém saber o que eram e que alguém já explicou.
  List<GastoNoExtrato> get explicados => [
    for (final g in extrato.gastos)
      if (g.gasto.naoIdentificado && !g.gasto.semExplicacao) g,
  ];

  /// "2 assuntos para resolver e 1 para prestar atenção".
  String get tituloDosAssuntos {
    int quantos(Sinal s) => assuntos.where((a) => a.sinal == s).length;
    String contar(int n) => '$n ${plural(n, 'assunto', 'assuntos')}';
    return switch ((quantos(Sinal.resolver), quantos(Sinal.atencao))) {
      (0, 0) => 'Está tudo certo',
      (0, final olhar) => '${contar(olhar)} para prestar atenção',
      (final resolver, 0) => '${contar(resolver)} para resolver',
      (final resolver, final olhar) =>
        '${contar(resolver)} para resolver e $olhar para prestar atenção',
    };
  }
}

/// Monta o extrato dos meses [de] até [ate].
ExtratoDaDona montarExtratoDaDona(
  DadosDespesas dados, {
  required Competencia de,
  required Competencia ate,
  required DateTime hoje,
  List<PessoaEquipe> equipe = const [],
  ResumoColheita? colheita,
}) => _Montagem(
  dados,
  FiltroGastos(de: de, ate: ate),
  hoje,
).montar(equipe, colheita);

/// Quanto foi em cada tipo de gasto, mês por mês.
class _PorMes {
  final _meses = <Competencia, Map<String, double>>{};

  _PorMes(DadosDespesas dados) {
    final indice = IndiceDespesas(dados);
    for (final g in dados.contasDoMes) {
      final nome = g.naoIdentificado
          ? 'pagamentos não identificados'
          : indice.conta(g.conta)?.nome ?? g.conta;
      final mes = _meses[g.mes] ??= {};
      mes[nome] = (mes[nome] ?? 0) + g.valor;
    }
  }

  double em(Competencia mes) =>
      centavos((_meses[mes]?.values ?? const []).fold(0.0, (s, v) => s + v));

  double total(Iterable<Competencia> meses) =>
      centavos(meses.fold(0.0, (s, m) => s + em(m)));

  double media(List<Competencia> meses) =>
      centavos(total(meses) / meses.length);

  /// O tipo que mais mudou de [antes] para [agora], para o mesmo lado que o
  /// total, e quanto mudou.
  ({String tipo, double mudou})? motivo(
    Iterable<Competencia> antes,
    Iterable<Competencia> agora,
  ) {
    final subiu = total(agora) >= total(antes);
    final mudou = <String, double>{};
    void somar(Iterable<Competencia> meses, int sinal) {
      for (final m in meses) {
        for (final MapEntry(:key, :value) in (_meses[m] ?? const {}).entries) {
          mudou[key] = (mudou[key] ?? 0) + sinal * value;
        }
      }
    }

    somar(agora, 1);
    somar(antes, -1);
    if (mudou.isEmpty) {
      return null;
    }
    final maior = mudou.entries.reduce(
      (a, b) => (subiu ? b.value > a.value : b.value < a.value) ? b : a,
    );
    return (tipo: maior.key, mudou: centavos(maior.value));
  }
}

class _Montagem {
  final DadosDespesas dados;
  final FiltroGastos filtro;
  final DateTime hoje;
  final ExtratoDeGastos extrato;
  final _PorMes porMes;

  _Montagem(this.dados, this.filtro, this.hoje)
    : extrato = montarExtrato(dados, filtro, hoje: hoje),
      porMes = _PorMes(dados);

  Competencia get _esteMes => Competencia.de(hoje);

  /// O período ainda não acabou: a conta vai até hoje.
  bool get _emAndamento =>
      filtro.temOMes(_esteMes) &&
      hoje.isBefore(DateTime(filtro.ate.ano, filtro.ate.mes + 1, 0));

  /// O período ainda nem começou: só tem o que foi lançado antes da hora.
  bool get _noFuturo => filtro.de.compareTo(_esteMes) > 0;

  /// O período vai até agora, ou é o mês que acabou de fechar: cheque parado,
  /// conta vencida e saldo de hoje fazem parte do assunto.
  bool get _deAgora => filtro.ate.compareTo(_esteMes.anterior) >= 0;

  /// Os meses do período, sem os que ainda não chegaram.
  late final List<Competencia> _meses = [
    for (final m in mesesEntre(filtro.de, filtro.ate))
      if (m.compareTo(_esteMes) <= 0 || porMes.em(m) > 0) m,
  ];

  /// Os doze meses até [ate], sem os do começo em que nada foi lançado.
  List<Competencia> _dozeMesesAte(Competencia ate) => mesesEntre(
    ate.menosAnos(1).seguinte,
    ate,
  ).skipWhile((m) => porMes.em(m) <= 0).toList();

  late final List<Competencia> _mesesAntes = _dozeMesesAte(filtro.de.anterior);

  /// Num mês só, o normal é a média dos meses de antes. Em vários, a média é a
  /// deles mesmos.
  late final double? _media = switch (_meses) {
    _ when filtro.umMesSo =>
      _mesesAntes.length < _mesesParaSaberONormal
          ? null
          : porMes.media(_mesesAntes),
    _ when _maisDeUmAno => null,
    _ => switch (_meses.skipWhile((m) => porMes.em(m) <= 0).toList()) {
      final comGasto when comGasto.length > 1 => porMes.media(comGasto),
      _ => null,
    },
  };

  bool get _maisDeUmAno =>
      filtro.ate.compareTo(filtro.de.menosAnos(-1).anterior) > 0;

  ExtratoDaDona montar(List<PessoaEquipe> equipe, ResumoColheita? colheita) {
    final fixos = GastosFixos(dados, hoje);
    final dosFixos = [
      for (final m in mesesEntre(filtro.de, filtro.ate))
        if (m.compareTo(_esteMes) <= 0) ...fixos.doMes(m),
    ];
    final aPagar = _aPagar();
    final cheques = _cheques();
    final saldo = _deAgora ? saldoLivre(dados, hoje) : null;
    GastosPorPessoa pessoas(Competencia de) =>
        gastosPorPessoa(dados, equipe, de: de, ate: filtro.ate, hoje: hoje);
    final noPeriodo = pessoas(filtro.de);
    return ExtratoDaDona._(
      hoje: hoje,
      extrato: extrato,
      periodo: _comMaiuscula(_periodo),
      emAndamento: _emAndamento,
      porAno: _maisDeUmAno,
      resumo: _resumo(),
      assuntos: [
        ?_quantoGastou(),
        _semExplicacao(),
        ?_gastosFixos(dosFixos),
        _paraPagar(aPagar),
        ?_chequesParados(cheques),
        ?_noBanco(saldo),
      ],
      semSalario: !extrato.gastos.any((g) => _ehSalario(g.gasto)),
      tipos: _tipos(),
      tempo: _tempo(),
      media: _media,
      fixos: dosFixos,
      funcionarios: [
        for (final p in noPeriodo.pessoas)
          if (p.total > 0) p,
      ],
      mediaPorPessoa: filtro.umMesSo
          ? pessoas(filtro.ate.menosAnos(1).seguinte)
          : noPeriodo,
      aPagar: aPagar,
      cheques: cheques,
      saldo: saldo,
      colheita: colheita == null || colheita.total.vazio ? null : colheita,
    );
  }

  static bool _ehSalario(ContaDoMes gasto) {
    final escrito = normalizar('${gasto.conta} ${gasto.descricao}');
    return escrito.contains('SALARIO') ||
        escrito.contains('FOLHA DE PAGAMENTO');
  }

  // ------------------------------------------------------------- as frases

  /// "dezembro de 2026, até o dia 24", "janeiro até 24 de dezembro de 2026".
  String get _periodo {
    if (!_emAndamento) {
      return mesesPorExtenso(filtro.de, filtro.ate);
    }
    return filtro.umMesSo
        ? '${filtro.de.porExtenso}, até o dia ${hoje.day}'
        : '${_nomeDoMes(filtro.de, noAno: hoje.year)} até ${hoje.day} de '
              '${_esteMes.porExtenso}';
  }

  static String _comMaiuscula(String texto) =>
      '${texto[0].toUpperCase()}${texto.substring(1)}';

  /// "novembro", ou "dezembro de 2025" quando é de outro ano.
  static String _nomeDoMes(Competencia mes, {required int noAno}) =>
      mes.ano == noAno ? nomesDosMeses[mes.mes - 1] : mes.porExtenso;

  List<String> _resumo() {
    if (_noFuturo) {
      return [
        '${_comMaiuscula(_periodo)} ainda não começou.'
            '${extrato.gastos.isEmpty ? '' : ' Já tem ${reais(extrato.total)} lançados.'}',
      ];
    }
    final quando =
        '${filtro.umMesSo ? 'Em' : 'De'} $_periodo'
        '${_emAndamento && filtro.umMesSo ? ',' : ''}';
    if (extrato.gastos.isEmpty) {
      return ['$quando nenhum gasto foi lançado.'];
    }
    return [
      '$quando a fazenda gastou ${reais(extrato.total)}.',
      if (filtro.umMesSo)
        ?_comparadoComOMesAntes()
      else ...[
        if (_media case final media?)
          'Dá ${reais(media)} por mês, em média. $_mesQueMaisGastou',
        ?_comparadoComOAnoAntes(),
      ],
    ];
  }

  String get _mesQueMaisGastou {
    final maior = _meses.reduce((a, b) => porMes.em(b) > porMes.em(a) ? b : a);
    return 'O mês que mais gastou foi '
        '${_nomeDoMes(maior, noAno: filtro.ate.ano)}, com '
        '${reais(porMes.em(maior))}.';
  }

  String? _comparadoComOMesAntes() {
    final antes = filtro.de.anterior;
    final gastou = porMes.em(antes);
    if (gastou <= 0) {
      return null;
    }
    final nome = _nomeDoMes(antes, noAno: filtro.de.ano);
    final inteiro = _emAndamento ? ' inteiro' : '';
    final diferenca = centavos(extrato.total - gastou);
    if (_emAndamento && diferenca < -gastou * _quaseIgual) {
      // Falta mês pela frente: ainda não dá para dizer que gastou menos.
      return '${_comMaiuscula(nome)} inteiro deu ${reais(gastou)}.';
    }
    return diferenca.abs() <= gastou * _quaseIgual
        ? 'É quase o mesmo que em $nome$inteiro, que deu ${reais(gastou)}.'
        : _aMaisOuAMenos(diferenca, 'em $nome$inteiro', [antes], [filtro.de]);
  }

  /// Os mesmos meses de um ano antes, se a fazenda já lançava os gastos aqui.
  List<Competencia>? get _umAnoAntes {
    final antes = [for (final m in _meses) m.menosAnos(1)];
    return antes.any((m) => porMes.em(m) <= 0) ? null : antes;
  }

  String? _comparadoComOAnoAntes() {
    final antes = _umAnoAntes;
    if (antes == null || antes.isEmpty) {
      return null;
    }
    final gastou = porMes.total(antes);
    final diferenca = centavos(extrato.total - gastou);
    final quando = 'no mesmo tempo ${_doAno(antes)}';
    return diferenca.abs() <= gastou * _quaseIgual
        ? 'É quase o mesmo que $quando, que deu ${reais(gastou)}.'
        : _aMaisOuAMenos(diferenca, quando, antes, _meses);
  }

  static String _doAno(List<Competencia> meses) =>
      meses.first.ano == meses.last.ano
      ? 'de ${meses.first.ano}'
      : 'do ano anterior';

  String _aMaisOuAMenos(
    double diferenca,
    String que,
    List<Competencia> antes,
    List<Competencia> agora,
  ) {
    final subiu = diferenca > 0;
    final motivo = porMes.motivo(antes, agora);
    final frase =
        '${subiu && _emAndamento ? 'Já são' : 'São'} '
        '${reais(diferenca.abs())} a ${subiu ? 'mais' : 'menos'} que $que';
    if (motivo == null) {
      return '$frase.';
    }
    if (!subiu) {
      return '$frase. O que mais diminuiu foi ${motivo.tipo}.';
    }
    return motivo.mudou >= diferenca / 2
        ? '$frase, principalmente por causa de ${motivo.tipo}.'
        : '$frase. O que mais aumentou foi ${motivo.tipo}: '
              '${reais(motivo.mudou)} a mais.';
  }

  // ------------------------------------------------------------ os assuntos

  Assunto? _quantoGastou() {
    const titulo = 'Quanto gastou';
    if (_noFuturo) {
      return null;
    }
    if (extrato.gastos.isEmpty) {
      // Sem nada lançado, "tudo certo" seria engano.
      return const Assunto(
        Sinal.atencao,
        titulo,
        'Ninguém lançou nenhum gasto. Pergunte a quem cuida do dinheiro se '
        'falta lançar.',
      );
    }
    final media = _media;
    if (filtro.umMesSo && media != null) {
      return _comparadoCom(
        titulo,
        media,
        normal: 'do normal',
        depois:
            'Nos ${_mesesAntes.length} meses antes, a média foi '
            '${reais(media)} por mês.',
      );
    }
    final antes = filtro.umMesSo ? null : _umAnoAntes;
    if (antes == null || antes.isEmpty) {
      return null;
    }
    final gastou = porMes.total(antes);
    return _comparadoCom(
      titulo,
      gastou,
      normal: 'do ano anterior',
      depois: 'O mesmo tempo ${_doAno(antes)} deu ${reais(gastou)}.',
    );
  }

  Assunto _comparadoCom(
    String titulo,
    double referencia, {
    required String normal,
    required String depois,
  }) {
    final mudou = extrato.total / referencia - 1;
    final porCento = '${(mudou.abs() * 100).round()}%';
    if (mudou > _folgaDoNormal) {
      // "266% acima" não diz nada para quem não vive de conta.
      final quanto = mudou > 2
          ? 'Mais que o triplo'
          : mudou > 1
          ? 'Mais que o dobro'
          : '$porCento acima';
      return Assunto(Sinal.atencao, titulo, '$quanto $normal. $depois');
    }
    final comeco = _emAndamento
        ? 'Até agora, não passou $normal.'
        : mudou < -_folgaDoNormal
        ? '$porCento abaixo $normal.'
        : 'Perto $normal.';
    return Assunto(Sinal.certo, titulo, '$comeco $depois');
  }

  Assunto _semExplicacao() {
    const titulo = 'Pagamentos sem explicação';
    final gastos = extrato.semExplicacao;
    final saidas = extrato.semLancamento;
    final quantos = gastos.length + saidas.length;
    if (quantos == 0) {
      return const Assunto(Sinal.certo, titulo, 'Nenhum.');
    }
    final soma = centavos(
      gastos.fold(0.0, (s, g) => s + g.valor) +
          saidas.fold(0.0, (s, d) => s + d.falta),
    );
    return Assunto(
      Sinal.resolver,
      titulo,
      '${reais(soma)} em $quantos ${plural(quantos, 'pagamento', 'pagamentos')} '
      'que ninguém sabe o que ${plural(quantos, 'foi', 'foram')}.',
    );
  }

  Assunto? _gastosFixos(List<FixoDoMes> fixos) {
    const titulo = 'Gastos de todo mês';
    if (fixos.isEmpty) {
      return null;
    }
    int quantos(bool Function(FixoDoMes) quais) => fixos.where(quais).length;
    String nomes(Iterable<FixoDoMes> quais) => nomesJuntos([
      for (final f in quais)
        filtro.umMesSo
            ? f.conta
            : '${f.conta} de ${_nomeDoMes(f.mes, noAno: filtro.ate.ano)}',
    ]);

    final diferentes = fixos
        .where((f) => f.alerta && f.estado == EstadoFixo.diferente)
        .toList();
    final faltaram = fixos
        .where((f) => f.alerta && f.estado == EstadoFixo.faltou)
        .toList();
    if (diferentes.isNotEmpty || faltaram.isNotEmpty) {
      return Assunto(
        Sinal.atencao,
        titulo,
        '${[if (diferentes.isNotEmpty) '${nomes(diferentes)} ${plural(diferentes.length, 'veio diferente', 'vieram diferentes')} do combinado', if (faltaram.isNotEmpty) '${nomes(faltaram)} não ${plural(faltaram.length, 'foi lançado', 'foram lançados')}'].join('. ')}. '
        'Ninguém explicou por quê.',
      );
    }
    final certos = quantos((f) => f.estado == EstadoFixo.certo);
    final explicados = quantos((f) => f.explicacao != null);
    final esperados = quantos((f) => f.estado == EstadoFixo.esperado);
    if (certos == fixos.length) {
      return const Assunto(Sinal.certo, titulo, 'Todos vieram como combinado.');
    }
    return Assunto(
      Sinal.certo,
      titulo,
      [
        if (certos > 0)
          '$certos ${plural(certos, 'veio', 'vieram')} como combinado.',
        if (explicados > 0)
          '$explicados ${plural(explicados, 'veio diferente', 'vieram diferentes')}, '
              'com explicação.',
        if (esperados > 0)
          '$esperados ainda não ${plural(esperados, 'chegou', 'chegaram')}.',
      ].join(' '),
    );
  }

  Assunto _paraPagar(List<SituacaoConta> aPagar) {
    const titulo = 'Contas para pagar';
    if (aPagar.isEmpty) {
      return const Assunto(Sinal.certo, titulo, 'Nenhuma.');
    }
    double soma(Iterable<SituacaoConta> quais) =>
        centavos(quais.fold(0.0, (s, c) => s + c.falta));
    final vencidas = [
      for (final s in aPagar)
        if (s.estado == EstadoConta.vencida) s,
    ];
    if (vencidas.isEmpty) {
      return Assunto(
        Sinal.certo,
        titulo,
        'Faltam ${reais(soma(aPagar))}, e nada está vencido.',
      );
    }
    final resto = centavos(soma(aPagar) - soma(vencidas));
    return Assunto(
      Sinal.resolver,
      titulo,
      '${reais(soma(vencidas))} já ${plural(vencidas.length, 'venceu', 'venceram')}: '
      '${nomesJuntos([for (final s in vencidas) s.conta.titulo])}.'
      '${resto > 0 ? ' Faltam mais ${reais(resto)} que ainda não venceram.' : ''}',
    );
  }

  Assunto? _chequesParados(List<ChequeAguardando> cheques) {
    if (cheques.isEmpty) {
      return null;
    }
    final soma = cheques.fold(0.0, (s, c) => s + c.valor);
    final parados = cheques.where((c) => c.muitoTempo).length;
    final quais = cheques.length == 1
        ? 'Está parado'
        : parados == cheques.length
        ? 'Todos estão parados'
        : '$parados ${plural(parados, 'está parado', 'estão parados')}';
    return Assunto(
      parados == 0 ? Sinal.certo : Sinal.atencao,
      'Cheques',
      '${cheques.length} ${plural(cheques.length, 'cheque ainda não foi descontado', 'cheques ainda não foram descontados')}: '
          '${reais(soma)}.'
          '${parados == 0 ? '' : ' $quais há mais de $diasChequeMuitoTempo dias.'}',
    );
  }

  Assunto? _noBanco(SaldoLivre? s) {
    const titulo = 'Dinheiro no banco';
    if (s == null) {
      return null;
    }
    final (saldo, dia) = (s.saldo, s.dia);
    if (saldo == null || dia == null) {
      return s.quantosCheques == 0
          ? null
          : const Assunto(
              Sinal.atencao,
              titulo,
              'Ninguém anotou o saldo do banco. Não dá para saber se ele cobre '
              'os cheques.',
            );
    }
    final tinha = 'No dia ${dataBr(dia)} tinha ${reais(saldo)}.';
    final sai = [
      if (s.saiuDepois > 0) '${reais(s.saiuDepois)} pagos depois disso',
      if (s.cheques > 0) '${reais(s.cheques)} em cheques por descontar',
    ].join(' e ');
    final livre = s.livre!;
    final sobra = sai.isEmpty
        ? ''
        : ' Tirando $sai, ${livre < 0 ? 'faltam' : 'sobram'} '
              '${reais(livre.abs())}.';
    return Assunto(
      s.faltaDinheiro
          ? Sinal.resolver
          : s.saldoVelho
          ? Sinal.atencao
          : Sinal.certo,
      titulo,
      '$tinha$sobra'
      '${s.saldoVelho ? ' Esse saldo já é antigo.' : ''}',
    );
  }

  // --------------------------------------------------- listas e gráficos

  List<SituacaoConta> _aPagar() {
    final todas = _deAgora
        ? situacaoDeTodos(dados, hoje)
        : [for (final g in extrato.gastos) g.situacao];
    final semDia = DateTime(9999);
    return [
      for (final s in todas)
        if (s.falta > 0 &&
            (filtro.temOMes(s.conta.mes) || s.estado == EstadoConta.vencida))
          s,
    ]..sort(
      (a, b) => (a.conta.vencimento ?? semDia).compareTo(
        b.conta.vencimento ?? semDia,
      ),
    );
  }

  List<ChequeAguardando> _cheques() {
    final todos = chequesAguardando(dados, hoje);
    if (_deAgora) {
      return todos;
    }
    final doPeriodo = {for (final g in extrato.gastos) ...g.pagamentos};
    return [
      for (final c in todos)
        if (c.partes.any(doPeriodo.contains)) c,
    ];
  }

  List<GastoDoTipo> _tipos() {
    final todos = [
      for (final t in extrato.porTipo) (nome: t.conta, valor: t.valor),
    ];
    if (todos.length <= _tiposNoGrafico) {
      return todos;
    }
    final menores = todos.skip(_tiposNoGrafico - 1).toList();
    return [
      ...todos.take(_tiposNoGrafico - 1),
      (
        nome: 'Outros ${menores.length} tipos',
        valor: centavos(menores.fold(0.0, (s, t) => s + t.valor)),
      ),
    ];
  }

  List<GastoDoTempo> _tempo() {
    if (_maisDeUmAno) {
      final anos = [
        for (var ano = filtro.de.ano; ano <= filtro.ate.ano; ano++)
          if (_meses.where((m) => m.ano == ano).toList() case final meses
              when meses.isNotEmpty)
            (
              nome: meses.length == 12
                  ? '$ano'
                  : '$ano, ${meses.length} ${plural(meses.length, 'mês', 'meses')}',
              valor: porMes.total(meses),
              doPeriodo: true,
            ),
      ];
      return anos.skipWhile((a) => a.valor <= 0).toList();
    }
    final ate = _meses.isEmpty ? filtro.ate : _meses.last;
    return [
      for (final (i, m) in _dozeMesesAte(ate).indexed)
        (
          // O ano só onde ele muda, para não repetir em todas.
          nome:
              '${nomesDosMeses[m.mes - 1].substring(0, 3)}'
              '${i == 0 || m.mes == 1 ? '/${m.ano % 100}' : ''}',
          valor: porMes.em(m),
          doPeriodo: filtro.temOMes(m),
        ),
    ];
  }
}
