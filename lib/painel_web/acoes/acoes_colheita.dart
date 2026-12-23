import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart' show quantidadeBr, reais;
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show dataIso, lerDataIsoOpcional, protegerCelulaCsv;
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// O que dizer e para onde ir depois de gravar: uma parte da tela Colheita
/// ([lugar]) ou o recibo que acabou de sair.
typedef DepoisDaColheita = ({
  String? ok,
  Map<String, String> lugar,
  int? recibo,
});

/// O erro com as palavras da tela: "Chave Pix: o CPF não confere".
String fraseDoErro(DadoInvalidoException erro) {
  final campo = erro.campo;
  return '${campo[0].toUpperCase()}${campo.substring(1)}: ${erro.motivo}';
}

/// O que a tela **Colheita** grava: lançamentos, peso e valor do alqueire,
/// acertos, adiantamentos e recibos desfeitos.
class AcoesColheita {
  final ColheitaService _colheita;
  final Repositorios _repos;
  final CampoRepository _campo;

  const AcoesColheita(this._colheita, this._repos, this._campo);

  /// Para onde a tela volta quando [acao] não dá certo.
  Map<String, String> aoDarErrado(
    String acao,
    Map<String, List<String>> form,
  ) => switch (acao) {
    'lancar' || 'excluir' => {
      'ver': 'lancar',
      'id': ?_opcional(form, 'servico_id'),
      'dia': ?_opcional(form, 'data'),
      'em': ?_opcional(form, 'em'),
    },
    'acerto' ||
    'adiantar' => {'ver': 'acerto', 'pessoa_id': ?_opcional(form, 'pessoa_id')},
    'medidas' || 'tirar-medida' => const {'ver': 'medidas'},
    _ => const {'ver': 'recibos'},
  };

  /// Faz a [acao] pedida pelo formulário, ou devolve `null` se ela não existe.
  Future<DepoisDaColheita?> fazer(
    String acao,
    Map<String, List<String>> form, {
    required String por,
    int? criadoPor,
  }) async => switch (acao) {
    'lancar' => await _lancar(form, por: por, criadoPor: criadoPor),
    'excluir' => await _excluir(form, por: por),
    'medidas' => await _salvarMedidas(form, por: por),
    'tirar-medida' => await _tirarMedida(form, por: por),
    'acerto' => await _acertar(form, por: por),
    'adiantar' => await _adiantar(form, por: por),
    'desfazer' => await _desfazer(form, por: por),
    'relancar' => await _relancar(form, por: por),
    _ => null,
  };

  // --------------------------------------------------------------- lançar

  Future<DepoisDaColheita> _lancar(
    Map<String, List<String>> form, {
    required String por,
    int? criadoPor,
  }) async {
    final servicoId = int.tryParse(_opcional(form, 'servico_id') ?? '');
    final emQuilos = _opcional(form, 'em') == 'quilos';
    final nomes = {
      for (final p in await _repos.pessoas.listar()) '${p.id}': p.nome,
    };
    final porPessoa = <int, double>{};
    final jaPagas = <int>{};
    for (final campo in form.keys) {
      final id = int.tryParse(campo.split('_').last);
      if (id == null) {
        continue;
      }
      if (campo.startsWith('pago_')) {
        jaPagas.add(id);
      } else if (campo.startsWith('q_')) {
        final quanto = _numero(
          form,
          campo,
          'para ${nomes['$id'] ?? 'uma pessoa'}',
        );
        // Zero é o mesmo que deixar em branco: não colheu.
        if (quanto != null && quanto != 0) {
          porPessoa[id] = quanto;
        }
      }
    }
    final data = _data(form, 'data', 'o dia da colheita');
    final salvo = await _colheita.lancar(
      NovaColheita(
        servicoId: servicoId,
        data: data,
        talhaoId: _id(form, 'talhao_id', 'o talhão'),
        operacaoId: _id(form, 'operacao_id', 'o serviço'),
        emQuilos: emQuilos,
        porPessoa: porPessoa,
        jaPagas: jaPagas,
      ),
      criadoPor: criadoPor,
      confirmado: _confirmado(form),
    );
    final talhao = await _nomeDoTalhao(salvo.talhaoIds.single);
    _auditar(
      tabela: 'servico',
      id: salvo.id,
      acao: servicoId == null ? 'CADASTRO' : 'ALTERACAO',
      resumo:
          'Colheita de ${formatarData(salvo.data)} no talhão $talhao '
          '(${salvo.pessoas.length} pessoas)',
      por: por,
    );
    if (servicoId != null) {
      return (
        ok:
            'Colheita do talhão $talhao em ${formatarData(salvo.data)} '
            'corrigida.',
        lugar: const {'ver': 'colhido'},
        recibo: null,
      );
    }
    return (
      ok: 'Colheita do talhão $talhao salva: ${_resumo(salvo)}',
      // Fica no mesmo dia: a secretária lança um talhão depois do outro.
      lugar: {
        'ver': 'lancar',
        'dia': dataIso(data),
        'em': emQuilos ? 'quilos' : 'alqueires',
      },
      recibo: null,
    );
  }

