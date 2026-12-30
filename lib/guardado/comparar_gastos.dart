/// Comparação e envio dos gastos guardados no computador, sem HTML nem HTTP.
library;

import 'package:caderno_fazenda/despesas/leitor_extrato.dart'
    show centavosInteiros;
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Por que um gasto local precisa de conferência manual e não vai sozinho.
enum MotivoConflitoGasto {
  pagamentoDiferente,
  pessoaInexistente,
  tipoDeContaDiferente,
}

/// Um gasto guardado no computador, com os pagamentos ligados a ele.
class GastoLocal {
  /// Chave estável para identificar uma ocorrência quando está em dúvida.
  final String chave;
  final ContaDoMes gasto;
  final List<Pagamento> pagamentos;

  const GastoLocal({
    required this.chave,
    required this.gasto,
    this.pagamentos = const [],
  });
}

/// Um gasto que precisa de conferência manual ("Confira à mão").
class ConflitoGasto {
  final MotivoConflitoGasto motivo;
  final GastoLocal local;
  final ContaDoMes? noSistema;
  final List<Pagamento> pagamentosNoSistema;
  final TipoConta? tipoLocal;
  final TipoConta? tipoSistema;

  const ConflitoGasto({
    required this.motivo,
    required this.local,
    this.noSistema,
    this.pagamentosNoSistema = const [],
    this.tipoLocal,
    this.tipoSistema,
  });
}

/// Resultado da comparação entre os gastos do computador e os do sistema.
class ComparacaoGastos {
  final List<GastoLocal> novos;
  final int jaNoSistema;

  /// Gastos iguais a algo que já está no sistema, ou que só mudam no dia ou na
  /// observação: só vão se a pessoa marcar cada um.
  final List<GastoLocal> duvidas;

  /// Gastos que nunca vão sozinhos (pagamento diferente, pessoa que não está
  /// na equipe, ou tipo de conta com categoria diferente).
  final List<ConflitoGasto> conflitos;

  const ComparacaoGastos({
    this.novos = const [],
    this.jaNoSistema = 0,
    this.duvidas = const [],
    this.conflitos = const [],
  });

  bool get vazio =>
      novos.isEmpty && jaNoSistema == 0 && duvidas.isEmpty && conflitos.isEmpty;
}

/// Conteúdo que identifica o gasto sem usar os números internos (`id`, `numero`).
String chaveConteudoGasto(ContaDoMes g) {
  final pessoas = [
    for (final p in g.pessoas) '${p.idPessoa}:${centavosInteiros(p.valor)}',
  ]..sort();
  return [
    normalizar(g.conta),
    g.mes.iso,
    g.data == null ? '' : dataIso(g.data!),
    normalizar(g.descricao),
    normalizar(g.observacao),
    pessoas.join(','),
    '${centavosInteiros(g.valor)}',
  ].join('\u0001');
}

/// O que faz dois gastos parecerem o mesmo: conta, mês, descrição, pessoas e
/// valor. Quem lança de novo no site costuma mudar o dia ou a observação.
String chaveGastoParecido(ContaDoMes g) {
  final pessoas = [
    for (final p in g.pessoas) '${p.idPessoa}:${centavosInteiros(p.valor)}',
  ]..sort();
  return [
    normalizar(g.conta),
    g.mes.iso,
    normalizar(g.descricao),
    pessoas.join(','),
    '${centavosInteiros(g.valor)}',
  ].join('\u0001');
}

/// Assinatura de um pagamento individual, sem `id` nem ligação interna.
String assinaturaPagamento(Pagamento p) => [
  p.forma.name,
  '${centavosInteiros(p.valor)}',
  p.data == null ? '' : dataIso(p.data!),
  p.eCheque ? p.numeroCheque.trim() : '',
  p.eCheque ? normalizar(p.chequeBanco) : '',
  p.eCheque && p.bomPara != null ? dataIso(p.bomPara!) : '',
  normalizar(p.quemRecebeu),
  p.eCheque && p.dataDesconto != null ? dataIso(p.dataDesconto!) : '',
].join('\u0001');

