import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/colheita/colheita_repository.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart' show quantidadeBr, reais;
import 'package:caderno_fazenda/painel_web/acoes/acoes_balanca.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show dataIso, lerDataIsoOpcional, protegerCelulaCsv;
import 'package:caderno_fazenda/painel_web/acoes/campos_do_formulario.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// O que dizer e para onde ir depois de gravar: uma parte da tela Colheita
/// ([lugar]) ou os [recibos] que acabaram de sair.
typedef DepoisDaColheita = ({
  String? ok,
  Map<String, String> lugar,
  List<int> recibos,
});

/// O que a tela **Colheita** grava: lançamentos, peso e valor do alqueire,
/// acertos, adiantamentos e recibos desfeitos.
class AcoesColheita {
  final ColheitaService _colheita;
  final Repositorios _repos;
  final CampoRepository _campo;
  final AcoesBalanca _balanca;

  const AcoesColheita(this._colheita, this._repos, this._campo, this._balanca);

  /// Para onde a tela volta quando [acao] não dá certo.
  Map<String, String> aoDarErrado(
    String acao,
    Map<String, List<String>> form,
  ) => switch (acao) {
    'lancar' || 'excluir' => {
      'ver': 'lancar',
      'id': ?form.texto('servico_id'),
      'dia': ?form.texto('data'),
      'em': ?form.texto('em'),
    },
    'acerto' ||
    'adiantar' => {'ver': 'acerto', 'pessoa_id': ?form.texto('pessoa_id')},
    'turma' => {
      'ver': 'turma',
      'de': ?form.texto('de'),
      'ate': ?form.texto('ate'),
    },
    'medidas' ||
    'tirar-medida' => {'ver': 'medidas', 'desde': ?form.texto('era_desde')},
    _ when acao.startsWith('balanca-') => AcoesBalanca.aoDarErrado(form),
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
    'turma' => await _acertarTurma(form, por: por),
    'adiantar' => await _adiantar(form, por: por),
    'desfazer' => await _desfazer(form, por: por),
    'relancar' => await _relancar(form, por: por),
    'balanca-guardar' => await _balanca.guardar(
      form,
      por: por,
      criadoPor: criadoPor,
    ),
    'balanca-corrigir' => await _balanca.corrigir(form, por: por),
    'balanca-desfazer' => await _balanca.desfazer(form, por: por),
    _ => null,
  };

  // --------------------------------------------------------------- lançar

