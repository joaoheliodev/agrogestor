import 'dart:convert';
import 'dart:typed_data';

import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:test/test.dart';

import '../ajuda/envio_exemplo.dart';

void main() {
  FormularioEnviado separar(
    Map<String, List<String>> campos, [
    List<ArquivoEnviado> arquivos = const [],
  ]) => separarMultipart(montarEnvio(campos, arquivos), divisaDeTeste);

  group('separar o envio', () {
    test('campos repetidos, acentos e campo vazio', () {
      final r = separar({
        'descricao': ['Óleo do trator'],
        'pessoas': ['7', '9'],
        'observacao': [''],
      });
      expect(r.campos, {
        'descricao': ['Óleo do trator'],
        'pessoas': ['7', '9'],
        'observacao': [''],
      });
      expect(r.arquivos, isEmpty);
    });

    test('o arquivo chega inteiro, mesmo com quebras e zeros dentro', () {
      final foto = Uint8List.fromList([
        255, 216, 255, 0, 13, 10, 13, 10, 45, 45, 0, 13, 10, //
      ]);
      final r = separar(
        {
          'valor': ['10'],
        },
        [
          ArquivoEnviado('recibos', 'nota "1".jpg', foto),
          ArquivoEnviado('recibos', 'pão.png', Uint8List.fromList([1])),
        ],
      );
      expect(r.arquivos.map((a) => a.nome), ['nota "1".jpg', 'pão.png']);
      expect(r.arquivos.first.campo, 'recibos');
      expect(r.arquivos.first.bytes, foto);
      expect(r.campos['valor'], ['10']);
    });

    test('campo de arquivo que ninguém preencheu fica de fora', () {
      final r = separar({}, [ArquivoEnviado('recibos', '', Uint8List(0))]);
      expect(r.arquivos, isEmpty);
    });

    test('envio pela metade avisa', () {
      final inteiro = montarEnvio({
        'a': ['1'],
      });
      expect(
        () => separarMultipart(
          Uint8List.sublistView(inteiro, 0, inteiro.length - 40),
          divisaDeTeste,
        ),
        throwsFormatException,
      );
    });
  });

  group('arquivos CSV', () {
    ArquivoEnviado arquivo(String nome, List<int> bytes) =>
        ArquivoEnviado('arquivos', nome, Uint8List.fromList(bytes));

    test('lê em UTF-8 e no padrão antigo do Windows', () {
      final lidos = lerArquivosCsv([
        arquivo('novo.csv', utf8.encode('Água,Fixa')),
        arquivo('ANTIGO.CSV', latin1.encode('Água,Fixa')),
      ]);
      expect(lidos.map((a) => a.conteudo), ['Água,Fixa', 'Água,Fixa']);
    });

    test('recusa outro formato, binário e nada escolhido', () {
      for (final arquivos in [
        [arquivo('planilha.xlsx', utf8.encode('x'))],
        [
          arquivo('bin.csv', [65, 0, 66]),
        ],
        <ArquivoEnviado>[],
      ]) {
        expect(() => lerArquivosCsv(arquivos), throwsFormatException);
      }
    });
  });
}
