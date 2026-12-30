/// Quem foi e quem faltou: junta os serviços aprovados, o que o escritório
/// marcou à mão e os atestados.
library;

import 'package:caderno_fazenda/equipe/atestado.dart';
import 'package:caderno_fazenda/equipe/presenca.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';

/// Como ficou o dia de uma pessoa.
enum SituacaoDoDia { foi, atestado, faltou }

/// O que se sabe de um dia de uma pessoa.
class DiaDaPessoa {
  final DateTime dia;

  /// Está em algum serviço aprovado deste dia. Vale mais que qualquer marca.
  final bool servico;

  /// Neste dia colheu e recebe pelos alqueires.
  final bool porAlqueire;
  final Presenca? marca;
  final Atestado? atestado;

  const DiaDaPessoa({
    required this.dia,
    this.servico = false,
    this.porAlqueire = false,
    this.marca,
    this.atestado,
  });

  /// `null` quando ninguém anotou nada. Quem foi, foi, mesmo com atestado; e
  /// a falta com atestado conta como atestado.
  SituacaoDoDia? get situacao => servico || marca == Presenca.foi
      ? SituacaoDoDia.foi
      : atestado != null
      ? SituacaoDoDia.atestado
      : marca == Presenca.faltou
      ? SituacaoDoDia.faltou
      : null;
}

/// Os dias de uma pessoa num período, do primeiro para o último. Dia sem nada
/// anotado não entra.
class DiasDaPessoa {
  final List<DiaDaPessoa> dias;

  const DiasDaPessoa([this.dias = const []]);

  int _quantos(SituacaoDoDia situacao) =>
      dias.where((d) => d.situacao == situacao).length;

  int get foi => _quantos(SituacaoDoDia.foi);

  int get faltou => _quantos(SituacaoDoDia.faltou);

  int get comAtestado => _quantos(SituacaoDoDia.atestado);

  /// Dias já pagos pela colheita: não entram na diária nem no ganho por dia.
  int get porAlqueire => dias.where((d) => d.porAlqueire).length;

  /// Dias em que foi e que contam para a diária ou para o ganho por dia.
  int get paraReceberPorDia => foi - porAlqueire;

  DiaDaPessoa? em(DateTime dia) => dias.where((d) => d.dia == dia).firstOrNull;

  /// Só os dias de [de] até [ate].
  DiasDaPessoa entre(DateTime de, DateTime ate) => DiasDaPessoa([
    for (final d in dias)
      if (!d.dia.isBefore(de) && !d.dia.isAfter(ate)) d,
  ]);
}

/// Os dias de cada pessoa de [de] até [ate], na chave o id dela. Com
/// [pessoaId], só os dela.
Future<Map<int, DiasDaPessoa>> lerDias(
  Repositorios repos, {
  required DateTime de,
  required DateTime ate,
  int? pessoaId,
}) async {
  final trabalhados = {
    for (final t in await repos.servicos.diasTrabalhados(
      de: de,
      ate: ate,
      pessoaId: pessoaId,
    ))
      (pessoaId: t.pessoaId, dia: t.dia): t,
  };
  final marcas = {
    for (final m in await repos.presencas.listar(
      de: de,
      ate: ate,
      pessoaId: pessoaId,
    ))
      (pessoaId: m.pessoaId, dia: m.dia): m.presenca,
  };
  final cobertos = <DiaDeAlguem, Atestado>{};
  for (final a in await repos.atestados.listar(
    de: de,
    ate: ate,
    pessoaId: pessoaId,
  )) {
    for (
      var dia = a.de.isBefore(de) ? de : a.de;
      !dia.isAfter(ate) && !dia.isAfter(a.ate);
      dia = DateTime(dia.year, dia.month, dia.day + 1)
    ) {
      // A lista vem do mais novo para o mais antigo: vale o mais novo.
      cobertos.putIfAbsent((pessoaId: a.pessoaId, dia: dia), () => a);
    }
  }
  final porPessoa = <int, List<DiaDaPessoa>>{};
  for (final onde in {...trabalhados.keys, ...marcas.keys, ...cobertos.keys}) {
    final servico = trabalhados[onde];
    (porPessoa[onde.pessoaId] ??= []).add(
      DiaDaPessoa(
        dia: onde.dia,
        servico: servico != null,
        porAlqueire: servico?.porAlqueire ?? false,
        marca: marcas[onde],
        atestado: cobertos[onde],
      ),
    );
  }
  return {
    for (final MapEntry(key: id, value: dias) in porPessoa.entries)
      id: DiasDaPessoa(dias..sort((a, b) => a.dia.compareTo(b.dia))),
  };
}