  Future<DepoisDaColheita> _lancar(
    Map<String, List<String>> form, {
    required String por,
    int? criadoPor,
  }) async {
    final servicoId = int.tryParse(form.texto('servico_id') ?? '');
    final emQuilos = form.texto('em') == 'quilos';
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
        final quanto = form.numero(
          campo,
          'para ${nomes['$id'] ?? 'uma pessoa'}',
        );
        // Zero é o mesmo que deixar em branco: não colheu.
        if (quanto != null && quanto != 0) {
          porPessoa[id] = quanto;
        }
      }
    }
    final data = form.data('data', 'o dia da colheita');
    final salvo = await _colheita.lancar(
      NovaColheita(
        servicoId: servicoId,
        visto: form.texto('visto'),
        data: data,
        talhaoId: form.id('talhao_id', 'o talhão'),
        operacaoId: form.id('operacao_id', 'o serviço'),
        emQuilos: emQuilos,
        porPessoa: porPessoa,
        jaPagas: jaPagas,
      ),
      criadoPor: criadoPor,
      confirmado: form.confirmado,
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
        recibos: const <int>[],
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
      recibos: const <int>[],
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
    final id = form.id('servico_id', 'o lançamento');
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
      recibos: const <int>[],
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
    final desde = form.data('desde', 'a partir de quando vale');
    final anotadas = await _repos.colheita.listarMedidas();
    final lidos =
        <({int talhaoId, bool peso, double numero, bool mexeu, bool ja})>[];
    for (final t in await _repos.talhoes.listarTodos()) {
      final emVigor = MedidaDoDia.em(anotadas, t.id!, desde);
      for (final peso in [true, false]) {
        final campo = '${peso ? 'peso' : 'valor'}_${t.id}';
        final numero = form.numero(
          campo,
          'para o ${peso ? 'peso' : 'valor'} do talhão ${t.nome}',
        );
        if (numero != null) {
          final mostrado = lerNumero(form.texto('era_$campo') ?? '');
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
    ], confirmado: form.confirmado);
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
      recibos: const <int>[],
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
    final id = form.id('medida_id', 'o que tirar');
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
      recibos: const <int>[],
    );
  }

  // --------------------------------------------------------------- acerto

  Future<DepoisDaColheita> _acertar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final visto = int.tryParse(form.texto('total_visto') ?? '');
    final pago = await _colheita.fecharAcerto(
      pessoaId: form.id('pessoa_id', 'a pessoa'),
      dias: {
        for (final dia in form['dias'] ?? const <String>[])
          lerDataIsoOpcional(dia) ??
              (throw const FormatException('Marque os dias de novo.')),
      },
      data: form.data('data', 'o dia do pagamento'),
      desconto: form.numero('desconto', 'para o desconto') ?? 0,
      totalVisto: visto == null ? null : visto / 100,
      como: _comoPagou(form),
      por: por,
      confirmado: form.confirmado,
    );
    return _abrirRecibos([pago]);
  }

  Future<DepoisDaColheita> _adiantar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final valor = form.numero('valor', 'para o adiantamento');
    if (valor == null) {
      throw const FormatException('Escreva o valor do adiantamento.');
    }
    final pago = await _colheita.adiantar(
      pessoaId: form.id('pessoa_id', 'a pessoa'),
      data: form.data('data', 'o dia do pagamento'),
      valor: valor,
      como: _comoPagou(form),
      por: por,
      confirmado: form.confirmado,
    );
    return _abrirRecibos([pago]);
  }

  /// Fecha o acerto de quem está marcado. A forma de pagamento, o banco e o
  /// "bom para" são os mesmos para todos; a chave Pix e o número do cheque são
  /// de cada um.
  Future<DepoisDaColheita> _acertarTurma(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final pagos = await _colheita.fecharTurma(
      [
        for (final marcada in form['pessoa_id'] ?? const <String>[])
          if (int.tryParse(marcada) case final id?)
            PessoaDaTurma(
              pessoaId: id,
              visto: form.texto('visto_$id'),
              como: _comoPagou(form, chave: 'chave_$id', cheque: 'cheque_$id'),
            ),
      ],
      de: form.data('de', 'o primeiro dia do período'),
      ate: form.data('ate', 'o último dia do período'),
      data: form.data('data', 'o dia do pagamento'),
      por: por,
      confirmado: form.confirmado,
    );
    return _abrirRecibos(pagos);
  }

  static DepoisDaColheita _abrirRecibos(List<PagamentoColheita> pagos) =>
      (ok: null, lugar: const {}, recibos: [for (final p in pagos) p.id!]);

  /// Lê a forma de pagamento. [chave] e [cheque] são os campos da chave Pix e
  /// do número do cheque.
  ///
  /// A chave que está como a tela mostrou não vale como nova: se o cadastro
  /// mudou no meio, vale a de lá.
  static ComoPagou _comoPagou(
    Map<String, List<String>> form, {
    String chave = 'chave_pix',
    String cheque = 'cheque_numero',
  }) {
    final texto = form.texto('forma');
    final forma = texto == null ? null : FormaPagamentoColheita.deTexto(texto);
    final escrita = form.texto(chave);
    final numero = form.texto(cheque);
    return ComoPagou(
      forma: forma,
      chavePix: escrita == form.texto('era_$chave') ? null : escrita,
      cheque: forma != FormaPagamentoColheita.cheque || numero == null
          ? null
          : ChequeColheita(
              numero: numero,
              banco: form.texto('cheque_banco') ?? '',
              bomPara: form.texto('cheque_bom_para') == null
                  ? null
                  : form.data('cheque_bom_para', 'o "bom para" do cheque'),
            ),
    );
  }

  // --------------------------------------------------------------- recibos

  Future<DepoisDaColheita> _desfazer(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final desfeitos = await _colheita.desfazer([
      for (final id in form['pagamento_id'] ?? const [''])
        int.tryParse(id) ?? (throw const FormatException('Escolha o recibo.')),
    ], por: por);
    return (
      ok: desfeitos.length == 1
          ? await _umDesfeito(desfeitos.single)
          : '${desfeitos.length} recibos desfeitos. Os dias voltaram para o '
                'acerto.',
      lugar: const {'ver': 'recibos'},
      recibos: const <int>[],
    );
  }

  Future<String> _umDesfeito(PagamentoColheita p) async {
    final nome = (await _repos.pessoas.buscarPorId(p.pessoaId))?.nome ?? '';
    return p.acerto
        ? 'Recibo nº ${p.id} desfeito. Os dias voltaram para o acerto de '
              '$nome.'
        : 'Recibo nº ${p.id} desfeito. O adiantamento de $nome não vale mais.';
  }

  Future<DepoisDaColheita> _relancar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final id = form.id('pagamento_id', 'o recibo');
    await _colheita.relancarNosGastos(
      id,
      por: por,
      confirmado: form.confirmado,
    );
    return (
      ok: 'Recibo nº $id lançado nos gastos.',
      lugar: const {'ver': 'recibos'},
      recibos: const <int>[],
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
