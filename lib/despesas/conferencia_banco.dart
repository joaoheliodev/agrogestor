/// Compara o que saiu do banco com o que foi lançado: o que bate, o que ninguém
/// lançou e o que foi lançado e não apareceu no banco.
///
/// Nada aqui grava. Quem liga ou desliga alguma coisa muda os [DadosDespesas]
/// que recebeu, e o `BancoService` grava.
library;

import 'dart:convert';

import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/leitor_extrato.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:crypto/crypto.dart';

/// Quantos dias a data digitada pode estar longe da do banco: boleto pago no
/// sábado só sai na segunda.
const int diasDeDiferencaNoBanco = 3;

/// Até quantos dias de distância um pagamento do mesmo valor é sugerido.
const int _diasParaSugerir = 45;

/// Uma saída do banco com os pagamentos lançados que ela pagou.
class SituacaoDaSaida {
  final SaidaDoBanco saida;
  final List<Pagamento> pagamentos;

  const SituacaoDaSaida(this.saida, this.pagamentos);

  /// Quanto do que saiu ainda não tem gasto lançado.
  double get falta {
    final lancado = pagamentos.fold(0, (s, p) => s + centavosInteiros(p.valor));
    return (centavosInteiros(saida.valor) - lancado) / 100;
  }

  /// Saiu do banco e ninguém disse o que foi.
  bool get pendente => !saida.explicada && falta > 0;
}

/// Todas as saídas guardadas, da mais antiga para a mais nova.
List<SituacaoDaSaida> situacaoDasSaidas(DadosDespesas dados) {
  final porChave = <String, List<Pagamento>>{};
  for (final p in dados.pagamentos) {
    final chave = p.saidaDoBanco;
    if (chave != null) {
      (porChave[chave] ??= []).add(p);
    }
  }
  return [
    for (final s in dados.saidasDoBanco)
      SituacaoDaSaida(s, porChave[s.chave] ?? const []),
  ]..sort((a, b) {
    final dia = a.saida.data.compareTo(b.saida.data);
    return dia != 0 ? dia : (a.saida.id ?? 0).compareTo(b.saida.id ?? 0);
  });
}

/// As saídas que ninguém lançou nem explicou.
List<SituacaoDaSaida> saidasPendentes(DadosDespesas dados) => [
  for (final s in situacaoDasSaidas(dados))
    if (s.pendente) s,
];

// ---------------------------------------------------------------------------
// Ligar
// ---------------------------------------------------------------------------

typedef LigacaoComBanco = ({SaidaDoBanco saida, Pagamento pagamento});

/// Marca que [saida] pagou [pagamento]. O cheque passa a ter o dia em que o
/// banco descontou.
Pagamento ligarNaSaida(
  DadosDespesas dados,
  Pagamento pagamento,
  SaidaDoBanco saida,
) => _trocar(
  dados,
  pagamento,
  pagamento.conferidoCom(saida.chave, dia: saida.data),
);

/// Desfaz [ligarNaSaida]. O cheque volta a ficar em aberto.
Pagamento desligarDaSaida(DadosDespesas dados, Pagamento pagamento) =>
    _trocar(dados, pagamento, pagamento.descontadoEm(null).conferidoCom(null));

Pagamento _trocar(DadosDespesas dados, Pagamento atual, Pagamento novo) {
  dados.pagamentos[dados.pagamentos.indexOf(atual)] = novo;
  return novo;
}

/// A saída com esse [id], ou o aviso de que ela não existe mais.
SituacaoDaSaida saidaComId(DadosDespesas dados, int id) =>
    situacaoDasSaidas(dados).where((s) => s.saida.id == id).firstOrNull ??
    (throw DadoInvalidoException(
      'extrato do banco',
      'não achei essa saída (talvez o extrato tenha sido tirado)',
    ));

/// Como [saidaComId], mas recusa a que alguém já lançou ou explicou.
SituacaoDaSaida saidaPorResolver(DadosDespesas dados, int id) {
  final situacao = saidaComId(dados, id);
  if (!situacao.pendente) {
    throw DadoInvalidoException(
      'extrato do banco',
      'essa saída já está resolvida',
    );
  }
  return situacao;
}

