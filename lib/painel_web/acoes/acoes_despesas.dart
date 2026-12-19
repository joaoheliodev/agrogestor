import 'package:caderno_fazenda/campo/segredo.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';

/// Resultado de uma ação de despesas (redirecionamento ou tela de prévia/aviso).
class ResultadoAcaoDespesas {
  final String? ok;
  final String? erro;
  final String? avisoConfirmacao;
  final String? previaToken;
  final String? focoSecao;
  final Map<String, String> valoresForm;
  final String? formularioAviso;

  const ResultadoAcaoDespesas({
    this.ok,
    this.erro,
    this.avisoConfirmacao,
    this.previaToken,
    this.focoSecao,
    this.valoresForm = const {},
    this.formularioAviso,
  });
}

class _PreviaGuardada {
  final PreviaImportacaoDespesas previa;
  final DateTime criadaEm;

  const _PreviaGuardada(this.previa, this.criadaEm);
}

class _AvisoGuardado {
  final ResultadoAcaoDespesas resultado;
  final DateTime criadaEm;

  const _AvisoGuardado(this.resultado, this.criadaEm);
}

/// Ações HTTP da aba **Despesas** (`POST /acao/despesas/...` e export CSV).
///
/// Toda regra de negócio fica em [DespesasService]. Todas as mudanças chamam
/// [_auditoria.registrar] usando [por] (quando o login entrar, o Claude passa
/// o nome do administrador logado).
class AcoesDespesas {
  final DespesasService servico;
  final AuditoriaMemoria _auditoria;
  final DateTime Function() _agora;

  final Map<String, _PreviaGuardada> _previas = {};
  final Map<String, _AvisoGuardado> _avisos = {};
  static const int _maxPrevias = 10;
  static const Duration _validadePrevia = Duration(minutes: 15);

  AcoesDespesas(this.servico, this._auditoria, {DateTime Function()? agora})
    : _agora = agora ?? DateTime.now;

  DateTime get _hoje {
    final a = _agora();
    return DateTime(a.year, a.month, a.day);
  }

  String _origem(String? por) => por ?? 'painel do escritório';

  PreviaImportacaoDespesas? buscarPrevia(String? token) {
    _limparPreviasAntigas();
    if (token == null || token.isEmpty) {
      return null;
    }
    return _previas[token]?.previa;
  }

  /// Guarda temporariamente um aviso de confirmação para reexibir o formulário
  /// preenchido com o checkbox "Conferi, pode salvar".
  String guardarAviso(ResultadoAcaoDespesas resultado) {
    _limparPreviasAntigas();
    while (_avisos.length >= _maxPrevias) {
      _avisos.remove(_avisos.keys.first);
    }
    final token = textoAleatorio();
    _avisos[token] = _AvisoGuardado(resultado, _agora());
    return token;
  }

  ResultadoAcaoDespesas? buscarAviso(String? token) {
    _limparPreviasAntigas();
    if (token == null || token.isEmpty) {
      return null;
    }
    return _avisos[token]?.resultado;
  }

  /// Exporta uma das três abas no mesmo formato CSV do terminal.
  Future<({String nome, String csv})?> exportarCsv(String arquivo) async {
    final dados = await servico.carregar();
    return switch (arquivo) {
      'cadastro_de_contas.csv' => (
        nome: 'cadastro_de_contas.csv',
        csv: escreverCadastro(dados),
      ),
      'contas_do_mes.csv' => (
        nome: 'contas_do_mes.csv',
        csv: escreverContasDoMes(dados, _hoje),
      ),
      'pagamentos.csv' => (
        nome: 'pagamentos.csv',
        csv: escreverPagamentos(dados, _hoje),
      ),
      _ => null,
    };
  }