/// Assinatura ordenada de todos os pagamentos de um gasto.
String assinaturaPagamentos(Iterable<Pagamento> pagamentos) {
  final lista = [for (final p in pagamentos) assinaturaPagamento(p)]..sort();
  return lista.join('\u0002');
}

/// Compara os gastos [locais] com os gastos que já estão no [sistema].
///
/// Quando [pessoasValidas] é informado, qualquer gasto ainda não existente no
/// sistema que referencie um `id_pessoa_equipe` inexistente vai para
/// [ComparacaoGastos.conflitos], para não bater na chave estrangeira do MySQL
/// nem descartar silenciosamente o vínculo.
ComparacaoGastos compararGastos({
  required DadosDespesas locais,
  required DadosDespesas sistema,
  Set<int>? pessoasValidas,
}) {
  final indiceLocal = locais.indice;
  final indiceSistema = sistema.indice;

  final gruposLocais =
      <String, List<({ContaDoMes gasto, List<Pagamento> pags, String ass})>>{};
  for (final g in locais.contasDoMes) {
    final pags = _pagamentosOrdenados(indiceLocal.pagamentosDe(g));
    final chave = chaveConteudoGasto(g);
    (gruposLocais[chave] ??= []).add((
      gasto: g,
      pags: pags,
      ass: assinaturaPagamentos(pags),
    ));
  }

  final gruposSistema =
      <String, List<({ContaDoMes gasto, List<Pagamento> pags, String ass})>>{};
  for (final g in sistema.contasDoMes) {
    final pags = _pagamentosOrdenados(indiceSistema.pagamentosDe(g));
    final chave = chaveConteudoGasto(g);
    (gruposSistema[chave] ??= []).add((
      gasto: g,
      pags: pags,
      ass: assinaturaPagamentos(pags),
    ));
  }

  final novos = <GastoLocal>[];
  final duvidas = <GastoLocal>[];
  final conflitos = <ConflitoGasto>[];
  var jaNoSistema = 0;

  // Gastos do sistema que não são par de nenhum gasto idêntico daqui.
  final parecidosNoSistema = {
    for (final MapEntry(:key, :value) in gruposSistema.entries)
      if (value.length > (gruposLocais[key]?.length ?? 0))
        chaveGastoParecido(value.first.gasto),
  };

  final chavesOrdenadas = gruposLocais.keys.toList()..sort();
  for (final chave in chavesOrdenadas) {
    final listaLocal = gruposLocais[chave]!..sort(_compararItem);
    final ocorrenciasPorAssinatura = <String, int>{};
    final embrulhados = [
      for (final item in listaLocal)
        (
          item: item,
          local: GastoLocal(
            chave: retrato([
              chave,
              item.ass,
              ocorrenciasPorAssinatura.update(
                item.ass,
                (v) => v + 1,
                ifAbsent: () => 0,
              ),
            ]),
            gasto: item.gasto,
            pagamentos: item.pags,
          ),
        ),
    ];

    final listaSistema = gruposSistema[chave];
    if (listaSistema == null || listaSistema.isEmpty) {
      for (final e in embrulhados) {
        final bloqueio = _bloqueioEstrutural(
          e.local,
          locais: locais,
          sistema: sistema,
          pessoasValidas: pessoasValidas,
        );
        if (bloqueio != null) {
          conflitos.add(bloqueio);
        } else if (parecidosNoSistema.contains(
          chaveGastoParecido(e.local.gasto),
        )) {
          duvidas.add(e.local);
        } else {
          novos.add(e.local);
        }
      }
      continue;
    }

    final sistemaOrdenado = List.of(listaSistema)..sort(_compararItem);
    final usadosSistema = <int>{};
    final locaisRestantes =
        <
          ({
            ({ContaDoMes gasto, List<Pagamento> pags, String ass}) item,
            GastoLocal local,
          })
        >[];

    // Primeiro casa quem tem pagamentos idênticos: já está no sistema.
    for (final e in embrulhados) {
      final idxMatch = _acharMesmaAssinatura(
        sistemaOrdenado,
        usadosSistema,
        e.item.ass,
      );
      if (idxMatch != null) {
        usadosSistema.add(idxMatch);
        jaNoSistema++;
      } else {
        locaisRestantes.add(e);
      }
    }

    final sistemaRestante = [
      for (var i = 0; i < sistemaOrdenado.length; i++)
        if (!usadosSistema.contains(i)) sistemaOrdenado[i],
    ];

    // Depois emparelha o que sobrou com mesmo conteúdo e pagamento diferente.
    final pares = locaisRestantes.length < sistemaRestante.length
        ? locaisRestantes.length
        : sistemaRestante.length;
    for (var i = 0; i < pares; i++) {
      conflitos.add(
        ConflitoGasto(
          motivo: MotivoConflitoGasto.pagamentoDiferente,
          local: locaisRestantes[i].local,
          noSistema: sistemaRestante[i].gasto,
          pagamentosNoSistema: sistemaRestante[i].pags,
        ),
      );
    }

    // Por fim, o que sobrou além do que existe no sistema fica em dúvida.
    for (var i = pares; i < locaisRestantes.length; i++) {
      final local = locaisRestantes[i].local;
      final bloqueio = _bloqueioEstrutural(
        local,
        locais: locais,
        sistema: sistema,
        pessoasValidas: pessoasValidas,
      );
      if (bloqueio != null) {
        conflitos.add(bloqueio);
      } else {
        duvidas.add(local);
      }
    }
  }

  return ComparacaoGastos(
    novos: novos,
    jaNoSistema: jaNoSistema,
    duvidas: duvidas,
    conflitos: conflitos,
  );
}