/// Liga os [pagamentos] que a pessoa escolheu à saída [idSaida]. Recusa se a
/// soma passa do que saiu do banco.
void ligarOsEscolhidos(
  DadosDespesas dados,
  int idSaida,
  List<Pagamento> pagamentos,
) {
  final situacao = saidaPorResolver(dados, idSaida);
  final soma = pagamentos.fold(0, (s, p) => s + centavosInteiros(p.valor));
  if (soma > centavosInteiros(situacao.falta)) {
    final ja = situacao.saida.valor - situacao.falta;
    throw DadoInvalidoException(
      'valor',
      'do banco saíram ${reais(situacao.saida.valor)}'
          '${ja > 0 ? ', com ${reais(ja)} já lançados,' : ''} e aqui são '
          '${reais(soma / 100)}. Confira o valor',
    );
  }
  for (final p in pagamentos) {
    ligarNaSaida(dados, p, situacao.saida);
  }
}

/// Liga sozinho o que bate sem dúvida e devolve as ligações feitas:
/// - cheque: o número e o valor são iguais (se o cheque pagou vários gastos,
///   o valor é a soma deles);
/// - Pix, boleto, transferência e débito: o valor é igual e o dia é o mesmo ou
///   bem perto;
/// - cartão: só com a compra no débito, que sai na hora. A fatura paga várias
///   compras de uma vez, e quem diz quais é a pessoa.
///
/// Olha só as [saidas] e os [pagamentos] que vierem (sem eles, todos). Assim
/// uma ligação que alguém desfez não volta sozinha.
List<LigacaoComBanco> ligarSozinho(
  DadosDespesas dados, {
  Iterable<SaidaDoBanco>? saidas,
  Iterable<Pagamento>? pagamentos,
}) {
  final procurados = {
    for (final p in pagamentos ?? dados.pagamentos)
      if (!p.conferidoNoBanco) p,
  };
  if (procurados.isEmpty) {
    return const [];
  }
  final soltos = <int, List<Pagamento>>{};
  for (final p in procurados) {
    (soltos[centavosInteiros(p.valor)] ??= []).add(p);
  }
  final so = saidas?.map((s) => s.chave).toSet();
  final livres = [
    for (final s in situacaoDasSaidas(dados))
      if (s.pagamentos.isEmpty &&
          !s.saida.explicada &&
          (so?.contains(s.saida.chave) ?? true))
        s.saida,
  ];
  final indice = dados.indice;
  final pares = <({int distancia, SaidaDoBanco saida, Pagamento pagamento})>[];
  for (final s in livres) {
    for (final p in soltos[centavosInteiros(s.valor)] ?? const []) {
      final distancia = _distancia(s, p, indice);
      if (distancia != null) {
        pares.add((distancia: distancia, saida: s, pagamento: p));
      }
    }
  }
  final emOrdem = pares.indexed.toList()
    ..sort((a, b) {
      final d = a.$2.distancia.compareTo(b.$2.distancia);
      return d != 0 ? d : a.$1.compareTo(b.$1);
    });
  final usados = <Object>{};
  final ligacoes = <LigacaoComBanco>[];
  void ligar(SaidaDoBanco saida, Pagamento pagamento) {
    usados.addAll([saida.chave, pagamento]);
    ligacoes.add((
      saida: saida,
      pagamento: ligarNaSaida(dados, pagamento, saida),
    ));
  }

  for (final (_, par) in emOrdem) {
    if (!usados.contains(par.saida.chave) && !usados.contains(par.pagamento)) {
      ligar(par.saida, par.pagamento);
    }
  }
  for (final s in livres) {
    if (usados.contains(s.chave)) {
      continue;
    }
    final partes = _partesDoCheque(dados, s);
    final soma = partes.fold(0, (t, p) => t + centavosInteiros(p.valor));
    if (soma == centavosInteiros(s.valor) && partes.any(procurados.contains)) {
      for (final p in partes) {
        ligar(s, p);
      }
    }
  }
  return ligacoes;
}

/// Os pagamentos com o número do cheque que [saida] descontou, ainda soltos.
List<Pagamento> _partesDoCheque(DadosDespesas dados, SaidaDoBanco saida) => [
  if (saiuPorCheque(saida.historico))
    for (final p in dados.pagamentos)
      if (p.chequeAguardando && mesmoCheque(p.numeroCheque, saida.documento)) p,
];

