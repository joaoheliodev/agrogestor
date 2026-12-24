/// O extrato para a dona da fazenda em PDF: a primeira página diz em frases
/// como a fazenda está; as outras mostram os gráficos, os detalhes de cada
/// assunto e todos os gastos.
library;

import 'dart:typed_data';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/saldo_livre.dart';
import 'package:caderno_fazenda/extrato_pdf/extrato_da_dona.dart';
import 'package:caderno_fazenda/extrato_pdf/folha.dart';
import 'package:caderno_fazenda/extrato_pdf/graficos.dart';
import 'package:caderno_fazenda/extrato_pdf/lista_de_gastos.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/logo.dart';
import 'package:pdf/widgets.dart' as pw;

/// Mais funcionários que isto deixam o gráfico comprido demais: os outros vão
/// juntos na última linha.
const int _funcionariosNoGrafico = 15;

/// Monta o PDF de [e]. [pessoas] são os nomes da equipe pelo número.
Future<Uint8List> pdfDaDona(
  ExtratoDaDona e, {
  required LetrasDoPdf letras,
  required Map<int, String> pessoas,
}) {
  final folha = Folha(letras);
  final rodape = 'Extrato da fazenda, ${e.periodo.toLowerCase()}';
  final pdf = pw.Document(title: rodape, creator: 'SystemAgro')
    ..addPage(
      pw.MultiPage(
        maxPages: 200,
        pageFormat: Folha.formato,
        margin: const pw.EdgeInsets.all(Folha.margem),
        footer: (pagina) => folha.rodape(pagina, rodape),
        build: (pagina) {
          final assuntos = _Assuntos(folha, e, pagina).desenhar();
          return Folha.caber(pagina, [
            _PrimeiraPagina(folha, e).desenhar(),
            if (assuntos.isNotEmpty) ...[pw.NewPage(), ...assuntos],
          ]);
        },
      ),
    );
  if (e.extrato.gastos.isNotEmpty) {
    pdf.addPage(
      paginasDosGastos(
        folha,
        e.extrato,
        antes: (_) => [
          folha.texto('Todos os gastos', tamanho: 19, forte: true),
          pw.SizedBox(height: 7),
          folha.frase('Do mais antigo para o mais novo.'),
          pw.SizedBox(height: 12),
        ],
        rodape: rodape,
        pessoas: pessoas,
      ),
    );
  }
  return pdf.save();
}

class _PrimeiraPagina {
  final Folha folha;
  final ExtratoDaDona e;

  const _PrimeiraPagina(this.folha, this.e);

  static const _logo =
      '<svg viewBox="0 0 324.8 284.4"><path fill="#1a3a2b" '
      'd="$contornoDaLogo"/></svg>';

  /// Uma peça só: a primeira página cabe inteira, nem que seja menor.
  pw.Widget desenhar() => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: _partes(),
  );

  List<pw.Widget> _partes() => [
    pw.Row(
      children: [
        pw.SvgImage(svg: _logo, height: 38),
        pw.SizedBox(width: 14),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              folha.texto('Extrato da fazenda', tamanho: 24, forte: true),
              pw.SizedBox(height: 2),
              folha.texto(e.periodo, tamanho: 14, cor: Cores.tinta2),
            ],
          ),
        ),
        folha.texto(
          'Feito em ${dataBr(e.hoje)}',
          tamanho: 9.5,
          cor: Cores.tinta2,
        ),
      ],
    ),
    pw.SizedBox(height: 22),
    folha.frase(e.resumo.first, tamanho: 20),
    for (final frase in e.resumo.skip(1)) ...[
      pw.SizedBox(height: 7),
      folha.frase(frase, tamanho: 14),
    ],
    if (e.extrato.gastos.isNotEmpty) ...[
      pw.SizedBox(height: 16),
      comoEstaPago(folha, e.extrato),
      if (e.semSalario) ...[
        pw.SizedBox(height: 7),
        folha.texto(
          'O salário dos funcionários não está nesta conta.',
          tamanho: 10.5,
          cor: Cores.tinta2,
        ),
      ],
    ],
    pw.SizedBox(height: 18),
    pw.Container(height: 0.8, color: Cores.linha),
    pw.SizedBox(height: 16),
    folha.texto(e.tituloDosAssuntos, tamanho: 17, forte: true),
    pw.SizedBox(height: 5),
    for (final a in e.assuntos) _assunto(a),
  ];

  pw.Widget _assunto(Assunto a) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 6),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        desenhoDoSinal(a.sinal, tamanho: 22),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                children: [
                  pw.Expanded(
                    child: folha.texto(a.titulo, tamanho: 13, forte: true),
                  ),
                  folha.texto(
                    a.sinal.texto,
                    tamanho: 11,
                    forte: a.sinal != Sinal.certo,
                    cor: switch (a.sinal) {
                      Sinal.certo => Cores.folha,
                      Sinal.atencao => Cores.amareloTinta,
                      Sinal.resolver => Cores.cereja,
                    },
                  ),
                ],
              ),
              pw.SizedBox(height: 2),
              folha.frase(a.frase, tamanho: 12),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Os detalhes de cada assunto, um embaixo do outro.
