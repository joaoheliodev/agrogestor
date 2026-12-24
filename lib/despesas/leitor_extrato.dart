/// Lê o extrato que o banco deixa baixar no formato OFX (o banco às vezes
/// chama de "Money").
///
/// Cada banco escreve o OFX de um jeito: com ou sem fechar as marcas, com
/// vírgula ou ponto no valor, com o texto em UTF-8 ou no padrão antigo do
/// Windows. O leitor aceita todos e só recusa o que não é extrato de conta.
library;

import 'dart:convert';

import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Uma linha do extrato, como o banco mandou.
class LinhaDoExtrato {
  final String contaBanco;
  final DateTime data;

  /// Quanto entrou ou saiu, sempre maior que zero.
  final double valor;

  /// O que o banco escreveu ("Pix - Enviado", "Cheque Compensado").
  final String historico;

  /// O número do documento. Em cheque, é o número do cheque.
  final String documento;

  const LinhaDoExtrato({
    required this.contaBanco,
    required this.data,
    required this.valor,
    this.historico = '',
    this.documento = '',
  });
}

/// Dinheiro que saiu e voltou: cheque sem fundo, Pix que não completou.
typedef SaidaQueVoltou = ({LinhaDoExtrato saida, LinhaDoExtrato volta});

/// O saldo que veio no arquivo.
typedef SaldoDoExtrato = ({String contaBanco, DateTime data, double valor});

/// O que interessa de um extrato: só o que saiu da conta.
class ExtratoLido {
  /// As saídas, da mais antiga para a mais nova.
  final List<LinhaDoExtrato> saidas;
  final List<SaidaQueVoltou> voltaram;

  /// O saldo de cada conta. Vazio quando a conta tem aplicação automática:
  /// aí o saldo do arquivo não conta o dinheiro aplicado.
  final List<SaldoDoExtrato> saldos;

  /// Quantas linhas ficaram de fora: dinheiro que entrou, aplicação automática
  /// e lançamento que ainda vai acontecer.
  final int entradas;
  final int automaticas;
  final int futuras;

  /// O primeiro e o último dia com alguma linha.
  final DateTime de;
  final DateTime ate;

  const ExtratoLido({
    required this.saidas,
    this.voltaram = const [],
    this.saldos = const [],
    this.entradas = 0,
    this.automaticas = 0,
    this.futuras = 0,
    required this.de,
    required this.ate,
  });
}

const String _campo = 'arquivo do extrato';

/// Os bancos mais comuns pelo número (o `BANKID` do arquivo).
const Map<int, String> _bancos = {
  1: 'Banco do Brasil',
  33: 'Santander',
  41: 'Banrisul',
  77: 'Inter',
  104: 'Caixa',
  208: 'BTG Pactual',
  212: 'Banco Original',
  237: 'Bradesco',
  260: 'Nubank',
  290: 'PagBank',
  323: 'Mercado Pago',
  336: 'C6 Bank',
  341: 'Itaú',
  380: 'PicPay',
  389: 'Mercantil do Brasil',
  422: 'Safra',
  748: 'Sicredi',
  756: 'Sicoob',
};

/// Lê o arquivo [bytes]. Lança [DadoInvalidoException] com o que fazer quando
/// não é um extrato de conta em OFX.
///
/// As linhas com data depois de [hoje] ainda não saíram do banco e ficam de
/// fora.
ExtratoLido lerExtratoOfx(List<int> bytes, {required DateTime hoje}) {
  _recusarOutrosArquivos(bytes);
  final marcas = _marcas(_texto(bytes));
  if (!marcas.any((m) => m.nome == 'OFX')) {
    throw DadoInvalidoException(
      _campo,
      'não é um extrato em OFX. No site do banco, abra o extrato da conta e '
      'escolha salvar em OFX (às vezes aparece como "Money")',
    );
  }
  if (_cortado(marcas)) {
    throw DadoInvalidoException(
      _campo,
      'veio pela metade. Baixe o arquivo de novo no site do banco',
    );
  }
  final brutas = <_LinhaBruta>[];
  final saldos = <SaldoDoExtrato>[];
  _percorrer(marcas, brutas, saldos);
  if (brutas.isEmpty) {
    throw DadoInvalidoException(
      _campo,
      marcas.any((m) => m.nome == 'CCSTMTRS')
          ? 'é a fatura do cartão. Aqui entra o extrato da conta do banco'
          : 'não tem nenhum lançamento. Escolha outro período no site do banco',
    );
  }
  return _separar(brutas, saldos, hoje);
}