  Future<ResultadoAcaoDespesas> cadastrarConta(
    Map<String, List<String>> form, {
    String? por,
  }) async {
    final nome = _obrigatorio(form, 'nome', 'nome da conta');
    final tipoTexto = _obrigatorio(form, 'tipo', 'tipo');
    final tipo = TipoConta.ler(tipoTexto);
    if (tipo == null) {
      throw const FormatException('Escolha o tipo: Fixa ou Variável.');
    }
    final obs = _opcional(form, 'observacao') ?? '';
    final nova = await servico.cadastrarConta(
      nome: nome,
      tipo: tipo,
      observacao: obs,
    );
    _auditoria.registrar(
      tabela: 'conta_despesa',
      chaveRegistro: nova.nome,
      acao: 'CADASTRO',
      resumo: 'Conta de despesa "${nova.nome}" (${nova.tipo.texto})',
      origem: _origem(por),
      dataHora: _agora(),
    );
    return ResultadoAcaoDespesas(ok: 'Conta "${nova.nome}" cadastrada!');
  }

  Future<ResultadoAcaoDespesas> alternarConta(
    Map<String, List<String>> form, {
    String? por,
  }) async {
    final nome = _obrigatorio(form, 'nome', 'nome da conta');
    final emUsoTexto = _obrigatorio(form, 'em_uso', 'situação');
    final emUso = emUsoTexto == '1' || emUsoTexto == 'sim';
    final atualizada = await servico.alternarEmUsoConta(
      nome: nome,
      emUso: emUso,
    );
    _auditoria.registrar(
      tabela: 'conta_despesa',
      chaveRegistro: atualizada.nome,
      acao: 'ALTERACAO',
      resumo: emUso
          ? 'Conta "${atualizada.nome}" reativada'
          : 'Conta "${atualizada.nome}" marcada como fora de uso',
      origem: _origem(por),
      dataHora: _agora(),
    );
    return ResultadoAcaoDespesas(
      ok: emUso
          ? 'Conta "${atualizada.nome}" voltou a ficar em uso.'
          : 'Conta "${atualizada.nome}" marcada como fora de uso.',
    );
  }

  Future<ResultadoAcaoDespesas> lancarConta(
    Map<String, List<String>> form, {
    String? por,
  }) async {
    final conta = _obrigatorio(form, 'conta', 'conta');
    final mesTexto = _obrigatorio(form, 'mes', 'mês da conta');
    final mes = Competencia.ler(mesTexto);
    if (mes == null) {
      throw const FormatException(
        'Mês inválido. Use mês/ano, por exemplo 11/2026 ou 2026-11.',
      );
    }
    final valor = _numero(form, 'valor', 'valor da conta');
    final vencTexto = _opcional(form, 'vencimento');
    final confirmado = _opcional(form, 'confirmado') == 'sim';
    final obs = _opcional(form, 'observacao') ?? '';
    final valores = _achatar(form);

    try {
      final vencimento = vencTexto == null
          ? null
          : lerDataDespesa(
              vencTexto,
              _hoje,
              campo: 'vencimento',
              confirmarSemAno: confirmado,
            );
      final r = await servico.lancarContaDoMes(
        conta: conta,
        mes: mes,
        valor: valor,
        vencimento: vencimento,
        observacao: obs,
        confirmado: confirmado,
      );
      _auditoria.registrar(
        tabela: 'conta_mes',
        chaveRegistro: r.conta.chave,
        acao: r.somou ? 'ALTERACAO' : 'CADASTRO',
        resumo: r.somou
            ? 'Somou ${reais(valor)} em ${r.conta.chave} (total ${reais(r.conta.valor)})'
            : 'Lançou conta ${r.conta.chave} (${reais(r.conta.valor)})',
        origem: _origem(por),
        dataHora: _agora(),
      );
      return ResultadoAcaoDespesas(
        ok: r.somou
            ? '${r.conta.chave} agora vale ${reais(r.conta.valor)}.'
            : 'Conta lançada: ${r.conta.chave}, ${reais(r.conta.valor)}.',
      );
    } on ValorForaDoComumException catch (e) {
      return ResultadoAcaoDespesas(
        avisoConfirmacao: e.mensagem,
        formularioAviso: 'lancar-conta',
        focoSecao: 'sec-lancar-conta',
        valoresForm: valores,
      );
    }
  }