class _Assuntos {
  final Folha folha;
  final ExtratoDaDona e;
  final pw.Context pagina;

  const _Assuntos(this.folha, this.e, this.pagina);

  bool get _umMes => e.filtro.umMesSo;

  List<pw.Widget> desenhar() => [
    ..._paraOndeFoi(),
    ..._mesAMes(),
    ..._semExplicacao(),
    ...naoSaoGasto(pagina, folha, e.extrato),
    ..._gastosFixos(),
    ..._funcionarios(),
    ..._paraPagar(),
    ..._chequesEBanco(),
    ..._colheita(),
  ];

  List<pw.Widget> _paraOndeFoi() {
    if (e.tipos.length < 2) {
      return const [];
    }
    final maior = e.tipos.first;
    final parte = (maior.valor / e.extrato.total * 100).round();
    return folha.assunto(
      pagina,
      'Para onde foi o dinheiro',
      frases: ['De cada R\$ 100 gastos, R\$ $parte foram em ${maior.nome}.'],
      corpo: linhasComBarra(folha, [
        for (final t in e.tipos)
          (nome: t.nome, valor: t.valor, escrito: reais(t.valor), depois: null),
      ]),
    );
  }

  List<pw.Widget> _mesAMes() => e.tempo.length < 2
      ? const []
      : folha.assunto(
          pagina,
          e.porAno ? 'Ano a ano' : 'Mês a mês',
          corpo: [
            colunasDoTempo(folha, e.tempo, media: e.media),
            pw.SizedBox(height: 10),
            folha.texto(
              [
                'Valores em reais.',
                if (e.media != null)
                  _umMes
                      ? 'O tracejado é a média dos meses antes deste.'
                      : 'O tracejado é a média por mês.',
                if (e.emAndamento) 'O último mês ainda não acabou.',
              ].join(' '),
              tamanho: 10,
              cor: Cores.tinta2,
            ),
          ],
        );

  List<pw.Widget> _semExplicacao() {
    final gastos = e.extrato.semExplicacao;
    final explicados = e.explicados;
    return [
      if (gastos.isNotEmpty || e.extrato.semLancamento.isNotEmpty)
        ...folha.assunto(
          pagina,
          'Pagamentos sem explicação',
          marca: desenhoDoSinal(Sinal.resolver),
          frases: const [
            'Pergunte a quem cuida do dinheiro o que foi cada um.',
          ],
          corpo: [
            for (final g in gastos)
              linhaSimples(
                folha,
                dia: g.gasto.dia,
                oQue: g.gasto.titulo,
                detalhes: [
                  nomesJuntos([
                    for (final p in g.pagamentos)
                      p.quemRecebeu.isEmpty
                          ? p.forma.texto
                          : '${p.forma.texto} para ${p.quemRecebeu}',
                  ]),
                  g.gasto.observacao,
                ],
                valor: g.valor,
              ),
            ...linhasSemLancamento(
              folha,
              e.extrato,
              detalhe: 'Saiu do banco e ninguém lançou. Não está no total.',
            ),
          ],
        ),
      if (explicados.isNotEmpty)
        ...folha.assunto(
          pagina,
          'Pagamentos que foram explicados',
          frases: const ['Ninguém sabia o que eram, e alguém já explicou.'],
          corpo: [
            for (final g in explicados)
              linhaSimples(
                folha,
                dia: g.gasto.dia,
                oQue: g.gasto.explicacao,
                detalhes: [
                  if (g.gasto.explicadoPor.isNotEmpty)
                    'Quem explicou: ${g.gasto.explicadoPor}',
                ],
                valor: g.valor,
              ),
          ],
        ),
    ];
  }