/// Quem baixou o arquivo perdeu o fim dele. A última linha pode estar com o
/// valor cortado, então não dá para aproveitar.
bool _cortado(List<_Marca> marcas) {
  int quantas(String nome, {required bool fecha}) =>
      marcas.where((m) => m.nome == nome && m.fecha == fecha).length;
  const lista = 'BANKTRANLIST';
  final fechadas = quantas(lista, fecha: true);
  final inteiro =
      quantas('OFX', fecha: true) > 0 ||
      (fechadas > 0 && fechadas == quantas(lista, fecha: false));
  // Um arquivo que nunca fecha uma marca foi escrito assim.
  return !inteiro && marcas.any((m) => m.fecha);
}

void _recusarOutrosArquivos(List<int> bytes) {
  if (bytes.isEmpty) {
    throw DadoInvalidoException(_campo, 'está vazio');
  }
  final inicio = latin1.decode(bytes.take(8).toList());
  final outro = switch (inicio) {
    _ when inicio.startsWith('%PDF') => 'PDF',
    _ when inicio.startsWith('PK') => 'Excel',
    _ when inicio.startsWith('\u00D0\u00CF') => 'Excel',
    _ => null,
  };
  if (outro != null) {
    throw DadoInvalidoException(
      _campo,
      'é um arquivo $outro. O sistema só consegue ler o extrato salvo em OFX '
      '(às vezes aparece como "Money" no site do banco)',
    );
  }
}