ConflitoGasto? _bloqueioEstrutural(
  GastoLocal local, {
  required DadosDespesas locais,
  required DadosDespesas sistema,
  required Set<int>? pessoasValidas,
}) {
  if (pessoasValidas != null &&
      local.gasto.pessoas.any((p) => !pessoasValidas.contains(p.idPessoa))) {
    return ConflitoGasto(
      motivo: MotivoConflitoGasto.pessoaInexistente,
      local: local,
    );
  }
  final contaSistema = sistema.conta(local.gasto.conta);
  final contaLocal = locais.conta(local.gasto.conta);
  if (contaSistema != null &&
      contaLocal != null &&
      contaSistema.tipo != contaLocal.tipo) {
    return ConflitoGasto(
      motivo: MotivoConflitoGasto.tipoDeContaDiferente,
      local: local,
      tipoLocal: contaLocal.tipo,
      tipoSistema: contaSistema.tipo,
    );
  }
  return null;
}

int? _acharMesmaAssinatura(
  List<({ContaDoMes gasto, List<Pagamento> pags, String ass})> sistema,
  Set<int> usados,
  String assinatura,
) {
  for (var i = 0; i < sistema.length; i++) {
    if (!usados.contains(i) && sistema[i].ass == assinatura) {
      return i;
    }
  }
  return null;
}

List<Pagamento> _pagamentosOrdenados(List<Pagamento> pags) => List.of(pags)
  ..sort((a, b) => assinaturaPagamento(a).compareTo(assinaturaPagamento(b)));

int _compararItem(
  ({ContaDoMes gasto, List<Pagamento> pags, String ass}) a,
  ({ContaDoMes gasto, List<Pagamento> pags, String ass}) b,
) {
  final porAss = a.ass.compareTo(b.ass);
  if (porAss != 0) {
    return porAss;
  }
  final dataA = a.gasto.data == null ? '' : dataIso(a.gasto.data!);
  final dataB = b.gasto.data == null ? '' : dataIso(b.gasto.data!);
  final porData = dataA.compareTo(dataB);
  if (porData != 0) {
    return porData;
  }
  final vencA = a.gasto.vencimento == null ? '' : dataIso(a.gasto.vencimento!);
  final vencB = b.gasto.vencimento == null ? '' : dataIso(b.gasto.vencimento!);
  final porVenc = vencA.compareTo(vencB);
  if (porVenc != 0) {
    return porVenc;
  }
  return (a.gasto.id ?? 0).compareTo(b.gasto.id ?? 0);
}

