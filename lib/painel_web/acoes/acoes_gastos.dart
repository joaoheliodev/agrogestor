import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/banco_service.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/fixos_service.dart';
import 'package:caderno_fazenda/despesas/leitor_extrato.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/painel_web/acoes/campos_do_formulario.dart';
import 'package:caderno_fazenda/painel_web/acoes/em_espera.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/campos_do_gasto.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';

/// O que a pessoa mandou para a tela Gastos e ainda não foi guardado.
class EnviosEmEspera {
  /// As fotos de um gasto que voltou para corrigir. São poucas de uma vez
  /// porque cada uma pesa na memória do servidor.
  final fotos = EmEspera<List<NovoRecibo>>(maximo: 3);
  final extratos = EmEspera<ExtratoLido>(maximo: 5);
  final planilhas = EmEspera<PreviaImportacaoDespesas>(maximo: 5);
}

/// Quanto cabe em um envio, em MB, e o que dizer quando passa.
const _limites = {
  'extrato-previa': (
    mega: 5,
    grandeDemais:
        'Este arquivo é grande demais para ser um extrato. Peça ao banco um '
        'período menor.',
  ),
  'planilha-previa': (
    mega: 2,
    grandeDemais: 'Arquivo grande demais (o máximo são 2 MB).',
  ),
};

const _limiteDasFotos = (
  mega: 20,
  grandeDemais:
      'Nada foi salvo: as fotos juntas são grandes demais. Mande uma de cada '
      'vez.',
);

/// Uma parte da tela Gastos, com o que vai no endereço dela.
typedef _Lugar = ({String parte, Map<String, String?> mais, String? ancora});

_Lugar _em(
  String parte, {
  Map<String, String?> mais = const {},
  String? ancora,
}) => (parte: parte, mais: mais, ancora: ancora);

_Lugar _noGasto(Object? id, {String? ancora}) =>
    _em('gasto', mais: {'id': '$id'}, ancora: ancora);

/// O que a tela **Gastos** grava.
class AcoesGastos {
  final DespesasService _despesas;
  final RecibosRepository _recibos;
  final EnviosEmEspera _envios;
  final AuditoriaMemoria _auditoria;
  final BancoService _banco;
  final FixosService _fixos;

  AcoesGastos(this._despesas, this._recibos, this._envios, this._auditoria)
    : _banco = BancoService(_despesas.gravador),
      _fixos = FixosService(_despesas.gravador);

  /// Lê um formulário que veio com arquivo. Lança [FormatException] se ele é
  /// grande demais ou não chegou inteiro.
  Future<FormularioEnviado> lerArquivos(HttpRequest req, String acao) {
    final (:mega, :grandeDemais) = _limites[acao] ?? _limiteDasFotos;
    return lerMultipart(
      req,
      limite: mega * 1024 * 1024,
      grandeDemais: grandeDemais,
    );
  }

  /// O endereço da tela depois de um envio que não deu para ler. Só sobrou o
  /// que estava no endereço do formulário ([q]).
  static String semOEnvio(String acao, Map<String, String> q, String motivo) =>
      _ir(
        _aoDarErrado(acao, {
          for (final MapEntry(:key, :value) in q.entries) key: [value],
        }),
        erro: motivo,
      );

  /// Faz a [acao] que o formulário pede e devolve o endereço da tela que a
  /// pessoa vê depois, com o recado do que aconteceu.
  Future<String> responder(
    String acao,
    FormularioEnviado envio, {
    required String por,
  }) async {
    final form = envio.campos;
    if (acao == 'lancar') {
      return _lancarComFotos(envio, por: por);
    }
    return _tentar(
      () => _fazer(acao, envio, por: por),
      aoDarErrado: _aoDarErrado(acao, form),
      conferir: switch (acao) {
        'mudar-pagamento' => 'pagamento-${form.texto('id_pagamento')}',
        'baixa' => 'baixa-${form.texto('id_pagamento')}',
        _ => acao,
      },
    );
  }

  /// Faz e, se algo não estiver certo, volta para [aoDarErrado] com o motivo.
  static Future<String> _tentar(
    Future<String> Function() fazer, {
    required _Lugar aoDarErrado,
    required String conferir,
  }) async {
    String voltar(String erro, {String? conferir}) => _ir((
      parte: aoDarErrado.parte,
      mais: {...aoDarErrado.mais, 'conferir': conferir},
      ancora: aoDarErrado.ancora,
    ), erro: erro);
    try {
      return await fazer();
    } on ValorForaDoComumException catch (erro) {
      return voltar(
        '${comPonto(erro.frase)} Se está certo, marque "Conferi" e salve de '
        'novo.',
        conferir: conferir,
      );
    } on DadoInvalidoException catch (erro) {
      return voltar(comPonto(erro.frase));
    } on SystemAgroException catch (erro) {
      return voltar(fraseNaTela(erro));
    } on FormatException catch (erro) {
      return voltar(erro.message);
    }
  }