  /// "12 pessoas, 85,5 alqueires, R$ 2.565,00."
  static String _resumo(Servico s) {
    final n = s.pessoas.length;
    final pessoas = '$n ${plural(n, 'pessoa', 'pessoas')}';
    if (s.pessoas.any((p) => p.quantidade == null)) {
      final kg = somar([for (final p in s.pessoas) p.pesoKg ?? 0]);
      return '$pessoas, ${quantidadeBr(kg, 2)} kg. Falta o peso do alqueire '
          'deste talhão.';
    }
    final alqueires = somar([for (final p in s.pessoas) p.quantidade!]);
    final soma = '$pessoas, ${quantidadeBr(alqueires, 2)} alqueires';
    if (s.pessoas.any((p) => p.valor == null)) {
      return '$soma. Falta o valor do alqueire deste talhão.';
    }
    return '$soma, ${reais(somar([for (final p in s.pessoas) p.valor!]))}.';
  }

  Future<DepoisDaColheita> _excluir(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final id = _id(form, 'servico_id', 'o lançamento');
    final servico = await _repos.servicos.buscarPorId(id);
    final doCelular = servico?.lancamentoCampoId;
    if (doCelular != null && !servico!.pessoas.any((p) => p.pago)) {
      // A anotação volta antes de o serviço sair: se a segunda parte falhar,
      // aprovar de novo acha o serviço que ficou e não duplica nada.
      await _campo.voltarParaPendente(doCelular);
    }
    final saiu = await _colheita.excluir(id);
    final talhao = await _nomeDoTalhao(saiu.talhaoIds.first);
    final dia = formatarData(saiu.data);
    _auditar(
      tabela: 'servico',
      id: id,
      acao: 'EXCLUSAO',
      resumo: 'Colheita de $dia no talhão $talhao',
      por: por,
    );
    return (
      ok:
          'Lançamento do talhão $talhao em $dia excluído.'
          '${doCelular == null ? '' : ' A anotação do celular voltou para Aprovações.'}',
      lugar: const {'ver': 'colhido'},
      recibo: null,
    );
  }

  Future<String> _nomeDoTalhao(int id) async =>
      (await _repos.talhoes.buscarPorId(id))?.nome ?? '#$id';

  // ---------------------------------------------------------- peso e valor

  /// Grava os números em que a pessoa mexeu. Se ela não mexeu em nenhum, o que
  /// mudou foi o dia: aí valem os da tela, a partir do dia novo.
  Future<DepoisDaColheita> _salvarMedidas(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final desde = _data(form, 'desde', 'a partir de quando vale');
    final anotadas = await _repos.colheita.listarMedidas();
    final lidos =
        <({int talhaoId, bool peso, double numero, bool mexeu, bool ja})>[];
    for (final t in await _repos.talhoes.listarTodos()) {
      final emVigor = MedidaDoDia.em(anotadas, t.id!, desde);
      for (final peso in [true, false]) {
        final campo = '${peso ? 'peso' : 'valor'}_${t.id}';
        final numero = _numero(
          form,
          campo,
          'para o ${peso ? 'peso' : 'valor'} do talhão ${t.nome}',
        );
        if (numero != null) {
          final mostrado = lerNumero(_opcional(form, 'era_$campo') ?? '');
          lidos.add((
            talhaoId: t.id!,
            peso: peso,
            numero: numero,
            mexeu: !_igual(numero, mostrado),
            ja: _igual(numero, peso ? emVigor.pesoKg : emVigor.valor),
          ));
        }
      }
    }
    final soMudouODia = !lidos.any((l) => l.mexeu);
    final novos = [
      for (final l in lidos)
        if (soMudouODia ? !l.ja : l.mexeu) l,
    ];
    final talhoes = {for (final n in novos) n.talhaoId};
    final refeitas = await _colheita.salvarMedidas([
      for (final id in talhoes)
        MedidaAlqueire(
          talhaoId: id,
          valeDesde: desde,
          pesoKg: _do(novos, id, peso: true),
          valor: _do(novos, id, peso: false),
        ),
    ], confirmado: _confirmado(form));
    final onde =
        '${talhoes.length} ${plural(talhoes.length, 'talhão', 'talhões')}, a '
        'partir de ${formatarData(desde)}';
    _auditar(
      tabela: 'talhao_alqueire',
      id: null,
      acao: 'CADASTRO',
      resumo: 'Peso e valor do alqueire em $onde',
      por: por,
    );
    return (
      ok: 'Peso e valor salvos em $onde.${_contaRefeita(refeitas)}',
      lugar: const {'ver': 'medidas'},
      recibo: null,
    );
  }