String _texto(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

/// `<NOME>valor`: o começo de uma marca, com o texto que vem logo depois.
typedef _Marca = ({String nome, bool fecha, String valor});

final RegExp _marca = RegExp(r'<(/?)([A-Za-z][A-Za-z0-9._]*)\s*/?>([^<]*)');

List<_Marca> _marcas(String texto) => [
  for (final m in _marca.allMatches(texto))
    (
      nome: m.group(2)!.toUpperCase(),
      fecha: m.group(1)!.isNotEmpty,
      valor: _semCodigo(m.group(3)!),
    ),
];

final RegExp _espacos = RegExp(r'[\s\u0000-\u001F\u007F-\u00A0]+');

final RegExp _letraPeloNumero = RegExp(r'&#(\d{1,5});');

/// O texto sem os códigos do XML e com um espaço só entre as palavras.
String _semCodigo(String texto) => texto
    .replaceAllMapped(
      _letraPeloNumero,
      (m) => String.fromCharCode(int.parse(m.group(1)!)),
    )
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&')
    .replaceAll(_espacos, ' ')
    .trim();

/// Uma linha antes de saber se é saída ou entrada.
class _LinhaBruta {
  final String contaBanco;
  final campos = <String, String>{};

  _LinhaBruta(this.contaBanco);

  DateTime? get data => _data(campos['DTPOSTED']);

  double? get valor => _valor(campos['TRNAMT']);

  String get tipo => normalizar(campos['TRNTYPE']);

  late final String historico = () {
    final nome = campos['NAME'] ?? '';
    final memo = campos['MEMO'] ?? '';
    final repetido = normalizar(memo).contains(normalizar(nome));
    final texto = repetido ? memo : '$nome $memo'.trim();
    // O tipo não fica guardado: se só ele diz que é cheque, vai para o texto.
    return tipo == 'CHECK' && !saiuPorCheque(texto)
        ? 'Cheque $texto'.trim()
        : texto;
  }();
}

void _percorrer(
  List<_Marca> marcas,
  List<_LinhaBruta> linhas,
  List<SaldoDoExtrato> saldos,
) {
  var banco = '';
  var conta = '';
  _LinhaBruta? linha;
  Map<String, String>? saldo;
  // A fatura do cartão pode vir no mesmo arquivo: só a conta interessa.
  var cartao = false;

  void fecharSaldo() {
    final valor = _valor(saldo?['BALAMT']);
    final data = _data(saldo?['DTASOF']);
    if (valor != null && data != null && !cartao) {
      saldos.add((
        contaBanco: _nomeDaConta(banco, conta),
        data: data,
        valor: valor,
      ));
    }
    saldo = null;
  }

  for (final m in marcas) {
    switch (m.nome) {
      case 'STMTRS':
        cartao = false;
        banco = '';
        conta = '';
      case 'CCSTMTRS':
        cartao = !m.fecha;
      case 'BANKID' when !m.fecha && linha == null:
        banco = m.valor;
      case 'ACCTID' when !m.fecha && linha == null:
        conta = m.valor;
      case 'STMTTRN':
        linha = null;
        if (!m.fecha && !cartao) {
          linhas.add(linha = _LinhaBruta(_nomeDaConta(banco, conta)));
        }
      case 'BANKTRANLIST':
        linha = null;
      case 'LEDGERBAL':
        linha = null;
        if (m.fecha) {
          fecharSaldo();
        } else {
          saldo = {};
        }
      case 'AVAILBAL':
        // Quem não fecha as marcas passa direto de um saldo para o outro.
        fecharSaldo();
      default:
        if (!m.fecha && m.valor.isNotEmpty) {
          (linha?.campos ?? saldo)?.putIfAbsent(m.nome, () => m.valor);
        }
    }
  }
  fecharSaldo();
}

/// `Banco do Brasil, conta 12345-6`.
String _nomeDaConta(String banco, String conta) {
  final numero = int.tryParse(banco.replaceAll(RegExp(r'\D'), ''));
  final nome = _bancos[numero] ?? (banco.isEmpty ? '' : 'Banco $banco');
  return _cortar(
    [
      if (nome.isNotEmpty) nome,
      if (conta.isNotEmpty) 'conta $conta',
    ].join(', '),
    60,
  );
}

String _cortar(String texto, int maximo) =>
    texto.length <= maximo ? texto : texto.substring(0, maximo).trim();

/// `20261205120000[-3:BRT]`: só o dia interessa.
DateTime? _data(String? texto) {
  final digitos = (texto ?? '').replaceAll(RegExp(r'\D'), '');
  if (digitos.length < 8) {
    return null;
  }
  return lerDataBr(
    '${digitos.substring(0, 4)}-${digitos.substring(4, 6)}-'
    '${digitos.substring(6, 8)}',
  );
}

/// `-1234.56` (o certo), `-1234,56`, `-1.234,56` ou `-1,234.56`.
double? _valor(String? texto) {
  final limpo = (texto ?? '').replaceAll(' ', '');
  final negativo = limpo.startsWith('-') || limpo.endsWith('-');
  var numero = limpo.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (numero.lastIndexOf('.') > numero.lastIndexOf(',')) {
    numero = numero.replaceAll(',', '');
  }
  if (numero.startsWith('.') || numero.startsWith(',')) {
    numero = '0$numero'; // ".50" são cinquenta centavos
  }
  final valor = lerValorBr(numero);
  return valor == null ? null : centavos(negativo ? -valor : valor);
}

const Set<String> _tiposDeSaida = {
  'DEBIT', 'CHECK', 'PAYMENT', 'FEE', 'SRVCHG', //
  'ATM', 'POS', 'DIRECTDEBIT', 'REPEATPMT', 'CASH',
};

final RegExp _saldoNoMeio = RegExp(r'^(S A L D O|SALDO|SDO)(?! DEVEDOR)( |$)');

/// Aplicação e resgate que o banco faz sozinho todo dia com o que sobra na
/// conta.
final RegExp _aplicacaoAutomatica = RegExp(
  r'RENDE FACIL|INVEST FACIL|CONTA ?MAX|'
  r'\b(APL|APLIC|APLICACAO|RESG|RESGATE) AUT',
);

final RegExp _devolucao = RegExp(r'\b(DEVOL|ESTORN|REJEITAD)');

/// Uma saída que volta depois de mais dias que isto é outra coisa.
const int _diasParaVoltar = 10;

ExtratoLido _separar(
  List<_LinhaBruta> brutas,
  List<SaldoDoExtrato> saldos,
  DateTime hoje,
) {
  // O certo é a saída vir com sinal de menos. Há banco que manda tudo sem
  // sinal e só diz no tipo.
  final temSinal = brutas.any((b) => (b.valor ?? 0) < 0);
  final saidas = <LinhaDoExtrato>[];
  final entradas = <LinhaDoExtrato>[];
  final comAplicacao = <String>{};
  final dias = <DateTime>[];
  var automaticas = 0;
  var futuras = 0;
  for (final b in brutas) {
    final historico = normalizar(b.historico);
    if (_saldoNoMeio.hasMatch(historico)) {
      continue;
    }
    final (data, valor) = (b.data, b.valor);
    if (data == null || valor == null) {
      throw DadoInvalidoException(
        _campo,
        'tem um lançamento sem data ou sem valor. Baixe o arquivo de novo no '
        'site do banco',
      );
    }
    _exigirValorPossivel(valor);
    if (valor == 0) {
      continue;
    }
    final linha = _montar(b, data, valor.abs());
    if (data.isAfter(hoje)) {
      futuras++;
      continue;
    }
    dias.add(data);
    if (_aplicacaoAutomatica.hasMatch(historico)) {
      automaticas++;
      comAplicacao.add(linha.contaBanco);
      continue;
    }
    final saiu = temSinal ? valor < 0 : _tiposDeSaida.contains(b.tipo);
    (saiu ? saidas : entradas).add(linha);
  }
  if (dias.isEmpty) {
    throw DadoInvalidoException(
      _campo,
      'não tem nenhum lançamento até hoje. Escolha outro período no site do '
      'banco',
    );
  }
  dias.sort();
  for (final s in saldos) {
    _exigirValorPossivel(s.valor);
  }
  final voltaram = _tirarOQueVoltou(saidas, entradas);
  return ExtratoLido(
    saidas: _porDia(saidas),
    voltaram: voltaram,
    saldos: [
      for (final s in saldos)
        if (!comAplicacao.contains(s.contaBanco) && !s.data.isAfter(hoje)) s,
    ],
    entradas: entradas.length,
    automaticas: automaticas,
    futuras: futuras,
    de: dias.first,
    ate: dias.last,
  );
}

void _exigirValorPossivel(double valor) {
  if (!valorPossivel(valor)) {
    throw DadoInvalidoException(
      _campo,
      'tem um valor que não existe (${reais(valor)}). Baixe o arquivo de novo '
      'no site do banco',
    );
  }
}

/// Em ordem de dia, sem trocar a ordem do banco dentro do mesmo dia.
List<LinhaDoExtrato> _porDia(List<LinhaDoExtrato> linhas) {
  final comLugar = linhas.indexed.toList()
    ..sort((a, b) {
      final dia = a.$2.data.compareTo(b.$2.data);
      return dia != 0 ? dia : a.$1.compareTo(b.$1);
    });
  return [for (final (_, linha) in comLugar) linha];
}

LinhaDoExtrato _montar(_LinhaBruta b, DateTime data, double valor) {
  final historico = b.historico;
  final numero = b.campos['CHECKNUM'] ?? b.campos['REFNUM'] ?? '';
  return LinhaDoExtrato(
    contaBanco: b.contaBanco,
    data: data,
    valor: valor,
    historico: _cortar(historico, 255),
    documento: _cortar(
      numero.isEmpty && saiuPorCheque(historico)
          ? _ultimoNumero(historico)
          : numero,
      40,
    ),
  );
}

String _ultimoNumero(String texto) =>
    RegExp(r'\d{3,}').allMatches(texto).lastOrNull?.group(0) ?? '';

/// Tira de [saidas] e de [entradas] o que saiu e voltou.
List<SaidaQueVoltou> _tirarOQueVoltou(
  List<LinhaDoExtrato> saidas,
  List<LinhaDoExtrato> entradas,
) {
  final voltaram = <SaidaQueVoltou>[];
  for (final volta in List.of(entradas)) {
    if (!_devolucao.hasMatch(normalizar(volta.historico))) {
      continue;
    }
    LinhaDoExtrato? saida;
    for (final s in saidas) {
      final dias = diasEntre(s.data, volta.data);
      if (s.contaBanco == volta.contaBanco &&
          centavosInteiros(s.valor) == centavosInteiros(volta.valor) &&
          dias >= 0 &&
          dias <= _diasParaVoltar &&
          (saida == null || _preferida(s, saida, volta))) {
        saida = s;
      }
    }
    if (saida != null) {
      saidas.remove(saida);
      entradas.remove(volta);
      voltaram.add((saida: saida, volta: volta));
    }
  }
  return voltaram;
}

/// Entre duas saídas do mesmo valor, a do mesmo documento; senão a mais perto
/// da volta.
bool _preferida(LinhaDoExtrato nova, LinhaDoExtrato atual, LinhaDoExtrato v) {
  bool mesma(LinhaDoExtrato s) =>
      s.documento.isNotEmpty && s.documento == v.documento;
  if (mesma(nova) != mesma(atual)) {
    return mesma(nova);
  }
  return nova.data.isAfter(atual.data);
}

/// O valor em centavos, para comparar sem erro de arredondamento.
int centavosInteiros(double valor) => (valor * 100).round();

final RegExp _palavraCheque = RegExp(r'\b(CHEQUES?|CHQS?|CH)\b');
final RegExp _outrosAssuntosDeCheque = RegExp(
  r'\b(ESPECIAL|JUROS|IOF|TARIFAS?|TAR|TALAO|TALOES|FOLHAS?|ENCARGOS?|'
  r'LIMITE|DEPOSITADO|DEVOL\w*)\b',
);

/// O texto do banco diz que um cheque da fazenda foi descontado ("Cheque
/// Compensado"). Juros do cheque especial, tarifa de talão e cheque recebido
/// que voltou não contam.
bool saiuPorCheque(String historico) {
  final h = normalizar(historico);
  return _palavraCheque.hasMatch(h) && !_outrosAssuntosDeCheque.hasMatch(h);
}