  Future<ResultadoAcaoDespesas> lancarPagamento(
    Map<String, List<String>> form, {
    String? por,
  }) async {
    final conta = _obrigatorio(form, 'conta', 'conta');
    final formaTexto = _obrigatorio(form, 'forma', 'forma de pagamento');
    final forma = FormaPagamento.ler(formaTexto);
    if (forma == null) {
      throw const FormatException('Escolha uma forma de pagamento válida.');
    }
    final valor = _numero(form, 'valor', 'valor pago');
    final dataTexto = _obrigatorio(form, 'data', 'data do pagamento');
    final mesTexto = _opcional(form, 'mes');
    final numeroCheque = _opcional(form, 'numero_cheque') ?? '';
    final quemRecebeu = _opcional(form, 'quem_recebeu') ?? '';
    final obs = _opcional(form, 'observacao') ?? '';
    final confirmado = _opcional(form, 'confirmado') == 'sim';
    final valores = _achatar(form);

    try {
      final data = lerDataDespesa(
        dataTexto,
        _hoje,
        campo: 'data do pagamento',
        confirmarSemAno: confirmado,
      );
      final mes = mesTexto == null
          ? Competencia.de(data)
          : Competencia.ler(mesTexto);
      if (mes == null) {
        throw const FormatException(
          'Mês da conta inválido. Use mês/ano, por exemplo 11/2026.',
        );
      }
      final r = await servico.lancarPagamento(
        conta: conta,
        mesDaConta: mes,
        forma: forma,
        valor: valor,
        data: data,
        numeroCheque: numeroCheque,
        quemRecebeu: quemRecebeu,
        observacao: obs,
        confirmado: confirmado,
      );
      final desc = r.pagamento.eCheque
          ? 'cheque ${r.pagamento.numeroCheque}'
          : r.pagamento.forma.texto;
      _auditoria.registrar(
        tabela: 'pagamento_despesa',
        chaveRegistro: r.pagamento.chave,
        acao: 'CADASTRO',
        resumo:
            'Lançou $desc de ${reais(r.pagamento.valor)} em ${r.pagamento.chave}',
        origem: _origem(por),
        dataHora: _agora(),
      );
      final extra = r.ajustes.isEmpty ? '' : ' (${r.ajustes.join('; ')})';
      return ResultadoAcaoDespesas(
        ok:
            'Pagamento lançado: $desc, ${reais(r.pagamento.valor)} em '
            '${r.pagamento.chave}$extra.',
      );
    } on ValorForaDoComumException catch (e) {
      return ResultadoAcaoDespesas(
        avisoConfirmacao: e.mensagem,
        formularioAviso: 'lancar-pagamento',
        focoSecao: 'sec-lancar-pagamento',
        valoresForm: valores,
      );
    }
  }

  Future<ResultadoAcaoDespesas> darBaixa(
    Map<String, List<String>> form, {
    String? por,
  }) async {
    final assinatura = _obrigatorio(form, 'assinatura', 'cheque');
    final diaTexto = _obrigatorio(form, 'dia_desconto', 'dia em que caiu');
    final extratoTexto = _opcional(form, 'valor_extrato');
    final valorExtrato = extratoTexto == null
        ? null
        : _parseNumero(extratoTexto, 'valor no extrato');
    final confirmado = _opcional(form, 'confirmado') == 'sim';
    final valores = _achatar(form);

    try {
      final dia = lerDataDespesa(
        diaTexto,
        _hoje,
        campo: 'dia em que caiu',
        confirmarSemAno: confirmado,
      );
      final atualizado = await servico.darBaixaCheque(
        assinaturaCheque: assinatura,
        diaDesconto: dia,
        valorExtrato: valorExtrato,
        confirmado: confirmado,
      );
      _auditoria.registrar(
        tabela: 'pagamento_despesa',
        chaveRegistro: atualizado.numeroCheque,
        acao: 'ALTERACAO',
        resumo:
            'Baixa do cheque nº ${atualizado.numeroCheque} em ${dataBr(dia)} '
            '(${atualizado.chave})',
        origem: _origem(por),
        dataHora: _agora(),
      );
      return ResultadoAcaoDespesas(
        ok:
            'Cheque nº ${atualizado.numeroCheque} descontado em '
            '${dataBr(dia)}.',
      );
    } on ValorForaDoComumException catch (e) {
      return ResultadoAcaoDespesas(
        avisoConfirmacao: e.mensagem,
        formularioAviso: 'dar-baixa',
        focoSecao: 'sec-cheques',
        valoresForm: valores,
      );
    }
  }

