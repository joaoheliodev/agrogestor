import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:test/test.dart';

void main() {
  late Directory pasta;
  late String caminhoOriginal;
  late int tamanhoOriginal;

  setUp(() {
    pasta = Directory.systemTemp.createTempSync('registro_seguranca_');
    caminhoOriginal = RegistroSeguranca.caminho;
    tamanhoOriginal = RegistroSeguranca.tamanhoMaximo;
    RegistroSeguranca.caminho = '${pasta.path}/logs/seguranca.log';
  });

  tearDown(() {
    RegistroSeguranca.caminho = caminhoOriginal;
    RegistroSeguranca.tamanhoMaximo = tamanhoOriginal;
    pasta.deleteSync(recursive: true);
  });

  test('grava uma única linha JSON válida em UTC com grafia exata', () {
    final horaLocal = DateTime(2026, 12, 19, 18, 30, 1, 123);
    RegistroSeguranca.registrar(
      'pin_trocado',
      quando: horaLocal,
      usuarioId: 7,
      usuario: 'Maria\nda Silva',
      papel: 'trabalhador',
      porId: 1,
      por: 'joao',
      ip: '10.0.0.5',
    );

    final bruto = File(RegistroSeguranca.caminho).readAsStringSync();
    expect(bruto, endsWith('\n'));
    final linhas = LineSplitter.split(bruto).toList();
    expect(linhas, hasLength(1));

    final json = jsonDecode(linhas.single) as Map<String, Object?>;
    expect(json, {
      'quando': horaLocal.toUtc().toIso8601String(),
      'origem': 'agrogestor-campo',
      'evento': 'pin_trocado',
      'usuario_id': 7,
      'usuario': 'Maria\nda Silva',
      'papel': 'trabalhador',
      'por_id': 1,
      'por': 'joao',
      'ip': '10.0.0.5',
    });
    expect(json['quando'], endsWith('Z'));
  });

  test('campos nulos e ip/por vazios não aparecem na linha', () {
    RegistroSeguranca.registrar(
      'login_falhou',
      quando: DateTime.utc(2026, 12, 19, 21, 30, 1, 123),
      motivo: 'limite_endereco',
      usuarioId: 99,
      por: '',
      ip: '',
    );

    final json = jsonDecode(
      File(RegistroSeguranca.caminho).readAsStringSync().trim(),
    ) as Map<String, Object?>;
    expect(
      json.keys,
      unorderedEquals(['quando', 'origem', 'evento', 'motivo', 'usuario_id']),
    );
    expect(json.containsKey('usuario'), isFalse);
    expect(json.containsKey('papel'), isFalse);
    expect(json.containsKey('por_id'), isFalse);
    expect(json.containsKey('por'), isFalse);
    expect(json.containsKey('ip'), isFalse);
  });

  test('quando passa do tamanho, guarda o antigo em .1 e começa outro', () {
    RegistroSeguranca.tamanhoMaximo = 180;
    for (var i = 0; i < 6; i++) {
      RegistroSeguranca.registrar(
        'login_ok',
        quando: DateTime.utc(2026, 12, 19, 21, 30, i),
        usuarioId: i,
        usuario: 'Trabalhador $i',
        papel: 'trabalhador',
        ip: '189.1.2.$i',
      );
    }

    final atual = File(RegistroSeguranca.caminho);
    final antigo = File('${RegistroSeguranca.caminho}.1');
    expect(antigo.existsSync(), isTrue);
    expect(atual.lengthSync(), lessThan(400));

    final linhasAtuais = LineSplitter.split(atual.readAsStringSync()).toList();
    expect(linhasAtuais, isNotEmpty);
    final ultimo = jsonDecode(linhasAtuais.last) as Map<String, Object?>;
    expect(ultimo['usuario_id'], 5);

    for (final linha in LineSplitter.split(antigo.readAsStringSync())) {
      expect(() => jsonDecode(linha), returnsNormally);
    }
  });

  test('com valor desligado não grava arquivo', () {
    RegistroSeguranca.caminho = 'desligado';
    RegistroSeguranca.registrar(
      'login_ok',
      usuarioId: 1,
      usuario: 'Maria',
      papel: 'trabalhador',
      ip: '10.0.0.1',
    );
    expect(File('${pasta.path}/logs/seguranca.log').existsSync(), isFalse);
    expect(File('desligado').existsSync(), isFalse);
  });

  test('caminho sem permissão não lança erro', () {
    RegistroSeguranca.caminho = '/proc/nao-da-para-escrever/seguranca.log';
    expect(
      () => RegistroSeguranca.registrar(
        'login_falhou',
        motivo: 'pin_errado',
        usuarioId: 1,
      ),
      returnsNormally,
    );
  });
}