/// Coloca os [selecionados] dentro de [destino] (mutável), trocando ids locais,
/// reaproveitando ou criando tipos de gasto, recalculando `numero` e copiando
/// saídas do banco referenciadas quando ainda não existirem no sistema.
void aplicarGastosSelecionados({
  required DadosDespesas destino,
  required DadosDespesas locais,
  required List<GastoLocal> selecionados,
}) {
  final saidasLocais = {for (final s in locais.saidasDoBanco) s.chave: s};
  final saidasDestino = {for (final s in destino.saidasDoBanco) s.chave};

  for (final item in selecionados) {
    final original = item.gasto;
    final existente = destino.conta(original.conta);
    final String nomeConta;
    if (existente != null) {
      nomeConta = existente.nome;
    } else {
      final localConta = locais.conta(original.conta);
      final nova = ContaDespesa(
        nome: localConta?.nome ?? original.conta,
        tipo: localConta?.tipo ?? TipoConta.variavel,
        emUso: localConta?.emUso ?? true,
        observacao: localConta?.observacao ?? '',
      );
      destino.contas.add(nova);
      nomeConta = nova.nome;
    }

    final novoNumero = destino.proximoNumero(nomeConta, original.mes);
    // Só preservamos a marcação de planilha: um id_origem local (ex.:
    // colheita 5) poderia colidir ou apontar para outro registro no sistema.
    final origemOriginal = original.origem;
    final origem = origemOriginal != null && origemOriginal.daPlanilha
        ? origemOriginal
        : null;

    destino.contasDoMes.add(
      ContaDoMes(
        conta: nomeConta,
        mes: original.mes,
        numero: novoNumero,
        valor: original.valor,
        vencimento: original.vencimento,
        observacao: original.observacao,
        descricao: original.descricao,
        data: original.data,
        pessoas: List.of(original.pessoas),
        naoIdentificado: original.naoIdentificado,
        explicacao: original.explicacao,
        explicadoPor: original.explicadoPor,
        explicadoEm: original.explicadoEm,
        origem: origem,
        lancadoPor: original.lancadoPor,
        lancadoEm: original.lancadoEm,
      ),
    );

    for (final p in item.pagamentos) {
      String? chaveSaida = p.saidaDoBanco;
      if (chaveSaida != null && !saidasDestino.contains(chaveSaida)) {
        final saidaLocal = saidasLocais[chaveSaida];
        if (saidaLocal != null) {
          destino.saidasDoBanco.add(
            SaidaDoBanco(
              contaBanco: saidaLocal.contaBanco,
              data: saidaLocal.data,
              valor: saidaLocal.valor,
              historico: saidaLocal.historico,
              documento: saidaLocal.documento,
              chave: saidaLocal.chave,
              explicacao: saidaLocal.explicacao,
              explicadoPor: saidaLocal.explicadoPor,
              explicadoEm: saidaLocal.explicadoEm,
              importadoPor: saidaLocal.importadoPor,
              importadoEm: saidaLocal.importadoEm,
            ),
          );
          saidasDestino.add(chaveSaida);
        } else {
          // Sem a saída correspondente, desvincula para não falhar a integridade.
          chaveSaida = null;
        }
      }
      destino.pagamentos.add(
        Pagamento(
          conta: nomeConta,
          mesDaConta: original.mes,
          numeroDaConta: novoNumero,
          forma: p.forma,
          valor: p.valor,
          data: p.data,
          numeroCheque: p.numeroCheque,
          chequeBanco: p.chequeBanco,
          bomPara: p.bomPara,
          quemRecebeu: p.quemRecebeu,
          dataDesconto: p.dataDesconto,
          observacao: p.observacao,
          saidaDoBanco: chaveSaida,
        ),
      );
    }
  }
}
