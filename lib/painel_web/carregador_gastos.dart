import 'package:caderno_fazenda/despesas/banco_service.dart';
import 'package:caderno_fazenda/despesas/conferencia_banco.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/gastos_fixos.dart';
import 'package:caderno_fazenda/despesas/gastos_por_pessoa.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/pendencias.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/despesas/saldo_livre.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/banco_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/campos_do_gasto.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/cheques_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/extrato_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/filtro_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/funcionarios_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/lancar_gasto.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/para_resolver.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tipos_e_fixos.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/um_gasto.dart';

/// Quantos lançamentos aparecem ao lado de Lançar gasto.
const _ultimosNaTela = 8;

/// Busca no banco o que a parte aberta da tela **Gastos** mostra.
class CarregadorGastos {
  final DespesasService _despesas;
  final RecibosRepository _recibos;
  final EnviosEmEspera _envios;

  const CarregadorGastos(this._despesas, this._recibos, this._envios);

  /// A parte pedida no endereço ([q]), ou Lançar. [equipe] são todas as
  /// pessoas, também as que já saíram.
  Future<TelaGastos> carregar(
    Map<String, String> q, {
    required List<PessoaEquipe> equipe,
    required int pagina,
  }) async {
    final dados = await _despesas.carregar();
    final hoje = _despesas.gravador.hoje;
    final pendencias = pendenciasDosGastos(dados, hoje);
    final aberta = _Aberta(dados, hoje, q, _emOrdem(equipe));
    return TelaGastos(switch (q['ver']) {
      'resolver' => ParaResolver(hoje: hoje, pendencias: pendencias),
      'extrato' =>
        _anoDoEndereco(q['ano']) == null
            ? await _extrato(aberta, pagina)
            : _comparativo(dados, _anoDoEndereco(q['ano'])!),
      'cheques' => _cheques(aberta),
      'banco' => await _banco(aberta),
      'funcionarios' => _funcionarios(aberta),
      'tipos' => _tipos(aberta),
      'gasto' => await _umGasto(aberta),
      _ => _lancar(aberta),
    }, paraResolver: pendencias.total);
  }

  /// O que espera a secretária, para o aviso do Início.
  Future<PendenciasDosGastos> paraResolver() async =>
      pendenciasDosGastos(await _despesas.carregar(), _despesas.gravador.hoje);

