import 'package:caderno_fazenda/models/operacao.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// As linhas da colheita: cada pessoa (`sp`) em cada serviço (`s`) contado em
/// alqueires, no talhão (`st`) em que colheu. Serviço com mais de um talhão
/// não anota produção por pessoa, então cada linha aparece uma vez só.
const linhasDaColheita =
    'servico s '
    'JOIN servico_talhao st ON st.id_servico = s.id_servico '
    'JOIN servico_pessoa sp ON sp.id_servico = s.id_servico '
    "AND s.unidade_producao = '$unidadeColheita' "
    'AND (sp.quantidade IS NOT NULL OR sp.peso_kg IS NOT NULL)';

const _daBalanca = '(s.id_importacao_balanca IS NOT NULL)';

/// Linha anotada quando a pessoa recebia só CLT: conta na produção e não tem o
/// que acertar. O valor de verdade é sempre maior que zero.
const daClt = '(COALESCE(sp.valor_alqueire, 1) = 0)';

/// Último [coluna] anotado para o talhão até o dia do serviço.
String _emVigor(String coluna) =>
    '(SELECT m.$coluna FROM talhao_alqueire m '
    'WHERE m.id_talhao = st.id_talhao AND m.$coluna IS NOT NULL '
    'AND m.vale_desde <= s.data_servico '
    'ORDER BY m.vale_desde DESC LIMIT 1)';

/// Refaz a conta da colheita que ainda não foi paga: põe em cada linha o peso
/// e o valor do alqueire em vigor no dia e, no que veio em quilos, calcula os
/// alqueires. O que já foi pago não muda.
///
/// No que veio do arquivo da balança só entra o valor: o peso do alqueire muda
/// durante o dia, e os alqueires são a soma das pesagens. O que é de quem
/// recebe só CLT continua valendo zero.
///
/// Roda dentro da transação de quem gravou o serviço ou a medida. Limita a
/// [servicoId], [talhaoIds] ou [pessoaId] e devolve quantas linhas mudaram.
Future<int> medirColheita(
  MySQLConnection t, {
  int? servicoId,
  Iterable<int>? talhaoIds,
  int? pessoaId,
}) async {
  final alvo = [
    'sp.id_pagamento_colheita IS NULL',
    if (servicoId != null) 's.id_servico = $servicoId',
    if (talhaoIds != null) 'st.id_talhao IN (${talhaoIds.join(', ')})',
    if (pessoaId != null) 'sp.id_pessoa_equipe = $pessoaId',
  ].join(' AND ');
  final mudou = await t.execute(
    'UPDATE $linhasDaColheita '
    'SET sp.peso_alqueire_kg = IF($_daBalanca, sp.peso_alqueire_kg, '
    '${_emVigor('peso_kg')}), '
    'sp.valor_alqueire = IF($daClt, 0, ${_emVigor('valor')}) '
    'WHERE $alvo',
  );
  // A mesma conta de alqueiresDosQuilos, em centésimos inteiros: arredondar
  // uma divisão já arredondada pelo banco erraria o último centésimo.
  await t.execute(
    'UPDATE $linhasDaColheita '
    'SET sp.quantidade = IF(sp.peso_alqueire_kg IS NULL, NULL, '
    'GREATEST(1, (sp.peso_kg * 20000 + sp.peso_alqueire_kg * 100) '
    'DIV (sp.peso_alqueire_kg * 200)) / 100) '
    'WHERE sp.peso_kg IS NOT NULL AND NOT $_daBalanca AND $alvo',
  );
  return mudou.affectedRows.toInt();
}