/// Quanto menor, mais certeza de que é o mesmo pagamento. Null quando não é.
int? _distancia(SaidaDoBanco saida, Pagamento p, IndiceDespesas indice) {
  if (saiuPorCheque(saida.historico)) {
    return p.eCheque && mesmoCheque(p.numeroCheque, saida.documento) ? 0 : null;
  }
  final compraNoCartao = _compraNoCartao.hasMatch(normalizar(saida.historico));
  final apareceNoDia =
      !p.eCheque &&
      (p.forma.saiNoExtrato ||
          (compraNoCartao && p.forma == FormaPagamento.cartao));
  final data = p.data;
  if (!apareceNoDia || data == null) {
    return null;
  }
  final dias = diasEntre(data, saida.data).abs();
  if (dias > diasDeDiferencaNoBanco) {
    return null;
  }
  final mesmaForma = formaPeloTexto(saida.historico) == p.forma;
  // O nome pesa mais que o dia, e o nome inteiro mais que um pedaço: marido e
  // mulher recebem igual na mesma turma, e o sobrenome dos dois é um só.
  final iguais = _palavrasIguais(saida.historico, [
    p.quemRecebeu,
    p.conta,
    indice.gastoDe(p)?.descricao ?? '',
  ]);
  return dias * 2 + (mesmaForma ? 0 : 1) - iguais * 10;
}

/// O cheque lançado com o número [lancado] é o do extrato? O banco pode pôr
/// zeros na frente ou o dígito no fim.
bool mesmoCheque(String lancado, String noBanco) {
  String digitos(String t) =>
      numeroDoChequeSemZeros(t.replaceAll(RegExp(r'\D'), ''));
  final (a, b) = (digitos(lancado), digitos(noBanco));
  if (a == '0' || b == '0') {
    return false;
  }
  final (curto, longo) = a.length <= b.length ? (a, b) : (b, a);
  return curto == longo ||
      (curto.length >= 3 &&
          longo.length == curto.length + 1 &&
          longo.startsWith(curto));
}

/// Palavras que o banco e a pessoa usam para tudo: não dizem se é o mesmo.
const Set<String> _palavrasComuns = {
  'PIX', 'TED', 'DOC', 'BOLETO', 'PAGAMENTO', 'PAGTO', 'PAG', 'ENVIADO', //
  'ENVIADA', 'TRANSFERENCIA', 'COMPRA', 'CARTAO', 'DEBITO', 'CREDITO',
  'CONTA', 'BANCO', 'TITULO', 'LTDA', 'DAS', 'DOS', 'PARA', 'COM',
};

int _palavrasIguais(String doBanco, List<String> lancado) =>
    palavras(doBanco)
        .toSet()
        .difference(_palavrasComuns)
        .intersection({for (final t in lancado) ...palavras(t)})
        .length;

final RegExp _compraNoCartao = RegExp(
  r'\bCOMPRA\b.*\b(CARTAO|DEBITO|VISA|MASTER|ELO)\b|'
  r'\b(ELECTRON|MAESTRO)\b',
);

/// Como parece que foi pago, pelo que o banco escreveu.
FormaPagamento formaPeloTexto(String historico) {
  if (saiuPorCheque(historico)) {
    return FormaPagamento.cheque;
  }
  final h = normalizar(historico);
  return switch (h) {
    _ when _compraNoCartao.hasMatch(h) => FormaPagamento.cartao,
    _ when h.contains('PIX') => FormaPagamento.pix,
    _ when RegExp(r'\b(TED|DOC|TEV)\b|TRANSF').hasMatch(h) =>
      FormaPagamento.transferencia,
    _ when RegExp(r'BOLETO|TITULO|COBRANCA').hasMatch(h) =>
      FormaPagamento.boleto,
    _ => FormaPagamento.debitoAutomatico,
  };
}

// ---------------------------------------------------------------------------
// Sugestões para o que ficou pendente
// ---------------------------------------------------------------------------

/// O que pode ser uma saída que ninguém lançou.
class SugestoesDaSaida {
  /// Pagamentos lançados com o mesmo valor, que ainda não bateram com nada.
  final List<Pagamento> pagamentos;

  /// Gastos lançados e ainda não pagos, com o mesmo valor.
  final List<ContaDoMes> aPagar;

  /// Pagamentos dos dias de antes, para quando a saída pagou vários (a fatura
  /// do cartão, o dinheiro que foi sacado). Se foi um cheque que saiu, só os
  /// que têm o número dele.
  final List<Pagamento> paraSomar;

  /// O gasto de outra saída com o mesmo texto do banco: provavelmente é do
  /// mesmo tipo.
  final ContaDoMes? parecido;

  const SugestoesDaSaida({
    required this.pagamentos,
    required this.aPagar,
    required this.paraSomar,
    required this.parecido,
  });
}