  static List<PessoaEquipe> _emOrdem(List<PessoaEquipe> pessoas) =>
      [...pessoas]
        ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));

  static int? _anoDoEndereco(String? texto) {
    final ano = int.tryParse(texto ?? '');
    return ano == null || !anoPossivel(ano) ? null : ano;
  }

  // ------------------------------------------------------------- lançar

  LancarGasto _lancar(_Aberta a) {
    final q = a.q;
    final saida = a.saida;
    final conta = a.dados.conta(q['conta'] ?? '')?.nome;
    final mes = Competencia.ler(q['mes'] ?? '');
    final fotos = _envios.fotos.ver(q['fotos']);
    final volta = q['volta'];
    return LancarGasto(
      hoje: a.hoje,
      opcoes: a.opcoes(),
      ultimos:
          ([
                for (final g in a.dados.contasDoMes)
                  if (g.origem == null && g.lancadoEm != null) g,
              ]..sort((x, y) {
                final porHora = y.lancadoEm!.compareTo(x.lancadoEm!);
                return porHora != 0 ? porHora : y.id!.compareTo(x.id!);
              }))
              .take(_ultimosNaTela)
              .toList(),
      saida: saida,
      parecido: saida == null
          ? null
          : sugestoesPara(a.dados, saida, a.hoje).parecido,
      fixo: conta == null || mes == null
          ? null
          : a.fixos
                .doMes(mes)
                .where((f) => f.conta == conta && f.vezes == 0)
                .firstOrNull,
      conta: conta,
      mes: mes,
      volta: ParteDosGastos.abas.any((p) => p.codigo == volta) ? volta : null,
      tokenDasFotos: fotos == null ? null : q['fotos'],
      fotos: [for (final f in fotos ?? const <NovoRecibo>[]) f.nome],
      pedirConferencia: q['conferir'] == '1',
    );
  }

  // ------------------------------------------------------------ extrato

  Future<ExtratoNaTela> _extrato(_Aberta a, int pagina) async {
    final comRecibo = await _recibos.gastosComRecibo();
    return ExtratoNaTela(
      hoje: a.hoje,
      extrato: montarExtrato(
        a.dados,
        lerFiltroGastos(a.q, hoje: a.hoje),
        hoje: a.hoje,
        comRecibo: comRecibo,
      ),
      tipos: a.tipos,
      pessoas: a.comGasto,
      comRecibo: comRecibo,
      pagina: pagina,
    );
  }

  static ComparativoNaTela _comparativo(DadosDespesas dados, int ano) {
    final anos = {
      ano,
      for (final p in dados.pagamentos) ?p.saiuDoBanco?.year,
    }.toList()..sort((a, b) => b.compareTo(a));
    return ComparativoNaTela(
      comparativo: comparativoDoAno(dados, ano),
      anos: anos,
    );
  }

  // ----------------------------------------------------- cheques e banco

  static ChequesDosGastos _cheques(_Aberta a) => ChequesDosGastos(
    hoje: a.hoje,
    indice: a.indice,
    aguardando: chequesAguardando(a.dados, a.hoje),
    caidos: [
      for (final p in a.dados.pagamentos)
        if (p.eCheque && p.dataDesconto != null) p,
    ]..sort((x, y) => y.dataDesconto!.compareTo(x.dataDesconto!)),
    saldo: saldoLivre(a.dados, a.hoje),
    contasDoBanco: a.contasDoBanco,
    conferir: a.q['conferir'],
  );

  Future<ParteDosGastos> _banco(_Aberta a) async {
    final extrato = _envios.extratos.ver(a.q['previa']);
    if (extrato != null) {
      return PreviaDoExtrato(
        indice: a.indice,
        resultado: await BancoService(_despesas.gravador).previa(extrato),
        token: a.q['previa']!,
      );
    }
    final saida = a.saida;
    if (saida != null) {
      return ResolverSaida(
        indice: a.indice,
        situacao: saida,
        sugestoes: sugestoesPara(a.dados, saida, a.hoje),
      );
    }
    final todas = situacaoDasSaidas(a.dados);
    return BancoDosGastos(
      indice: a.indice,
      pendentes: [
        for (final s in todas)
          if (s.pendente) s,
      ],
      naoSairam: lancadosQueNaoSairam(a.dados),
      naoSaoGasto: [
        for (final s in todas.reversed)
          if (s.saida.explicada) s,
      ],
      trazidos: extratosTrazidos(a.dados),
    );
  }

  // ------------------------------------------------ funcionários e tipos

  static FuncionariosDosGastos _funcionarios(_Aberta a) {
    final (:de, :ate) = lerMeses(
      a.q,
      padrao: periodosDaMedia(a.hoje).first.meses,
    );
    final id = int.tryParse(a.q['pessoa_id'] ?? '');
    return FuncionariosDosGastos(
      hoje: a.hoje,
      gastos: gastosPorPessoa(
        a.dados,
        a.equipe,
        de: de,
        ate: ate,
        hoje: a.hoje,
      ),
      pessoas: a.comGasto,
      pessoa: a.equipe.where((p) => p.id == id).firstOrNull,
    );
  }

  ParteDosGastos _tipos(_Aberta a) {
    final previa = _envios.planilhas.ver(a.q['previa']);
    if (previa != null) {
      return PreviaDaPlanilha(previa: previa, token: a.q['previa']!);
    }
    return TiposEFixos(
      opcoes: a.opcoes(),
      fixos: a.fixos.doMes(Competencia.de(a.hoje)),
      foraDeUso: [
        for (final t in a.tipos)
          if (!t.emUso) t,
      ],
      formulario: _formularioDoFixo(a),
    );
  }

  static FixoNaTela _formularioDoFixo(_Aberta a) {
    final mes = Competencia.de(a.hoje);
    final conta = a.dados.conta(a.q['fixo'] ?? '')?.nome;
    if (conta == null) {
      return FixoNaTela(aPartirDe: mes);
    }
    final atual = a.fixos.valorEm(conta, mes);
    return FixoNaTela(
      conta: conta,
      valor: atual?.valor ?? GastosFixos.ultimoValor(a.dados, conta),
      aPartirDe: mes,
      diaVencimento: atual?.diaVencimento,
      variacao: atual?.variacao ?? 0,
      jaEFixo: atual != null,
      visto: retratoDoCombinado(a.dados, conta),
    );
  }

  // --------------------------------------------------------- um gasto só

  Future<ParteDosGastos> _umGasto(_Aberta a) async {
    final id = int.tryParse(a.q['id'] ?? '');
    final gasto = id == null ? null : a.dados.gastoComId(id);
    if (gasto == null) {
      return const GastoQueNaoExiste();
    }
    return UmGasto(
      hoje: a.hoje,
      opcoes: a.opcoes(marcadas: {for (final p in gasto.pessoas) p.idPessoa}),
      situacao: situacaoDaConta(a.dados, gasto, a.hoje),
      pagamentos: a.indice.pagamentosDe(gasto),
      recibos: await _recibos.doGasto(gasto.id!),
      nomes: {for (final p in a.equipe) p.id!: p.nome},
      conferir: a.q['conferir'],
    );
  }
}