  static bool _igual(double a, double? b) =>
      b != null && centesimos(a) == centesimos(b);

  static double? _do(
    List<({int talhaoId, bool peso, double numero, bool mexeu, bool ja})> novos,
    int talhaoId, {
    required bool peso,
  }) => novos
      .where((n) => n.talhaoId == talhaoId && n.peso == peso)
      .firstOrNull
      ?.numero;

  static String _contaRefeita(int quantas) => switch (quantas) {
    0 => '',
    1 => ' A conta de 1 anotação que ainda não foi paga mudou.',
    _ => ' A conta de $quantas anotações que ainda não foram pagas mudou.',
  };

  Future<DepoisDaColheita> _tirarMedida(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final id = _id(form, 'medida_id', 'o que tirar');
    final refeitas = await _repos.colheita.removerMedida(id);
    _auditar(
      tabela: 'talhao_alqueire',
      id: id,
      acao: 'EXCLUSAO',
      resumo: 'Peso e valor do alqueire tirados',
      por: por,
    );
    return (
      ok: 'Tirado.${_contaRefeita(refeitas)}',
      lugar: const {'ver': 'medidas'},
      recibo: null,
    );
  }

  // --------------------------------------------------------------- acerto

  Future<DepoisDaColheita> _acertar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final visto = int.tryParse(_opcional(form, 'total_visto') ?? '');
    final pago = await _colheita.fecharAcerto(
      pessoaId: _id(form, 'pessoa_id', 'a pessoa'),
      dias: {
        for (final dia in form['dias'] ?? const <String>[])
          lerDataIsoOpcional(dia) ??
              (throw const FormatException('Marque os dias de novo.')),
      },
      data: _data(form, 'data', 'o dia do pagamento'),
      desconto: _numero(form, 'desconto', 'para o desconto') ?? 0,
      totalVisto: visto == null ? null : visto / 100,
      como: _comoPagou(form),
      por: por,
      confirmado: _confirmado(form),
    );
    return (ok: null, lugar: const <String, String>{}, recibo: pago.id);
  }

  Future<DepoisDaColheita> _adiantar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final valor = _numero(form, 'valor', 'para o adiantamento');
    if (valor == null) {
      throw const FormatException('Escreva o valor do adiantamento.');
    }
    final pago = await _colheita.adiantar(
      pessoaId: _id(form, 'pessoa_id', 'a pessoa'),
      data: _data(form, 'data', 'o dia do pagamento'),
      valor: valor,
      como: _comoPagou(form),
      por: por,
      confirmado: _confirmado(form),
    );
    return (ok: null, lugar: const <String, String>{}, recibo: pago.id);
  }

  static ComoPagou _comoPagou(Map<String, List<String>> form) {
    final texto = _opcional(form, 'forma');
    final forma = texto == null ? null : FormaPagamentoColheita.deTexto(texto);
    return ComoPagou(
      forma: forma,
      chavePix: _opcional(form, 'chave_pix'),
      cheque: forma != FormaPagamentoColheita.cheque
          ? null
          : ChequeColheita(
              numero: _opcional(form, 'cheque_numero') ?? '',
              banco: _opcional(form, 'cheque_banco') ?? '',
              bomPara: lerDataIsoOpcional(_opcional(form, 'cheque_bom_para')),
            ),
    );
  }

  // --------------------------------------------------------------- recibos

  Future<DepoisDaColheita> _desfazer(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final p = await _colheita.desfazer(
      _id(form, 'pagamento_id', 'o recibo'),
      por: por,
    );
    final nome = (await _repos.pessoas.buscarPorId(p.pessoaId))?.nome ?? '';
    return (
      ok: p.acerto
          ? 'Recibo nº ${p.id} desfeito. Os dias voltaram para o acerto de '
                '$nome.'
          : 'Recibo nº ${p.id} desfeito. O adiantamento de $nome não vale '
                'mais.',
      lugar: const {'ver': 'recibos'},
      recibo: null,
    );
  }

  Future<DepoisDaColheita> _relancar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final id = _id(form, 'pagamento_id', 'o recibo');
    await _colheita.relancarNosGastos(
      id,
      por: por,
      confirmado: _confirmado(form),
    );
    return (
      ok: 'Recibo nº $id lançado nos gastos.',
      lugar: const {'ver': 'recibos'},
      recibo: null,
    );
  }

  void _auditar({
    required String tabela,
    required int? id,
    required String acao,
    required String resumo,
    required String por,
  }) => _repos.auditoria.registrar(
    tabela: tabela,
    chaveRegistro: '${id ?? ''}',
    acao: acao,
    resumo: resumo,
    origem: por,
  );

  // ----------------------------------------------------------- formulário

  static String? _opcional(Map<String, List<String>> form, String campo) {
    final valor = form[campo]?.firstOrNull?.trim();
    return valor == null || valor.isEmpty ? null : valor;
  }

  static bool _confirmado(Map<String, List<String>> form) =>
      _opcional(form, 'confirmado') == 'sim';

  static int _id(Map<String, List<String>> form, String campo, String oQue) =>
      int.tryParse(_opcional(form, campo) ?? '') ??
      (throw FormatException('Escolha $oQue.'));

  static DateTime _data(
    Map<String, List<String>> form,
    String campo,
    String oQue,
  ) =>
      lerDataIsoOpcional(_opcional(form, campo)) ??
      (throw FormatException('Preencha $oQue.'));

  static double? _numero(
    Map<String, List<String>> form,
    String campo,
    String para,
  ) {
    final texto = _opcional(form, campo);
    if (texto == null) {
      return null;
    }
    return lerNumero(texto) ??
        (throw FormatException(
          'Número inválido $para: "$texto". Escreva como 3,5.',
        ));
  }
}