  static String _ir(_Lugar lugar, {String? ok, String? erro}) => Uri(
    path: '/',
    queryParameters: {
      'aba': 'despesas',
      'ver': lugar.parte,
      for (final MapEntry(:key, :value) in lugar.mais.entries)
        if (value != null && value.isNotEmpty) key: _cabe(value),
      if (ok != null) 'ok': _cabe(ok),
      if (erro != null) 'erro': _cabe(erro),
    },
    // Com recado, a tela abre no alto, onde ele está.
    fragment: ok == null && erro == null ? lugar.ancora : null,
  ).toString();

  /// O recado pode repetir o que a pessoa escreveu. Um texto enorme colado por
  /// engano não cabe no endereço.
  static String _cabe(String texto) =>
      texto.length > 600 ? '${texto.substring(0, 600)}…' : texto;

  /// De onde o formulário saiu (o campo `volta`): uma parte da tela, ou a
  /// página de um gasto (`gasto-12`).
  static _Lugar _volta(Map<String, List<String>> form, {String? senao}) {
    final volta = form.texto('volta') ?? senao;
    if (volta != null && volta.startsWith('gasto-')) {
      return _noGasto(int.tryParse(volta.substring(6)));
    }
    return _em(
      ParteDosGastos.abas.any((a) => a.codigo == volta)
          ? volta!
          : ParteDosGastos.padrao,
    );
  }

  static _Lugar _aoDarErrado(String acao, Map<String, List<String>> form) {
    final idGasto = int.tryParse(form.texto('id_gasto') ?? '');
    return switch (acao) {
      'lancar' => _em(
        'lancar',
        mais: {
          'saida': form.texto('id_saida'),
          'volta': form.texto('volta'),
          'conta': _tipoEscrito(form).criar ? null : form.texto('conta'),
          'mes': form.texto('mes'),
        },
      ),
      'explicar' when form.texto('volta') != null => _volta(form),
      'explicar' ||
      'mudar' ||
      'apagar' ||
      'pagar' ||
      'mudar-pagamento' ||
      'apagar-pagamento' ||
      'juntar-recibo' ||
      'apagar-recibo' => _noGasto(idGasto),
      'saida-explicar' ||
      'saida-ligar' ||
      'saida-pagar' => _em('banco', mais: {'saida': form.texto('id_saida')}),
      'saldo' => _em('cheques'),
      'extrato-previa' ||
      'extrato-guardar' ||
      'extrato-desfazer' => _em('banco'),
      'fixo-definir' => _em(
        'tipos',
        mais: {'fixo': _tipoEscrito(form).criar ? null : form.texto('conta')},
      ),
      _ => _volta(form, senao: 'tipos'),
    };
  }

  Future<String> _fazer(
    String acao,
    FormularioEnviado envio, {
    required String por,
  }) {
    final form = envio.campos;
    return switch (acao) {
      'mudar' => _mudar(form, por: por),
      'apagar' => _apagar(form, por: por),
      'explicar' => _explicar(form, por: por),
      'pagar' => _pagar(form, por: por),
      'mudar-pagamento' => _mudarPagamento(form, por: por),
      'apagar-pagamento' => _apagarPagamento(form, por: por),
      'baixa' => _baixa(form, por: por),
      'desfazer-baixa' => _desfazerBaixa(form, por: por),
      'juntar-recibo' => _juntarRecibo(envio, por: por),
      'apagar-recibo' => _apagarRecibo(form, por: por),
      'saldo' => _saldo(form, por: por),
      'extrato-previa' => _previaDoExtrato(envio.arquivos),
      'extrato-guardar' => _guardarExtrato(form, por: por),
      'extrato-desfazer' => _desfazerExtrato(form, por: por),
      'saida-explicar' => _explicarSaida(form, por: por),
      'saida-voltar' => _voltarSaida(form, por: por),
      'saida-ligar' => _ligarSaida(form, por: por),
      'saida-pagar' => _pagarComSaida(form, por: por),
      'desligar' => _desligar(form, por: por),
      'tipo-novo' => _criarTipo(form, por: por),
      'tipo-uso' => _trocarUso(form, por: por),
      'fixo-definir' => _definirFixo(form, por: por),
      'fixo-encerrar' => _encerrarFixo(form, por: por),
      'fixo-mudou' => _fixoMudou(form, por: por),
      'fixo-so-este-mes' => _fixoSoEsteMes(form, por: por),
      'planilha-previa' => _previaDaPlanilha(envio.arquivos),
      'planilha-confirmar' => _trazerPlanilha(form, por: por),
      _ => Future.value(_ir(_em(ParteDosGastos.padrao))),
    };
  }

