import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:test/test.dart';

import '../ajuda/recibo_exemplo.dart';

void main() {
  final em = DateTime(2026, 12, 23, 9, 30);

  Matcher recusa(String trecho) => throwsA(
    isA<DadoInvalidoException>().having(
      (e) => e.motivo,
      'motivo',
      contains(trecho),
    ),
  );

  test('reconhece o formato pelo conteúdo, não pelo nome', () {
    FormatoRecibo formato(String inicio) => NovoRecibo(
      'nota.exe',
      latin1.encode('$inicio resto do arquivo'),
    ).formato;
    expect(formato('\u00FF\u00D8\u00FF\u00E0'), FormatoRecibo.jpeg);
    expect(formato('\u0089PNG\r\n'), FormatoRecibo.png);
    expect(formato('RIFF1234WEBP'), FormatoRecibo.webp);
    expect(formato('%PDF-1.7'), FormatoRecibo.pdf);
    expect(
      () => NovoRecibo('foto.jpg', latin1.encode('<script>alert(1)</script>')),
      recusa('não é uma foto nem um PDF'),
    );
    expect(
      () => NovoRecibo('IMG_1.HEIC', latin1.encode('0000ftypheic')),
      recusa('Mais Compatível'),
    );
    expect(() => NovoRecibo('a.jpg', Uint8List(0)), recusa('está vazio'));
    expect(
      () => NovoRecibo('a.pdf', Uint8List(maiorRecibo + 1)),
      recusa('grande demais'),
    );
    expect(NovoRecibo('a/b\\c\n.jpg', fotoDeTeste()).nome, 'a b c .jpg');
  });

  final pasta = Directory.systemTemp.createTempSync('recibos');
  tearDownAll(() => pasta.deleteSync(recursive: true));

  for (final (nome, abrir) in <(String, RecibosRepository Function())>[
    ('memória', RecibosRepositoryMemoria.new),
    ('arquivos', () => RecibosRepositoryArquivo('${pasta.path}/r')),
  ]) {
    test('guarda, lê, apaga e esquece o gasto apagado ($nome)', () async {
      final recibos = abrir();
      expect(await recibos.gastosComRecibo(), isEmpty);
      await recibos.guardar(
        7,
        [
          NovoRecibo('nota.jpg', fotoDeTeste(1)),
          NovoRecibo('verso.jpg', fotoDeTeste(2)),
        ],
        por: 'Ciclana',
        em: em,
      );
      await recibos.guardar(
        9,
        [NovoRecibo('outra.jpg', fotoDeTeste(3))],
        por: 'Ciclana',
        em: em,
      );
      expect(await recibos.gastosComRecibo(), {7, 9});
      final [nota, verso] = await recibos.doGasto(7);
      expect((nota.nome, nota.por, nota.em), ('nota.jpg', 'Ciclana', em));
      expect(await recibos.conteudo(verso), fotoDeTeste(2));
      expect((await recibos.comId(nota.id))!.nome, 'nota.jpg');

      await recibos.apagar(nota, por: 'Ciclana');
      expect(await recibos.comId(nota.id), isNull);
      expect(await recibos.conteudo(nota), isNull);
      await recibos.manterSo({9});
      expect(await recibos.gastosComRecibo(), {9});

      // O número de um recibo apagado não volta em outro.
      await recibos.guardar(
        9,
        [NovoRecibo('nova.jpg', fotoDeTeste(4))],
        por: 'Ciclana',
        em: em,
      );
      expect((await recibos.doGasto(9)).last.id, greaterThan(verso.id));

      await expectLater(
        recibos.guardar(
          9,
          [for (var i = 0; i < 9; i++) NovoRecibo('$i.jpg', fotoDeTeste(i))],
          por: 'Ciclana',
          em: em,
        ),
        recusa('até 10 arquivos (este já tem 2)'),
      );
    });
  }
}