/// Lê o recorte da colheita do endereço. Sem período, usa o ano [anoPadrao]
/// inteiro.
FiltroColheita lerFiltroColheita(
  Map<String, String> q, {
  required int anoPadrao,
}) {
  int? id(String campo) {
    final numero = int.tryParse(q[campo] ?? '');
    return numero != null && numero > 0 ? numero : null;
  }

  var de = lerDataIsoOpcional(q['de']);
  var ate = lerDataIsoOpcional(q['ate']);
  if (de == null && ate == null) {
    de = DateTime(anoPadrao);
    ate = DateTime(anoPadrao, 12, 31);
  } else if (de != null && ate != null && de.isAfter(ate)) {
    (de, ate) = (ate, de);
  }
  return FiltroColheita(
    de: de,
    ate: ate,
    talhaoId: id('talhao_id'),
    pessoaId: id('pessoa_id'),
  );
}

/// A planilha do que cada pessoa colheu, para abrir no Excel.
String gerarCsvColheita(
  List<LinhaColheita> linhas, {
  required Map<int, String> talhoes,
  required Map<int, String> pessoas,
  required Map<int, DateTime> pagoEm,
}) {
  String numero(double? valor) => valor == null ? '' : quantidadeBr(valor, 2);
  final buffer = StringBuffer('\uFEFF')
    ..writeln(
      'Dia;Talhão;Pessoa;Alqueires;Quilos da balança;Peso do alqueire (kg);'
      'Valor do alqueire (R\$);Valor (R\$);Pago em;Recibo',
    );
  for (final l in linhas) {
    final p = l.producao;
    final pagamento = p.pagamentoId;
    final dia = pagoEm[pagamento];
    buffer.writeln(
      [
        formatarData(l.data),
        talhoes[l.talhaoId] ?? '#${l.talhaoId}',
        pessoas[p.pessoaId] ?? '#${p.pessoaId}',
        numero(p.quantidade),
        numero(p.pesoKg),
        numero(p.pesoAlqueireKg),
        numero(p.valorAlqueire),
        numero(p.valor),
        dia == null ? '' : formatarData(dia),
        pagamento?.toString() ?? '',
      ].map(protegerCelulaCsv).join(';'),
    );
  }
  return buffer.toString();
}