  void _anotar(
    String acao,
    String resumo, {
    String tabela = 'conta_mes',
    Object? id,
    required String por,
  }) => _auditoria.registrar(
    tabela: tabela,
    chaveRegistro: '${id ?? ''}',
    acao: acao,
    resumo: resumo,
    origem: por,
    dataHora: _despesas.gravador.agora(),
  );

  static String _oGasto(ContaDoMes g) => '${g.titulo}, ${reais(g.valor)}';

  static String _oCheque(Pagamento p) =>
      'Cheque ${p.numeroCheque.isEmpty ? 'sem número' : p.numeroCheque}';

  // ------------------------------------------------------------ o gasto

  static ({String? nome, bool criar}) _tipoEscrito(
    Map<String, List<String>> form,
  ) {
    final escolhido = form.texto('conta');
    final criar = escolhido == tipoPorCriar;
    return (nome: criar ? form.texto('conta_nova') : escolhido, criar: criar);
  }

  static double _valor(
    Map<String, List<String>> form,
    String campo,
    String oQue,
  ) =>
      form.numero(campo, 'em $oQue', exemplo: '1.250,00') ??
      (throw FormatException('Escreva $oQue.'));

  static Competencia? _mes(Map<String, List<String>> form, String campo) {
    final escrito = form.texto(campo);
    return escrito == null
        ? null
        : Competencia.ler(escrito) ??
              (throw FormatException(
                'Não entendi o mês ${entreAspas(escrito)}. Escreva como '
                '12/2026.',
              ));
  }

  /// Como estava o que a pessoa viu, para não salvar por cima do que outra
  /// mudou no meio (ver `exigirComoVisto`).
  static String? _visto(Map<String, List<String>> form) => form.texto('visto');

  static const _oDiaDoPagamento = 'o dia em que pagou';
  static const _oBomPara = 'o "bom para" do cheque';

  static DateTime? _vencimento(Map<String, List<String>> form) =>
      form.dataSeTiver('vencimento', 'o dia em que vence');

  static FormaPagamento _forma(Map<String, List<String>> form) =>
      FormaPagamento.ler(form.texto('forma') ?? '') ??
      (throw const FormatException('Diga como pagou.'));

  /// O gasto escrito no formulário. Com [forma], já com o pagamento.
  static NovoGasto _lerGasto(
    Map<String, List<String>> form, {
    FormaPagamento? forma,
    DateTime? vencimento,
  }) {
    final tipo = _tipoEscrito(form);
    final naoSei = form.marcado('nao_sei') || eNaoIdentificado(tipo.nome);
    final nome = naoSei ? tipoNaoIdentificado : tipo.nome;
    if (nome == null) {
      throw FormatException(
        tipo.criar
            ? 'Escreva o nome do tipo de gasto.'
            : 'Escolha o tipo de gasto.',
      );
    }
    return NovoGasto(
      conta: nome,
      contaNova: naoSei || tipo.criar,
      naoIdentificado: naoSei,
      descricao:
          form.texto('descricao') ??
          (naoSei ? form.texto('texto_do_banco') : null) ??
          '',
      explicacao: form.texto('explicacao') ?? '',
      valor: _valor(form, 'valor', 'o valor do gasto'),
      data: form.data('data', 'o dia do gasto'),
      mes: _mes(form, 'mes'),
      vencimento: vencimento,
      pessoas: [
        for (final p in form['pessoas'] ?? const <String>[])
          int.tryParse(p) ??
              (throw const FormatException('Escolha um funcionário da lista.')),
      ],
      observacao: form.texto('observacao') ?? '',
      forma: forma,
      dataPagamento: form.dataSeTiver('data_pagamento', _oDiaDoPagamento),
      numeroCheque: form.texto('numero_cheque') ?? '',
      chequeBanco: form.texto('cheque_banco') ?? '',
      bomPara: form.dataSeTiver('bom_para', _oBomPara),
      quemRecebeu: form.texto('quem_recebeu') ?? '',
      idSaida: forma == null
          ? null
          : int.tryParse(form.texto('id_saida') ?? ''),
    );
  }

  /// As fotos ficam guardadas até o gasto ser salvo: se algum campo voltar para
  /// corrigir, a pessoa não precisa mandar de novo.
  Future<String> _lancarComFotos(
    FormularioEnviado envio, {
    required String por,
  }) {
    final form = envio.campos;
    final (:fotos, :erro) = _lerFotos(
      envio.arquivos,
      jaVieram: _envios.fotos.tirar(form.texto('fotos')),
    );
    final senha = fotos.isEmpty ? null : _envios.fotos.guardar(fotos);
    return _tentar(
      () async {
        if (erro != null) {
          throw erro;
        }
        final depois = await _lancar(form, fotos, por: por);
        _envios.fotos.tirar(senha);
        return depois;
      },
      aoDarErrado: _em(
        'lancar',
        mais: {..._aoDarErrado('lancar', form).mais, 'fotos': senha},
      ),
      conferir: '1',
    );
  }

