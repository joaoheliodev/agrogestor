import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import 'cenario_balanca.dart';
import 'regras_da_balanca.dart';

void main() {
  regrasDaBalanca(novos: Repositorios.memoria);

  test('talhões com o mesmo nome na balança: pergunta toda vez', () async {
    final c = await CenarioBalanca.criar(Repositorios.memoria());
    await c.guardar();
    final modelo = c.exemplo.pesagens.firstWhere((p) => p.numero == 108);
    final deNovo = ArquivoBalanca(
      pesagens: [c.mudar(modelo, numero: 500), c.mudar(modelo, numero: 501)],
      recusadas: const [],
    );

    final talhao = (await c.balanca.previa(deNovo)).talhoes.single;

    expect(talhao.conhecido, isFalse);
    expect(talhao.resolvido, isFalse);
    expect(
      [for (final t in talhao.cortadosIguais) t.nome],
      ['7 (sete) Cima', '7 (sete) Baixo'],
    );
    // O da outra vez vem primeiro.
    expect(talhao.parecidos.first.id, c.talhoes['Usuario 4']!.id);
  });
}
