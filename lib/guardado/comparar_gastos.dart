/// Comparação e envio dos gastos guardados no computador, sem HTML nem HTTP.
library;

import 'package:caderno_fazenda/despesas/leitor_extrato.dart'
    show centavosInteiros;
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Um gasto com os pagamentos dele, do computador ou do sistema.
class GastoComPagamentos {
  /// Diz qual é o gasto entre a tela e o envio. Dois iguais têm chaves
  /// diferentes.
  final String chave;
  final ContaDoMes gasto;
  final List<Pagamento> pagamentos;

  const GastoComPagamentos(this.gasto, this.pagamentos, {required this.chave});
}

/// Um gasto do computador que não vai sem alguém olhar.
class GastoAConferir {
  final GastoComPagamentos local;

  /// O do sistema que é igual ou parecido.
  final GastoComPagamentos? noSistema;

  const GastoAConferir(this.local, [this.noSistema]);

  String get chave => local.chave;
}

/// O que há nos gastos do computador em relação aos do sistema.
class ComparacaoGastos {
  final List<GastoComPagamentos> novos;
  final int jaNoSistema;

  /// Parecem um gasto que já está no sistema: só vão se a pessoa marcar.
  final List<GastoAConferir> duvidas;

  /// Nunca vão por aqui: estão no sistema com outro pagamento, ou falam de
  /// pessoas da equipe. O arquivo guarda só o número da pessoa, que no sistema
  /// pode ser de outra.
  final List<GastoAConferir> conflitos;

  const ComparacaoGastos({
    this.novos = const [],
    this.jaNoSistema = 0,
    this.duvidas = const [],
    this.conflitos = const [],
  });
}

/// O que identifica um gasto. Os números internos (`id`, `numero`) mudam de um
/// lugar para o outro, e as pessoas são escolhidas só no sistema.
String _conteudo(ContaDoMes g) => [
  normalizar(g.conta),
  g.mes.iso,
  g.data == null ? '' : dataIso(g.data!),
  normalizar(g.descricao),
  normalizar(g.observacao),
  '${centavosInteiros(g.valor)}',
].join('\u0001');

/// O que faz dois gastos parecerem o mesmo: o tipo, o mês e o valor. Quem lança
/// de novo no site costuma mudar o dia ou o texto. Conta fixa é uma por mês,
/// então nela nem o valor conta.
String _parecido(ContaDoMes g, DadosDespesas sistema) => [
  normalizar(g.conta),
  g.mes.iso,
  if (sistema.conta(g.conta)?.tipo != TipoConta.fixa)
    '${centavosInteiros(g.valor)}',
].join('\u0001');

/// Todos os pagamentos de um gasto num texto só, sem os números internos.
String _pagamento(Iterable<Pagamento> pagamentos) => ([
  for (final p in pagamentos)
    [
      p.forma.name,
      '${centavosInteiros(p.valor)}',
      p.data == null ? '' : dataIso(p.data!),
      normalizar(p.quemRecebeu),
      if (p.eCheque) ...[
        p.numeroCheque.trim(),
        normalizar(p.chequeBanco),
        p.bomPara == null ? '' : dataIso(p.bomPara!),
        p.dataDesconto == null ? '' : dataIso(p.dataDesconto!),
      ],
    ].join('\u0001'),
]..sort()).join('\u0002');

/// Os gastos com os pagamentos, juntos pelo conteúdo.
Map<String, List<GastoComPagamentos>> _porConteudo(DadosDespesas dados) {
  final indice = dados.indice;
  final grupos = <String, List<GastoComPagamentos>>{};
  for (final gasto in dados.contasDoMes) {
    final conteudo = _conteudo(gasto);
    final grupo = grupos[conteudo] ??= [];
    grupo.add(
      GastoComPagamentos(
        gasto,
        indice.pagamentosDe(gasto),
        chave: retrato([conteudo, grupo.length]),
      ),
    );
  }
  return grupos;
}