  Future<String> _lancar(
    Map<String, List<String>> form,
    List<NovoRecibo> fotos, {
    required String por,
  }) async {
    final comoPagou = form.texto('forma');
    if (comoPagou == null) {
      throw const FormatException(
        'Diga como pagou. Se ainda não pagou, escolha "Ainda não pagou".',
      );
    }
    final pago = comoPagou != aindaNaoPago;
    final salvo = await _despesas.lancarGasto(
      _lerGasto(
        form,
        forma: pago ? _forma(form) : null,
        vencimento: pago ? null : _vencimento(form),
      ),
      por: por,
      confirmado: form.confirmado,
    );
    final gasto = salvo.gasto;
    _anotar(
      'LANCAMENTO',
      'Gasto lançado: ${_oGasto(gasto)}',
      id: gasto.id,
      por: por,
    );
    if (fotos.isNotEmpty && !await _guardarFotos(gasto, fotos, por: por)) {
      return _ir(
        _noGasto(gasto.id),
        erro:
            'O gasto foi salvo, mas a foto do recibo não. Mande a foto de novo '
            'aqui embaixo.',
      );
    }
    final pagamento = salvo.pagamento;
    return _ir(
      _volta(form),
      ok: [
        'Gasto salvo: ${_oGasto(gasto)}.',
        if (pagamento != null && pagamento.chequeAguardando)
          'O cheque fica em Cheques até cair na conta.',
        if (pagamento != null && pagamento.conferidoNoBanco)
          'Bateu com o extrato do banco.',
        if (salvo.fixoDiferente case final f?)
          '${f.frase} Diga o que aconteceu em Para resolver.',
      ].join(' '),
    );
  }

