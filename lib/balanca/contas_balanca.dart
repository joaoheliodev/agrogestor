/// As contas da balança. É só aqui que se decide quantos alqueires dá o que
/// ela pesou.
library;

import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/servicos/servico.dart';

/// Quantos alqueires dá uma [pesagem]: o peso líquido dividido pelo peso do
/// alqueire naquela hora, com duas casas.
///
/// O peso do alqueire muda durante o dia. Com um peso só para o dia todo, quem
/// colheu na hora do café mais leve receberia menos.
double alqueiresDaPesagem(Pesagem pesagem) =>
    alqueiresDosQuilos(pesagem.liquidoKg, pesagem.pesoAlqueireKg);

/// A [guardada] com 1 alqueire pesando [pesoKg], e os alqueires dessa conta.
PesagemGuardada comPesoDoAlqueire(PesagemGuardada guardada, double pesoKg) =>
    guardada.com(
      pesoAlqueireKg: pesoKg,
      alqueires: alqueiresDosQuilos(guardada.pesagem.liquidoKg, pesoKg),
    );

/// O que a pessoa [pessoaId] colheu em um talhão e dia, somando as [pesagens]
/// dela. O peso do alqueire é a média delas.
ProducaoPessoa producaoDaBalanca(int pessoaId, List<PesagemGuardada> pesagens) {
  final (:quilos, :alqueires, pesagens: _, pessoas: _) = somarGuardadas(
    pesagens,
  );
  final pesos = [for (final p in pesagens) p.pesoAlqueireKg]..sort();
  // Num peso muito pequeno a conta não passa de 0,01 alqueire, e a divisão
  // daria um peso que nenhuma pesagem tem.
  final media = (quilos / alqueires).clamp(pesos.first, pesos.last);
  return ProducaoPessoa(
    pessoaId: pessoaId,
    quantidade: alqueires,
    pesoKg: quilos,
    pesoAlqueireKg: centesimos(media) / 100,
  );
}

/// A soma do que a balança escreveu.
SomaDaBalanca somarPesagens(Iterable<Pesagem> pesagens) => (
  pesagens: pesagens.length,
  pessoas: {for (final p in pesagens) p.pessoa}.length,
  quilos: somar([for (final p in pesagens) p.liquidoKg]),
  alqueires: somar([for (final p in pesagens) alqueiresDaPesagem(p)]),
);

/// A soma do que foi guardado, com cada pessoa da equipe contada uma vez.
SomaDaBalanca somarGuardadas(Iterable<PesagemGuardada> pesagens) => (
  pesagens: pesagens.length,
  pessoas: {for (final p in pesagens) p.pessoaId}.length,
  quilos: somar([for (final p in pesagens) p.pesagem.liquidoKg]),
  alqueires: somar([for (final p in pesagens) p.alqueires]),
);