/// Compara os gastos [locais] com os que já estão no [sistema].
ComparacaoGastos compararGastos({
  required DadosDespesas locais,
  required DadosDespesas sistema,
}) {
  final livres = _porConteudo(sistema);
  final iguais = {
    for (final MapEntry(key: conteudo, value: grupo) in livres.entries)
      conteudo: grupo.first,
  };
  final sobraram = <(String, GastoComPagamentos)>[];
  var jaNoSistema = 0;
  for (final MapEntry(key: conteudo, value: grupo) in _porConteudo(
    locais,
  ).entries) {
    final doSistema = livres[conteudo] ?? const [];
    for (final local in grupo) {
      final igual = doSistema.indexWhere(
        (s) => _pagamento(s.pagamentos) == _pagamento(local.pagamentos),
      );
      if (igual < 0) {
        sobraram.add((conteudo, local));
      } else {
        // Cada gasto do sistema vale por um só daqui.
        doSistema.removeAt(igual);
        jaNoSistema++;
      }
    }
  }

  final parecidos = {
    for (final s in livres.values.expand((grupo) => grupo))
      _parecido(s.gasto, sistema): s,
  };
  final novos = <GastoComPagamentos>[];
  final duvidas = <GastoAConferir>[];
  final conflitos = <GastoAConferir>[];
  for (final (conteudo, local) in sobraram) {
    final doSistema = livres[conteudo] ?? const [];
    final outro =
        iguais[conteudo] ?? parecidos[_parecido(local.gasto, sistema)];
    if (doSistema.isNotEmpty) {
      conflitos.add(GastoAConferir(local, doSistema.removeAt(0)));
    } else if (local.gasto.pessoas.isNotEmpty) {
      conflitos.add(GastoAConferir(local));
    } else if (outro != null) {
      duvidas.add(GastoAConferir(local, outro));
    } else {
      novos.add(local);
    }
  }
  return ComparacaoGastos(
    novos: novos,
    jaNoSistema: jaNoSistema,
    duvidas: duvidas,
    conflitos: conflitos,
  );
}

/// Põe os [escolhidos] em [destino], com números novos e no tipo de gasto que
/// o sistema já tem (ou num novo, igual ao do computador). [por] e [quando]
/// ficam como quem lançou o que ainda não dizia.
void porGastosNoSistema({
  required DadosDespesas destino,
  required DadosDespesas locais,
  required List<GastoComPagamentos> escolhidos,
  required String por,
  required DateTime quando,
}) {
  for (final GastoComPagamentos(:gasto, :pagamentos) in escolhidos) {
    var tipo = destino.conta(gasto.conta);
    if (tipo == null) {
      final daqui = locais.conta(gasto.conta);
      tipo = ContaDespesa(
        nome: daqui?.nome ?? gasto.conta,
        tipo: daqui?.tipo ?? TipoConta.variavel,
        emUso: daqui?.emUso ?? true,
        observacao: daqui?.observacao ?? '',
      );
      destino.contas.add(tipo);
    }
    final numero = destino.proximoNumero(tipo.nome, gasto.mes);
    destino.contasDoMes.add(
      ContaDoMes(
        conta: tipo.nome,
        mes: gasto.mes,
        numero: numero,
        valor: gasto.valor,
        vencimento: gasto.vencimento,
        observacao: gasto.observacao,
        descricao: gasto.descricao,
        data: gasto.data,
        naoIdentificado: gasto.naoIdentificado,
        explicacao: gasto.explicacao,
        explicadoPor: gasto.explicadoPor,
        explicadoEm: gasto.explicadoEm,
        // As outras origens são números de registros que só existem aqui.
        origem: gasto.origem?.daPlanilha ?? false ? gasto.origem : null,
        lancadoPor: gasto.lancadoPor.isEmpty ? por : gasto.lancadoPor,
        lancadoEm: gasto.lancadoEm ?? quando,
      ),
    );
    for (final p in pagamentos) {
      destino.pagamentos.add(
        Pagamento(
          conta: tipo.nome,
          mesDaConta: gasto.mes,
          numeroDaConta: numero,
          forma: p.forma,
          valor: p.valor,
          data: p.data,
          numeroCheque: p.numeroCheque,
          chequeBanco: p.chequeBanco,
          bomPara: p.bomPara,
          quemRecebeu: p.quemRecebeu,
          dataDesconto: p.dataDesconto,
          observacao: p.observacao,
        ),
      );
    }
  }
}