  Future<ResultadoAcaoDespesas> prepararImportacao(
    List<ArquivoCsvEnviado> arquivos,
  ) async {
    final previa = await servico.prepararImportacaoCsv([
      for (final a in arquivos) (nome: a.nome, conteudo: a.conteudo),
    ]);
    _limparPreviasAntigas();
    while (_previas.length >= _maxPrevias) {
      _previas.remove(_previas.keys.first);
    }
    final token = textoAleatorio();
    _previas[token] = _PreviaGuardada(previa, _agora());
    return ResultadoAcaoDespesas(previaToken: token, focoSecao: 'sec-importar');
  }

  Future<ResultadoAcaoDespesas> confirmarImportacao(
    Map<String, List<String>> form, {
    String? por,
  }) async {
    final token = _obrigatorio(form, 'token', 'prévia');
    final guardada = _previas.remove(token);
    if (guardada == null ||
        _agora().difference(guardada.criadaEm) > _validadePrevia) {
      throw DadoInvalidoException(
        'prévia',
        'essa prévia expirou; envie os arquivos CSV de novo',
      );
    }
    final r = await servico.confirmarImportacaoCsv(guardada.previa);
    final abas = guardada.previa.resumos.map((e) => e.aba.titulo).join(', ');
    _auditoria.registrar(
      tabela: 'despesas_csv',
      chaveRegistro: dataIso(_hoje),
      acao: 'IMPORTACAO',
      resumo:
          'Planilha de despesas importada ($abas): ${r.contas} contas, '
          '${r.contasDoMes} contas do mês, ${r.pagamentos} pagamentos',
      origem: _origem(por),
      dataHora: _agora(),
    );
    final aviso = r.problemas > 0
        ? ' Há ${r.problemas} ponto(s) para conferir em "Conferir erros".'
        : '';
    return ResultadoAcaoDespesas(ok: 'Planilha trazida com sucesso!$aviso');
  }

  void _limparPreviasAntigas() {
    final agora = _agora();
    _previas.removeWhere(
      (_, v) => agora.difference(v.criadaEm) > _validadePrevia,
    );
    _avisos.removeWhere(
      (_, v) => agora.difference(v.criadaEm) > _validadePrevia,
    );
  }

  static String _obrigatorio(
    Map<String, List<String>> form,
    String chave,
    String rotulo,
  ) {
    final v = form[chave]?.firstOrNull?.trim() ?? '';
    if (v.isEmpty) {
      throw FormatException('Preencha o campo "$rotulo".');
    }
    return v;
  }

  static String? _opcional(Map<String, List<String>> form, String chave) {
    final v = form[chave]?.firstOrNull?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  static double _numero(
    Map<String, List<String>> form,
    String chave,
    String rotulo,
  ) {
    return _parseNumero(_obrigatorio(form, chave, rotulo), rotulo);
  }

  static double _parseNumero(String bruto, String rotulo) {
    final limpo = bruto.replaceAll('R\$', '').trim();
    final v = lerNumero(limpo);
    if (v == null) {
      throw FormatException(
        'Número inválido para $rotulo (use 1.500,50 ou 25,10).',
      );
    }
    return v;
  }

  static Map<String, String> _achatar(Map<String, List<String>> form) => {
    for (final e in form.entries)
      if (e.value.isNotEmpty) e.key: e.value.first,
  };
}