SugestoesDaSaida sugestoesPara(
  DadosDespesas dados,
  SituacaoDaSaida situacao,
  DateTime hoje,
) {
  final saida = situacao.saida;
  final falta = centavosInteiros(situacao.falta);
  int longe(DateTime? dia) =>
      dia == null ? _diasParaSugerir + 1 : diasEntre(dia, saida.data).abs();
  int maisPerto(Pagamento a, Pagamento b) =>
      longe(a.data).compareTo(longe(b.data));

  final cheque = saiuPorCheque(saida.historico);
  bool podeSerParte(Pagamento p) => cheque
      ? p.eCheque && mesmoCheque(p.numeroCheque, saida.documento)
      : !p.eCheque && diasEntre(p.data!, saida.data) >= -diasDeDiferencaNoBanco;

  final iguais = <Pagamento>[];
  final paraSomar = <Pagamento>[];
  for (final p in dados.pagamentos) {
    if (p.conferidoNoBanco) {
      continue;
    }
    final perto = p.chequeAguardando || longe(p.data) <= _diasParaSugerir;
    if (!perto) {
      continue;
    }
    if (centavosInteiros(p.valor) == falta) {
      iguais.add(p);
    } else if (centavosInteiros(p.valor) < falta && podeSerParte(p)) {
      paraSomar.add(p);
    }
  }
  return SugestoesDaSaida(
    pagamentos: iguais..sort(maisPerto),
    aPagar: [
      for (final s in situacaoDeTodos(dados, hoje))
        if (s.falta > 0 && centavosInteiros(s.falta) == falta) s.conta,
    ]..sort((a, b) => longe(a.dia).compareTo(longe(b.dia))),
    paraSomar: paraSomar..sort(maisPerto),
    parecido: _gastoDoMesmoTexto(dados, saida),
  );
}

/// O texto do banco sem os números, que mudam a cada vez.
String _semNumeros(String historico) =>
    normalizar(historico).replaceAll(RegExp(r'\d+'), '').trim();