  Future<String> _mudar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final mudado = await _despesas.mudarGasto(
      form.id('id_gasto', 'o gasto'),
      _lerGasto(form, vencimento: _vencimento(form)),
      por: por,
      confirmado: form.confirmado,
      visto: _visto(form),
    );
    _anotar(
      'ALTERACAO',
      'Gasto corrigido: ${_oGasto(mudado)}',
      id: mudado.id,
      por: por,
    );
    return _ir(_noGasto(mudado.id), ok: 'Correção salva.');
  }

  Future<String> _apagar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final apagado = await _despesas.apagarGasto(
      form.id('id_gasto', 'o gasto'),
      por: por,
      visto: _visto(form),
    );
    await _tirarRecibosSoltos();
    _anotar(
      'EXCLUSAO',
      'Gasto apagado: ${_oGasto(apagado)}',
      id: apagado.id,
      por: por,
    );
    final mes = apagado.mes.iso;
    return _ir(
      _em('extrato', mais: {'de': mes, 'ate': mes}),
      ok: 'Gasto apagado: ${_oGasto(apagado)}.',
    );
  }

  Future<void> _tirarRecibosSoltos() async {
    final dados = await _despesas.carregar();
    await _recibos.manterSo({for (final g in dados.contasDoMes) ?g.id});
  }

  Future<String> _explicar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final gasto = await _despesas.explicarGasto(
      form.id('id_gasto', 'o gasto'),
      form.texto('explicacao') ?? '',
      por: por,
    );
    _anotar(
      'ALTERACAO',
      'Gasto explicado (${_oGasto(gasto)}): ${gasto.explicacao}',
      id: gasto.id,
      por: por,
    );
    return _ir(
      _volta(form, senao: 'gasto-${gasto.id}'),
      ok: 'Explicação salva. Ela aparece no extrato.',
    );
  }

  // --------------------------------------------------------- pagamentos

  static NovoPagamento _lerPagamento(Map<String, List<String>> form) =>
      NovoPagamento(
        forma: _forma(form),
        valor: _valor(form, 'valor', 'quanto pagou'),
        data: form.data('data_pagamento', _oDiaDoPagamento),
        numeroCheque: form.texto('numero_cheque') ?? '',
        chequeBanco: form.texto('cheque_banco') ?? '',
        bomPara: form.dataSeTiver('bom_para', _oBomPara),
        quemRecebeu: form.texto('quem_recebeu') ?? '',
        observacao: form.texto('observacao') ?? '',
      );

  Future<String> _pagar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final salvo = await _despesas.pagarGasto(
      form.id('id_gasto', 'o gasto'),
      _lerPagamento(form),
      por: por,
      confirmado: form.confirmado,
    );
    _anotarPagamento('LANCAMENTO', 'Pagamento lançado', salvo, por: por);
    return _ir(_noGasto(salvo.gasto.id), ok: 'Pagamento salvo.');
  }

  void _anotarPagamento(
    String acao,
    String oQue,
    ResultadoGasto salvo, {
    required String por,
  }) => _anotar(
    acao,
    '$oQue: ${salvo.gasto.titulo}, ${reais(salvo.pagamento?.valor ?? 0)}',
    tabela: 'pagamento_despesa',
    id: salvo.pagamento?.id,
    por: por,
  );

  Future<String> _mudarPagamento(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final p = await _despesas.mudarPagamento(
      form.id('id_pagamento', 'o pagamento'),
      _lerPagamento(form),
      por: por,
      confirmado: form.confirmado,
      visto: _visto(form),
    );
    _anotar(
      'ALTERACAO',
      'Pagamento corrigido: ${p.conta}, ${reais(p.valor)}',
      tabela: 'pagamento_despesa',
      id: p.id,
      por: por,
    );
    return _ir(
      _noGasto(form.texto('id_gasto')),
      ok: 'Correção do pagamento salva.',
    );
  }

  Future<String> _apagarPagamento(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final p = await _despesas.apagarPagamento(
      form.id('id_pagamento', 'o pagamento'),
      por: por,
      visto: _visto(form),
    );
    _anotar(
      'EXCLUSAO',
      'Pagamento apagado: ${p.conta}, ${reais(p.valor)}',
      tabela: 'pagamento_despesa',
      id: p.id,
      por: por,
    );
    return _ir(
      _noGasto(form.texto('id_gasto')),
      ok: 'Pagamento apagado. O gasto voltou a ficar por pagar.',
    );
  }

  Future<String> _baixa(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final p = await _despesas.darBaixaCheque(
      idPagamento: form.id('id_pagamento', 'o cheque'),
      diaDesconto: form.data('dia', 'o dia em que o cheque caiu'),
      por: por,
      confirmado: form.confirmado,
    );
    final oQue = '${_oCheque(p)} caiu em ${formatarData(p.dataDesconto!)}';
    _anotar(
      'BAIXA_CHEQUE',
      '$oQue, ${reais(p.valor)}',
      tabela: 'pagamento_despesa',
      id: p.id,
      por: por,
    );
    return _ir(_volta(form, senao: 'cheques'), ok: '$oQue.');
  }

  Future<String> _desfazerBaixa(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final p = await _despesas.desfazerBaixa(
      form.id('id_pagamento', 'o cheque'),
      por: por,
    );
    final oQue = '${_oCheque(p)} voltou a esperar';
    _anotar(
      'ALTERACAO',
      '$oQue, ${reais(p.valor)}',
      tabela: 'pagamento_despesa',
      id: p.id,
      por: por,
    );
    return _ir(_volta(form, senao: 'cheques'), ok: '$oQue.');
  }

  // ------------------------------------------------------------ recibos

  /// As fotos boas que chegaram, junto com as que [jaVieram] antes, e o que há
  /// de errado com alguma delas.
  static ({List<NovoRecibo> fotos, DadoInvalidoException? erro}) _lerFotos(
    List<ArquivoEnviado> arquivos, {
    List<NovoRecibo>? jaVieram,
  }) {
    final fotos = [...?jaVieram];
    DadoInvalidoException? erro;
    for (final a in arquivos.where((a) => a.campo == 'recibos')) {
      try {
        // Uma cópia só da foto: o envio inteiro não fica preso na memória.
        final foto = NovoRecibo(a.nome, Uint8List.fromList(a.bytes));
        final repetida = fotos.any(
          (f) =>
              f.nome == foto.nome && f.conteudo.length == foto.conteudo.length,
        );
        if (!repetida) {
          fotos.add(foto);
        }
      } on DadoInvalidoException catch (e) {
        erro ??= e;
      }
    }
    try {
      conferirQuantosRecibos(0, fotos.length);
    } on DadoInvalidoException catch (e) {
      erro ??= e;
      fotos.length = maximoDeRecibos;
    }
    return (fotos: fotos, erro: erro);
  }

  Future<bool> _guardarFotos(
    ContaDoMes gasto,
    List<NovoRecibo> fotos, {
    required String por,
  }) async {
    try {
      await _recibos.guardar(
        gasto.id!,
        fotos,
        por: por,
        em: _despesas.gravador.agora(),
      );
    } on SystemAgroException catch (erro, pilha) {
      RegistroErros.registrar('painel guardar recibo', erro, pilha);
      return false;
    }
    _anotar(
      'LANCAMENTO',
      '${contar(fotos.length, 'recibo guardado', 'recibos guardados')} em '
          '${gasto.titulo}',
      tabela: 'gasto_anexo',
      id: gasto.id,
      por: por,
    );
    return true;
  }

  Future<String> _juntarRecibo(
    FormularioEnviado envio, {
    required String por,
  }) async {
    final id = envio.campos.id('id_gasto', 'o gasto');
    final gasto = (await _despesas.carregar()).gastoComId(id);
    if (gasto == null) {
      throw const FormatException('Este gasto não existe mais.');
    }
    final (:fotos, :erro) = _lerFotos(envio.arquivos);
    if (fotos.isEmpty) {
      throw erro ?? const FormatException('Escolha a foto do recibo.');
    }
    conferirQuantosRecibos((await _recibos.doGasto(id)).length, fotos.length);
    if (!await _guardarFotos(gasto, fotos, por: por)) {
      return _ir(
        _noGasto(id),
        erro: 'Não deu para guardar a foto agora. Tente de novo.',
      );
    }
    return _ir(
      _noGasto(id),
      ok: erro == null ? 'Recibo guardado.' : null,
      erro: erro == null
          ? null
          : 'Uma parte foi guardada. ${comPonto(erro.frase)}',
    );
  }

  Future<String> _apagarRecibo(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final recibo = await _recibos.comId(form.id('id_recibo', 'o recibo'));
    if (recibo == null) {
      throw const FormatException('Este recibo já foi apagado.');
    }
    await _recibos.apagar(recibo, por: por);
    _anotar(
      'EXCLUSAO',
      'Recibo apagado: ${recibo.nome}',
      tabela: 'gasto_anexo',
      id: recibo.id,
      por: por,
    );
    return _ir(_noGasto(recibo.idGasto), ok: 'Recibo apagado.');
  }

  // -------------------------------------------------------------- banco

  Future<String> _saldo(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final escrito = form.numero('saldo', 'no saldo', exemplo: '12.300,00');
    if (escrito == null) {
      throw const FormatException('Escreva quanto tem no banco.');
    }
    final saldo = await _banco.anotarSaldoDeHoje(
      contaBanco: form.texto('conta_banco') ?? '',
      valor: escrito,
      por: por,
    );
    _anotar(
      'LANCAMENTO',
      'Saldo do banco: ${reais(saldo.valor)}',
      tabela: 'banco_saldo',
      por: por,
    );
    return _ir(_em('cheques'), ok: 'Saldo salvo: ${reais(saldo.valor)}.');
  }

  Future<String> _previaDoExtrato(List<ArquivoEnviado> arquivos) async {
    final arquivo = arquivos.firstOrNull;
    if (arquivo == null) {
      throw const FormatException('Escolha o arquivo do extrato.');
    }
    final senha = _envios.extratos.guardar(_banco.ler(arquivo.bytes));
    return _ir(_em('banco', mais: {'previa': senha}));
  }

  Future<String> _guardarExtrato(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final extrato = _envios.extratos.tirar(form.texto('previa'));
    if (extrato == null) {
      throw const FormatException(
        'Passou muito tempo desde que você escolheu o arquivo. Escolha de '
        'novo.',
      );
    }
    final r = await _banco.guardar(extrato, por: por);
    final novas = contar(r.novas.length, 'saída nova', 'saídas novas');
    _anotar(
      'IMPORTACAO',
      'Extrato do banco de ${formatarData(extrato.de)} a '
          '${formatarData(extrato.ate)}: $novas',
      tabela: 'banco_lancamento',
      por: por,
    );
    final cheques = r.cheques.length;
    final pendentes = r.pendentes.length;
    return _ir(
      _em('banco'),
      ok: [
        r.novas.isEmpty ? 'Extrato guardado.' : 'Extrato guardado: $novas.',
        if (cheques > 0) '${contar(cheques, 'cheque caiu', 'cheques caíram')}.',
        if (pendentes > 0)
          'Agora diga o que ${pendentes == 1 ? 'foi a que' : 'foram as $pendentes que'} '
              'ninguém lançou.',
      ].join(' '),
    );
  }

  Future<String> _desfazerExtrato(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final em = DateTime.tryParse(form.texto('em') ?? '');
    if (em == null) {
      throw const FormatException('Escolha qual extrato desfazer.');
    }
    await _banco.desfazer(em, por: por);
    _anotar(
      'EXCLUSAO',
      'Extrato do banco trazido em ${formatarData(em)} desfeito',
      tabela: 'banco_lancamento',
      por: por,
    );
    return _ir(
      _em('banco'),
      ok: 'Extrato desfeito. Os gastos lançados continuam.',
    );
  }

  static int _idSaida(Map<String, List<String>> form) =>
      form.id('id_saida', 'a saída do banco');

  Future<String> _explicarSaida(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final saida = await _banco.explicar(
      _idSaida(form),
      form.texto('explicacao') ?? '',
      por: por,
    );
    _anotar(
      'ALTERACAO',
      'Saída do banco de ${reais(saida.valor)} não é gasto: '
          '${saida.explicacao}',
      tabela: 'banco_lancamento',
      id: saida.id,
      por: por,
    );
    return _ir(
      _em('banco'),
      ok: '${reais(saida.valor)}: ${saida.explicacao}. Não conta como gasto.',
    );
  }

  Future<String> _voltarSaida(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final saida = await _banco.tirarExplicacao(_idSaida(form), por: por);
    _anotar(
      'ALTERACAO',
      'Saída do banco de ${reais(saida.valor)} voltou para resolver',
      tabela: 'banco_lancamento',
      id: saida.id,
      por: por,
    );
    return _ir(
      _em('banco', mais: {'saida': '${saida.id}'}),
      ok: 'Agora diga o que foi este gasto.',
    );
  }

  Future<String> _ligarSaida(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final s = await _banco.ligar(_idSaida(form), {
      for (final p in form['pagamentos'] ?? const []) ?int.tryParse(p),
    }, por: por);
    _anotarSaidaResolvida(s, por: por);
    return _depoisDaSaida(s);
  }

  void _anotarSaidaResolvida(SituacaoDaSaida s, {required String por}) =>
      _anotar(
        'ALTERACAO',
        'Saída do banco de ${reais(s.saida.valor)} é de '
            '${_tiposDe(s.pagamentos)}',
        tabela: 'banco_lancamento',
        id: s.saida.id,
        por: por,
      );

  static String _tiposDe(List<Pagamento> pagamentos) =>
      {for (final p in pagamentos) p.conta}.join(', ');

  static String _depoisDaSaida(SituacaoDaSaida s) => s.pendente
      ? _ir(
          _em('banco', mais: {'saida': '${s.saida.id}'}),
          ok: 'Salvo. Ainda falta dizer o que foram ${reais(s.falta)}.',
        )
      : _ir(
          _em('banco'),
          ok:
              'Resolvido: ${reais(s.saida.valor)}, '
              '${_tiposDe(s.pagamentos)}.',
        );

  /// A saída do banco pagou uma conta que já estava lançada.
  Future<String> _pagarComSaida(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final id = _idSaida(form);
    final saida = saidaPorResolver(await _despesas.carregar(), id);
    final forma = formaPeloTexto(saida.saida.historico);
    if (forma == FormaPagamento.cheque && saida.saida.documento.isEmpty) {
      throw const FormatException(
        'O banco não disse o número do cheque. Abra a conta, diga como pagou '
        'com o número que está no canhoto e volte aqui.',
      );
    }
    final salvo = await _despesas.pagarGasto(
      form.id('id_gasto', 'a conta'),
      NovoPagamento(
        forma: forma,
        valor: saida.falta,
        data: saida.saida.data,
        numeroCheque: forma == FormaPagamento.cheque
            ? saida.saida.documento
            : '',
        idSaida: id,
      ),
      por: por,
      confirmado: true,
    );
    _anotarPagamento('LANCAMENTO', 'Pago pelo extrato', salvo, por: por);
    return _depoisDaSaida(saidaComId(await _despesas.carregar(), id));
  }

  Future<String> _desligar(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final p = await _banco.desligar(
      form.id('id_pagamento', 'o pagamento'),
      por: por,
    );
    _anotar(
      'ALTERACAO',
      'Pagamento de ${p.conta} (${reais(p.valor)}) desligado do extrato',
      tabela: 'pagamento_despesa',
      id: p.id,
      por: por,
    );
    return _ir(
      _volta(form, senao: 'banco'),
      ok: 'Desfeito. A saída do banco voltou para resolver.',
    );
  }

  // ------------------------------------------------------ tipos e fixos

  Future<String> _criarTipo(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final tipo = await _despesas.cadastrarConta(
      nome: form.texto('nome') ?? '',
      tipo: TipoConta.variavel,
      observacao: form.texto('observacao') ?? '',
      por: por,
    );
    _anotar(
      'CADASTRO',
      'Tipo de gasto criado: ${tipo.nome}',
      tabela: 'conta_despesa',
      id: tipo.id,
      por: por,
    );
    return _ir(_em('tipos'), ok: 'Tipo criado: ${tipo.nome}.');
  }

  Future<String> _trocarUso(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final tipo = await _despesas.alternarEmUsoConta(
      nome: form.texto('nome') ?? '',
      emUso: form.marcado('em_uso'),
      por: por,
    );
    final oQue = tipo.emUso
        ? '${tipo.nome} voltou a ser usado'
        : '${tipo.nome} saiu de uso';
    _anotar('ALTERACAO', oQue, tabela: 'conta_despesa', id: tipo.id, por: por);
    return _ir(
      _em('tipos'),
      ok: tipo.emUso
          ? '$oQue.'
          : '$oQue. Os gastos já lançados com ele continuam.',
    );
  }

  Future<String> _definirFixo(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final tipo = _tipoEscrito(form);
    final nome =
        tipo.nome ?? (throw const FormatException('Escolha o tipo de gasto.'));
    final dia = form.texto('dia');
    final valor = _valor(form, 'valor', 'quanto é por mês');
    await _fixos.definir(
      conta: nome,
      contaNova: tipo.criar,
      valor: valor,
      aPartirDe:
          _mes(form, 'a_partir_de') ?? Competencia.de(_despesas.gravador.hoje),
      diaVencimento: dia == null
          ? null
          : int.tryParse(dia) ??
                (throw const FormatException(
                  'O dia do vencimento é um número de 1 a 31.',
                )),
      variacao:
          form.numero('variacao', 'em quanto pode variar', exemplo: '50,00') ??
          0,
      por: por,
      visto: _visto(form),
    );
    _anotar(
      'CADASTRO',
      'Gasto fixo: $nome, ${reais(valor)} por mês',
      tabela: 'conta_fixa_valor',
      por: por,
    );
    return _ir(
      _em('tipos'),
      ok:
          '$nome: ${reais(valor)} todo mês. O sistema avisa quando vier '
          'diferente.',
    );
  }

  static String _contaDoFixo(Map<String, List<String>> form) =>
      form.texto('conta') ??
      (throw const FormatException('Escolha o gasto fixo.'));

  static Competencia _mesDoFixo(Map<String, List<String>> form) =>
      _mes(form, 'mes') ?? (throw const FormatException('Escolha o mês.'));

  void _anotarFixo(String resumo, {required String por}) =>
      _anotar('ALTERACAO', resumo, tabela: 'conta_fixa_valor', por: por);

  Future<String> _encerrarFixo(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final conta = _contaDoFixo(form);
    final mes = _mesDoFixo(form);
    await _fixos.encerrar(
      conta: conta,
      aPartirDe: mes,
      por: por,
      visto: _visto(form),
    );
    final oQue = '$conta não vem mais todo mês desde ${mes.porExtenso}';
    _anotarFixo(oQue, por: por);
    return _ir(_volta(form, senao: 'tipos'), ok: '$oQue.');
  }

  Future<String> _fixoMudou(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final conta = _contaDoFixo(form);
    final mes = _mesDoFixo(form);
    await _fixos.mudouDeVez(
      conta: conta,
      mes: mes,
      por: por,
      visto: _visto(form),
    );
    final oQue = 'O valor de $conta mudou desde ${mes.porExtenso}';
    _anotarFixo(oQue, por: por);
    return _ir(_volta(form, senao: 'resolver'), ok: '$oQue.');
  }

  Future<String> _fixoSoEsteMes(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final conta = _contaDoFixo(form);
    final mes = _mesDoFixo(form);
    final explicacao = form.texto('explicacao') ?? '';
    await _fixos.foiSoNesteMes(
      conta: conta,
      mes: mes,
      explicacao: explicacao,
      por: por,
      visto: _visto(form),
    );
    _anotarFixo('$conta de ${mes.porExtenso}: $explicacao', por: por);
    return _ir(
      _volta(form, senao: 'resolver'),
      ok: 'Explicação de $conta salva. Ela aparece no extrato.',
    );
  }

  // ----------------------------------------------------------- planilha

  Future<String> _previaDaPlanilha(List<ArquivoEnviado> arquivos) async {
    final previa = await _despesas.prepararImportacaoCsv([
      for (final a in lerArquivosCsv(arquivos))
        (nome: a.nome, conteudo: a.conteudo),
    ]);
    return _ir(
      _em('tipos', mais: {'previa': _envios.planilhas.guardar(previa)}),
    );
  }

  Future<String> _trazerPlanilha(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final previa = _envios.planilhas.tirar(form.texto('previa'));
    if (previa == null) {
      throw const FormatException(
        'Passou muito tempo desde que você escolheu os arquivos. Escolha de '
        'novo.',
      );
    }
    final r = await _despesas.confirmarImportacaoCsv(previa, por: por);
    await _tirarRecibosSoltos();
    _anotar(
      'IMPORTACAO',
      'Planilha de despesas trazida: ${r.contas} contas, ${r.contasDoMes} '
          'contas do mês, ${r.pagamentos} pagamentos',
      tabela: 'despesas_csv',
      por: por,
    );
    return _ir(
      _em('tipos'),
      ok: [
        'Planilha trazida.',
        if (r.problemas > 0)
          'Veja ${contar(r.problemas, 'ponto', 'pontos')} para conferir em '
              'Para resolver.',
      ].join(' '),
    );
  }
}