  static const _colunasDosFixos = <Coluna>[
    (titulo: 'O que é', largura: null, numero: false),
    (titulo: 'Combinado', largura: 80, numero: true),
    (titulo: 'Veio', largura: 80, numero: true),
    (titulo: 'Como está', largura: 126, numero: false),
  ];

  List<pw.Widget> _gastosFixos() {
    if (e.fixos.isEmpty) {
      return const [];
    }
    if (_umMes) {
      return folha.assunto(
        pagina,
        'Gastos de todo mês',
        corpo: [
          folha.cabecalho(_colunasDosFixos),
          for (final f in e.fixos) _fixoDoMes(f),
        ],
      );
    }
    final diferentes = [
      for (final f in e.fixos)
        if (f.estado == EstadoFixo.diferente || f.estado == EstadoFixo.faltou)
          f,
    ];
    final certos = e.fixos.where((f) => f.estado == EstadoFixo.certo).length;
    return folha.assunto(
      pagina,
      'Gastos de todo mês',
      frases: [
        diferentes.isEmpty
            ? 'Todos vieram como combinado, em todos os meses.'
            : '${contar(certos, 'veio', 'vieram')} como combinado e '
                  '${contar(diferentes.length, 'veio diferente', 'vieram diferentes')}'
                  ' ou não ${plural(diferentes.length, 'foi lançado', 'foram lançados')}.',
      ],
      corpo: [
        for (final f in diferentes)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                desenhoDoSinal(
                  f.alerta ? Sinal.atencao : Sinal.certo,
                  tamanho: 15,
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      folha.frase(f.frase, tamanho: 11.5),
                      if (f.explicacao case final explicacao?)
                        folha.texto(
                          'Explicação: ${explicacao.texto}',
                          tamanho: 10,
                          cor: Cores.tinta2,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  pw.Widget _fixoDoMes(FixoDoMes f) {
    final como = switch (f.estado) {
      EstadoFixo.certo => 'Certo',
      EstadoFixo.diferente when f.vezes > 1 => 'Lançado ${f.vezes} vezes',
      EstadoFixo.diferente =>
        '${reais(f.diferenca.abs())} a ${f.diferenca > 0 ? 'mais' : 'menos'}',
      EstadoFixo.faltou => 'Ninguém lançou',
      EstadoFixo.esperado => switch (f.vencimento) {
        null => 'Ainda não chegou',
        final dia => 'Vence no dia ${dia.day}',
      },
    };
    return folha.linha(_colunasDosFixos, [
      folha.comDetalhe(
        f.conta,
        detalhes: [
          if (f.explicacao case final explicacao?)
            'Explicação: ${explicacao.texto}',
        ],
      ),
      folha.valor(reais(f.fixo.valor), forte: false),
      folha.valor(f.vezes == 0 ? '' : reais(f.lancado)),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (f.estado == EstadoFixo.esperado)
            pw.SizedBox(width: 14)
          else
            desenhoDoSinal(f.alerta ? Sinal.atencao : Sinal.certo, tamanho: 14),
          pw.SizedBox(width: 7),
          pw.Expanded(child: folha.texto(como)),
        ],
      ),
    ]);
  }

  List<pw.Widget> _funcionarios() {
    final todos = e.funcionarios;
    if (todos.isEmpty) {
      return const [];
    }
    final mostrar = todos.length > _funcionariosNoGrafico
        ? _funcionariosNoGrafico - 1
        : todos.length;
    final outros = todos.skip(mostrar).toList();
    double soma(Iterable<double> valores) =>
        centavos(valores.fold(0.0, (s, v) => s + v));
    final media = e.mediaPorPessoa;
    // No primeiro mês anotado a média seria o próprio valor do mês.
    final temMedia = media.desde != e.filtro.ate;
    final deQuando = media.desde.compareTo(media.de) > 0
        ? 'desde ${media.desde.porExtenso}, o primeiro mês anotado'
        : _umMes
        ? 'dos últimos 12 meses'
        : 'do período';
    return folha.assunto(
      pagina,
      'Gastos com funcionários',
      frases: [
        'Além do salário, foram ${reais(soma(todos.map((p) => p.total)))} com '
            '${contar(todos.length, 'funcionário', 'funcionários')}. Esse valor '
            'já está no total.',
      ],
      corpo: [
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              for (final titulo in [
                _umMes ? 'Neste mês' : 'No período',
                if (temMedia) 'Média por mês',
              ])
                pw.SizedBox(
                  width: 96,
                  child: folha.valor(
                    titulo,
                    forte: false,
                    tamanho: 9.5,
                    cor: Cores.tinta2,
                  ),
                ),
            ],
          ),
        ),
        ...linhasComBarra(folha, [
          for (final p in todos.take(mostrar))
            (
              nome: p.pessoa.nome,
              valor: p.total,
              escrito: reais(p.total),
              depois: temMedia
                  ? reais(media.daPessoa(p.pessoa.id!)?.mediaPorMes ?? 0)
                  : null,
            ),
          if (outros.isNotEmpty)
            (
              nome: 'Outros ${outros.length}',
              valor: soma(outros.map((p) => p.total)),
              escrito: reais(soma(outros.map((p) => p.total))),
              depois: temMedia ? '' : null,
            ),
        ]),
        if (temMedia)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: folha.texto(
              'A média é $deQuando, contando só o tempo de cada um na '
              'fazenda.',
              tamanho: 10,
              cor: Cores.tinta2,
            ),
          ),
      ],
    );
  }

  static const _colunasParaPagar = <Coluna>[
    (titulo: 'O que é', largura: null, numero: false),
    (titulo: 'Vencimento', largura: 126, numero: false),
    (titulo: 'Falta pagar', largura: 90, numero: true),
  ];

  List<pw.Widget> _paraPagar() => e.aPagar.isEmpty
      ? const []
      : folha.assunto(
          pagina,
          'Contas para pagar',
          marca: e.aPagar.any((s) => s.estado == EstadoConta.vencida)
              ? desenhoDoSinal(Sinal.resolver)
              : null,
          corpo: [
            folha.cabecalho(_colunasParaPagar),
            for (final s in e.aPagar)
              folha.linha(_colunasParaPagar, [
                folha.comDetalhe(
                  s.conta.titulo,
                  detalhes: [
                    if (s.conta.descricao.isNotEmpty) s.conta.conta,
                    if (s.pago > 0)
                      'Já foram pagos ${reais(s.pago)} de ${reais(s.conta.valor)}',
                  ],
                ),
                switch (s.conta.vencimento) {
                  null => folha.texto('Sem dia marcado', cor: Cores.tinta2),
                  final dia when s.estado == EstadoConta.vencida => folha.texto(
                    'Venceu em ${dataBr(dia)}',
                    forte: true,
                    cor: Cores.cereja,
                  ),
                  final dia => folha.texto(dataBr(dia)),
                },
                folha.valor(reais(s.falta)),
              ]),
          ],
        );

  static const _colunasDosCheques = <Coluna>[
    (titulo: 'Cheque', largura: 74, numero: false),
    (titulo: 'Para quem', largura: null, numero: false),
    (titulo: 'Entregue em', largura: 126, numero: false),
    (titulo: 'Valor', largura: 84, numero: true),
  ];

  List<pw.Widget> _chequesEBanco() {
    final saldo = e.saldo;
    final temSaldo = saldo?.saldo != null;
    if (e.cheques.isEmpty && !temSaldo) {
      return const [];
    }
    return folha.assunto(
      pagina,
      e.cheques.isEmpty
          ? 'Dinheiro no banco'
          : temSaldo
          ? 'Cheques e dinheiro no banco'
          : 'Cheques',
      frases: [
        if (e.cheques.isNotEmpty)
          'Estes cheques já foram entregues e ninguém descontou ainda. O '
              'dinheiro vai sair do banco quando descontarem.',
      ],
      corpo: [
        if (e.cheques.isNotEmpty) folha.cabecalho(_colunasDosCheques),
        for (final c in e.cheques) _cheque(c),
        if (saldo != null && temSaldo) _contaDoSaldo(saldo),
      ],
    );
  }

  pw.Widget _cheque(ChequeAguardando c) {
    final p = c.pagamento;
    final para = c.partes
        .map((p) => p.quemRecebeu)
        .where((q) => q.isNotEmpty)
        .firstOrNull;
    return folha.linha(_colunasDosCheques, [
      folha.texto(
        p.numeroCheque.isEmpty ? 'Sem número' : p.numeroCheque,
        forte: true,
      ),
      folha.comDetalhe(
        para ?? {for (final p in c.partes) p.conta}.join(', '),
        detalhes: [
          if (para != null) {for (final p in c.partes) p.conta}.join(', '),
        ],
        forte: false,
      ),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          folha.texto(p.data == null ? 'Sem dia' : dataBr(p.data!)),
          if (c.dias case final dias? when c.muitoTempo)
            folha.texto(
              'Parado há $dias dias',
              tamanho: 9.5,
              forte: true,
              cor: Cores.amareloTinta,
            ),
        ],
      ),
      folha.valor(reais(c.valor)),
    ]);
  }

  /// A conta de quanto sobra, como se faz no papel.
  pw.Widget _contaDoSaldo(SaldoLivre s) {
    pw.Widget linha(String nome, String valor) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        children: [
          pw.Expanded(child: folha.texto(nome, tamanho: 12)),
          folha.valor(valor, tamanho: 12, forte: false),
        ],
      ),
    );
    final livre = s.livre!;
    final saiAinda = s.cheques > 0 || s.saiuDepois > 0;
    return pw.Inseparable(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.SizedBox(height: 14),
          linha('No banco em ${dataBr(s.dia!)}', reais(s.saldo!)),
          if (s.saiuDepois > 0)
            linha('Pago depois desse dia', reais(-s.saiuDepois)),
          if (s.cheques > 0) linha('Cheques por descontar', reais(-s.cheques)),
          if (saiAinda) ...[
            pw.SizedBox(height: 4),
            folha.total(livre < 0 ? 'Vai faltar' : 'Sobra', reais(livre.abs())),
          ],
        ],
      ),
    );
  }

  /// O adiantamento já entrou nos gastos no dia em que foi dado.
  static String _faltaAcertar(ResumoColheita c) {
    if (c.faltaPagar > 0) {
      return 'Ainda faltam ${reais(c.faltaPagar)} para acertar com quem '
          'colheu. Esse dinheiro só entra no total dos gastos no dia do acerto.'
          '${c.adiantado > 0 ? ' Outros ${reais(c.adiantado)} já foram adiantados.' : ''}';
    }
    return c.total.aPagar > 0
        ? 'Quem colheu já recebeu tudo, uma parte como adiantamento.'
        : 'Tudo já foi acertado com quem colheu.';
  }

  List<pw.Widget> _colheita() {
    final c = e.colheita;
    if (c == null) {
      return const [];
    }
    final t = c.total;
    String alqueires(double valor) =>
        '${quantidadeBr(valor, 1)} ${valor == 1 ? 'alqueire' : 'alqueires'}';
    String quilos(double valor) => '${quantidadeBr(valor, 0)} kg';
    // O que veio da balança sem o peso do alqueire só tem os quilos.
    final soQuilos = t.alqueires == 0;
    return folha.assunto(
      pagina,
      'Colheita do café',
      frases: [
        '${contar(t.pessoas, 'pessoa colheu', 'pessoas colheram')} '
            '${soQuilos
                ? quilos(t.quilos)
                : t.quilos > 0
                ? '${alqueires(t.alqueires)}, que pesaram ${quilos(t.quilos)}'
                : alqueires(t.alqueires)}.',
        if (t.valor > 0)
          'A mão de obra custou ${reais(t.valor)}'
              '${t.alqueires > 0 && t.semValor == 0 ? ', em média ${reais(t.valor / t.alqueires)} por alqueire' : ''}.',
        if (t.valor > 0) _faltaAcertar(c),
        if (t.semPeso > 0 || t.semValor > 0)
          'Falta o peso ou o valor do alqueire de algum talhão, então esses '
              'números ainda vão mudar.',
      ],
      corpo: linhasComBarra(folha, [
        for (final p in c.porTalhao)
          (
            nome: '${p.talhao.nome} (${p.talhao.area.nome})',
            valor: soQuilos ? p.total.quilos : p.total.alqueires,
            escrito: soQuilos
                ? quilos(p.total.quilos)
                : p.total.alqueires == 0
                ? ''
                : alqueires(p.total.alqueires),
            depois: soQuilos
                ? null
                : p.total.quilos > 0
                ? quilos(p.total.quilos)
                : '',
          ),
      ]),
    );
  }
}