/// O que toda parte da tela usa: os dados, o endereço e as listas de escolher.
class _Aberta {
  final DadosDespesas dados;
  final DateTime hoje;
  final Map<String, String> q;
  final List<PessoaEquipe> equipe;

  _Aberta(this.dados, this.hoje, this.q, this.equipe);

  late final IndiceDespesas indice = dados.indice;
  late final GastosFixos fixos = GastosFixos(dados, hoje, indice: indice);

  late final List<ContaDespesa> tipos = dados.contasPorNome;

  /// A equipe de hoje e quem saiu, mas teve algum gasto.
  late final List<PessoaEquipe> comGasto = () {
    final ids = {
      for (final g in dados.contasDoMes)
        for (final p in g.pessoas) p.idPessoa,
    };
    return [
      for (final p in equipe)
        if (p.ativo || ids.contains(p.id)) p,
    ];
  }();

  late final List<String> contasDoBanco = {
    for (final s in dados.saldos) s.contaBanco,
    for (final s in dados.saidasDoBanco) s.contaBanco,
  }.where((c) => c.isNotEmpty).toList()..sort();

  /// A saída do banco do endereço. Null quando ela não existe mais.
  SituacaoDaSaida? get saida {
    final id = int.tryParse(q['saida'] ?? '');
    if (id == null) {
      return null;
    }
    try {
      return saidaComId(dados, id);
    } on DadoInvalidoException {
      return null;
    }
  }

  /// O que os formulários oferecem. [marcadas] entram mesmo se já saíram da
  /// fazenda, para uma correção não tirar ninguém do gasto.
  OpcoesDosGastos opcoes({Set<int> marcadas = const {}}) {
    final mes = Competencia.de(hoje);
    final cheque = dados.pagamentos
        .where((p) => p.chequeBanco.isNotEmpty)
        .fold<Pagamento?>(
          null,
          (ultimo, p) => ultimo == null || p.id! > ultimo.id! ? p : ultimo,
        );
    return OpcoesDosGastos(
      tipos: [
        for (final t in tipos)
          if (t.emUso && !eNaoIdentificado(t.nome)) t,
      ],
      combinados: {for (final f in fixos.doMes(mes)) f.conta: f.fixo.valor},
      pessoas: [
        for (final p in equipe)
          if (p.ativo || marcadas.contains(p.id)) p,
      ],
      bancoDoCheque: cheque?.chequeBanco ?? '',
    );
  }
}