ContaDoMes? _gastoDoMesmoTexto(DadosDespesas dados, SaidaDoBanco saida) {
  final texto = _semNumeros(saida.historico);
  if (texto.isEmpty) {
    return null;
  }
  for (final s in situacaoDasSaidas(dados).reversed) {
    if (s.pagamentos.length == 1 &&
        s.saida.chave != saida.chave &&
        _semNumeros(s.saida.historico) == texto) {
      return dados.indice.gastoDe(s.pagamentos.single);
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// Lançado aqui, mas não apareceu no banco
// ---------------------------------------------------------------------------

/// Uma conta sem nenhuma saída por mais dias que isto é um pedaço de extrato
/// que ninguém trouxe.
const int _diasSemSaida = 10;

/// Os pagamentos lançados que o extrato já devia ter mostrado e não mostrou,
/// do mais novo para o mais antigo.
///
/// Só olha os dias que os extratos trazidos cobrem, e dá uns dias para o banco
/// descontar.
List<Pagamento> lancadosQueNaoSairam(DadosDespesas dados) {
  final dias = {for (final s in dados.saidasDoBanco) s.data}.toList()..sort();
  final trechos = <({DateTime de, DateTime ate})>[];
  for (final dia in dias) {
    final ultimo = trechos.lastOrNull;
    if (ultimo != null && diasEntre(ultimo.ate, dia) <= _diasSemSaida) {
      trechos.last = (de: ultimo.de, ate: dia);
    } else {
      trechos.add((de: dia, ate: dia));
    }
  }
  bool coberto(DateTime dia) => trechos.any(
    (t) =>
        diasEntre(t.de, dia) >= 0 &&
        diasEntre(dia, t.ate) >= diasDeDiferencaNoBanco,
  );
  return [
    for (final p in dados.pagamentos)
      if (!p.eCheque &&
          p.forma.saiNoExtrato &&
          !p.conferidoNoBanco &&
          p.data != null &&
          coberto(p.data!))
        p,
  ]..sort((a, b) => b.data!.compareTo(a.data!));
}

// ---------------------------------------------------------------------------
// Guardar um extrato
// ---------------------------------------------------------------------------

/// O que aconteceu (ou vai acontecer) ao guardar um extrato.
class ResultadoDoExtrato {
  final ExtratoLido extrato;

  /// As saídas que ainda não estavam aqui.
  final List<SaidaDoBanco> novas;

  /// As que já tinham vindo em outro extrato.
  final int repetidas;

  /// O que bateu sozinho com o que já estava lançado.
  final List<LigacaoComBanco> ligadas;

  /// As [novas] que ninguém lançou.
  final List<SaidaDoBanco> pendentes;

  /// O que saiu e voltou, com o pagamento lançado dele (se foi achado).
  final List<({SaidaQueVoltou linha, Pagamento? pagamento})> voltaram;

  const ResultadoDoExtrato({
    required this.extrato,
    required this.novas,
    required this.repetidas,
    required this.ligadas,
    required this.pendentes,
    required this.voltaram,
  });

  List<LigacaoComBanco> get cheques => [
    for (final l in ligadas)
      if (l.pagamento.eCheque) l,
  ];
}

/// Uma saída pelo que não muda de um extrato para outro. O número que o banco
/// dá para cada linha muda ou se repete, e não serve.
typedef _Lugar = (String conta, DateTime dia, int centavos);

/// Põe o [extrato] em [dados]: guarda as saídas novas, liga o que bate e volta
/// atrás no que o banco devolveu.
///
/// Trazer o mesmo extrato de novo, ou outro que repete alguns dias, não
/// duplica nada.
ResultadoDoExtrato guardarExtrato(
  DadosDespesas dados,
  ExtratoLido extrato, {
  required String por,
  required DateTime agora,
}) {
  final voltaram = _voltarAtras(dados, extrato);
  final novas = _soAsNovas(dados, extrato, por: por, agora: agora);
  dados.saidasDoBanco.addAll(novas);
  for (final s in extrato.saldos) {
    _guardarSaldo(
      dados,
      SaldoDoBanco(
        contaBanco: s.contaBanco,
        data: s.data,
        valor: s.valor,
        doExtrato: true,
        por: por,
      ),
    );
  }
  final ligadas = ligarSozinho(dados, saidas: novas);
  final bateram = {for (final l in ligadas) l.saida.chave};
  return ResultadoDoExtrato(
    extrato: extrato,
    novas: novas,
    repetidas: extrato.saidas.length - novas.length,
    ligadas: ligadas,
    pendentes: [
      for (final s in novas)
        if (!bateram.contains(s.chave)) s,
    ],
    voltaram: voltaram,
  );
}

void _guardarSaldo(DadosDespesas dados, SaldoDoBanco saldo) {
  final i = dados.saldos.indexWhere((s) => s.lugar == saldo.lugar);
  if (i < 0) {
    dados.saldos.add(saldo);
    return;
  }
  final id = dados.saldos[i].id;
  dados.saldos[i] = id == null ? saldo : saldo.comId(id);
}

/// Anota quanto tem na conta. Um saldo do mesmo dia é trocado.
void anotarSaldo(DadosDespesas dados, SaldoDoBanco saldo) =>
    _guardarSaldo(dados, saldo);

_Lugar _lugarDaLinha(LinhaDoExtrato l) =>
    (normalizar(l.contaBanco), l.data, centavosInteiros(l.valor));

_Lugar _lugarDaSaida(SaidaDoBanco s) =>
    (normalizar(s.contaBanco), s.data, centavosInteiros(s.valor));

String _escrito(String documento, String historico) =>
    '${normalizar(documento)} ${normalizar(historico)}';

/// O que o banco devolveu não saiu: sai da lista e, se estava ligado, o
/// pagamento volta a ficar em aberto.
List<({SaidaQueVoltou linha, Pagamento? pagamento})> _voltarAtras(
  DadosDespesas dados,
  ExtratoLido extrato,
) {
  final resultado = <({SaidaQueVoltou linha, Pagamento? pagamento})>[];
  for (final par in extrato.voltaram) {
    final linha = par.saida;
    final lugar = _lugarDaLinha(linha);
    final noLugar = [
      for (final s in dados.saidasDoBanco)
        if (_lugarDaSaida(s) == lugar) s,
    ];
    final continuam = extrato.saidas.where((l) => _lugarDaLinha(l) == lugar);
    final escrito = _escrito(linha.documento, linha.historico);
    final guardada =
        noLugar
            .where((s) => _escrito(s.documento, s.historico) == escrito)
            .firstOrNull ??
        (noLugar.length > continuam.length ? noLugar.last : null);
    Pagamento? pagamento;
    if (guardada != null) {
      for (final p in List.of(dados.pagamentos)) {
        if (p.saidaDoBanco == guardada.chave) {
          pagamento = desligarDaSaida(dados, p);
        }
      }
      dados.saidasDoBanco.remove(guardada);
    }
    pagamento ??= !saiuPorCheque(linha.historico)
        ? null
        : dados.pagamentos
              .where(
                (p) =>
                    p.eCheque &&
                    !p.conferidoNoBanco &&
                    centavosInteiros(p.valor) == lugar.$3 &&
                    mesmoCheque(p.numeroCheque, linha.documento),
              )
              .firstOrNull;
    resultado.add((linha: par, pagamento: pagamento));
  }
  return resultado;
}

/// As linhas do extrato que ainda não estão guardadas.
///
/// Duas saídas iguais no mesmo dia são duas de verdade: vale a quantidade. Se
/// já há uma guardada e o extrato traz três, faltam duas.
List<SaidaDoBanco> _soAsNovas(
  DadosDespesas dados,
  ExtratoLido extrato, {
  required String por,
  required DateTime agora,
}) {
  final guardadas = <_Lugar, List<String>>{};
  final chaves = <String>{};
  for (final s in dados.saidasDoBanco) {
    chaves.add(s.chave);
    (guardadas[_lugarDaSaida(s)] ??= []).add(
      _escrito(s.documento, s.historico),
    );
  }
  final noArquivo = <_Lugar, List<LinhaDoExtrato>>{};
  for (final l in extrato.saidas) {
    (noArquivo[_lugarDaLinha(l)] ??= []).add(l);
  }
  final novas = <SaidaDoBanco>[];
  for (final MapEntry(key: lugar, value: linhas) in noArquivo.entries) {
    final escritas = guardadas[lugar] ?? [];
    final sobram = [
      for (final l in linhas)
        if (!escritas.remove(_escrito(l.documento, l.historico))) l,
    ];
    // As que sobram em `escritas` são as mesmas com o texto mudado pelo banco.
    for (final l in sobram.skip(escritas.length)) {
      novas.add(
        SaidaDoBanco(
          contaBanco: l.contaBanco,
          data: l.data,
          valor: l.valor,
          historico: l.historico,
          documento: l.documento,
          chave: _chaveNova(l, chaves),
          importadoPor: por,
          importadoEm: agora,
        ),
      );
    }
  }
  return novas;
}

String _chaveNova(LinhaDoExtrato l, Set<String> usadas) {
  for (var n = 1; ; n++) {
    final chave = sha1
        .convert(
          utf8.encode(
            [
              l.contaBanco,
              dataIso(l.data),
              centavosInteiros(l.valor),
              l.documento,
              l.historico,
              n,
            ].join('|'),
          ),
        )
        .toString();
    if (usadas.add(chave)) {
      return chave;
    }
  }
}

// ---------------------------------------------------------------------------
// Os extratos já trazidos
// ---------------------------------------------------------------------------

/// Um extrato guardado de uma vez, para poder desfazer.
class ExtratoTrazido {
  final DateTime em;
  final String por;
  final List<SaidaDoBanco> saidas;

  const ExtratoTrazido(this.em, this.por, this.saidas);

  DateTime get de =>
      saidas.map((s) => s.data).reduce((a, b) => a.isBefore(b) ? a : b);

  DateTime get ate =>
      saidas.map((s) => s.data).reduce((a, b) => a.isAfter(b) ? a : b);
}

/// Do mais novo para o mais antigo.
List<ExtratoTrazido> extratosTrazidos(DadosDespesas dados) {
  final porHora = <DateTime, List<SaidaDoBanco>>{};
  for (final s in dados.saidasDoBanco) {
    (porHora[s.importadoEm] ??= []).add(s);
  }
  return [
    for (final e in porHora.entries)
      ExtratoTrazido(e.key, e.value.first.importadoPor, e.value),
  ]..sort((a, b) => b.em.compareTo(a.em));
}

/// Tira de [dados] as saídas de um extrato trazido e desfaz as ligações delas.
/// Devolve os pagamentos que estavam ligados.
List<Pagamento> tirarExtrato(DadosDespesas dados, ExtratoTrazido extrato) {
  final chaves = {for (final s in extrato.saidas) s.chave};
  final soltos = [
    for (final p in List.of(dados.pagamentos))
      if (chaves.contains(p.saidaDoBanco)) desligarDaSaida(dados, p),
  ];
  dados.saidasDoBanco.removeWhere((s) => chaves.contains(s.chave));
  // Sem nenhuma saída, a conta entrou por engano: o saldo dela também sai.
  final contas = {
    for (final s in dados.saidasDoBanco) normalizar(s.contaBanco),
  };
  dados.saldos.removeWhere(
    (s) => s.doExtrato && !contas.contains(normalizar(s.contaBanco)),
  );
  return soltos;
}
