import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/copia/arquivo_zip.dart';
import 'package:caderno_fazenda/copia/copia_banco.dart';
import 'package:caderno_fazenda/exceptions/copia_recusada_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:test/test.dart';

/// Textos que costumam estragar um CSV ou um comando SQL.
const _dificeis = [
  'Café com "aspas" e vírgula, tudo junto',
  "D'água; DROP TABLE talhao; --",
  r'barra \ invertida \n e dois-pontos :nome',
  'linha um\nlinha dois\r\ntrês',
  '  espaço dos lados  ',
  '100% certo_ 🚜',
];

void main() {
  test('o CSV da cópia guarda a diferença entre vazio e nada', () {
    final campos = <String?>[null, '', ..._dificeis];
    final texto = '\uFEFF${campos.map(campoCsv).join(',')}\r\n';
    expect(lerCsvDaCopia(texto), [campos]);
  });

  final ambiente = Platform.environment;
  final senhaDoAdministrador = ambiente['DB_ADMIN_PASSWORD'] ?? '';
  final semBanco = (ambiente['DB_HOST'] ?? '').isEmpty
      ? 'defina DB_HOST (e as outras DB_*) para rodar'
      : ambiente['CADERNO_TESTE_PODE_APAGAR'] != 'sim'
      ? 'só num banco de teste, com CADERNO_TESTE_PODE_APAGAR=sim (esvazia '
            'o banco)'
      : senhaDoAdministrador.isEmpty
      ? 'defina DB_ADMIN_USER e DB_ADMIN_PASSWORD'
      : null;

  group('cópia do MySQL', skip: semBanco, tags: 'mysql', () {
    late ConexaoMysql banco;

    setUpAll(() async {
      final base = ConfiguracaoBanco.doAmbiente();
      banco = await ConexaoMysql.abrir(
        ConfiguracaoBanco(
          host: base.host,
          porta: base.porta,
          nomeBanco: base.nomeBanco,
          usuario: ambiente['DB_ADMIN_USER'] ?? 'admin',
          senha: senhaDoAdministrador,
          certificadoTls: base.certificadoTls,
          usarTls: base.usarTls,
        ),
        tempoLimiteConsulta: const Duration(minutes: 2),
      );
    });

    tearDownAll(() => banco.fechar());

    Future<List<String?>> coluna(String sql) => banco.usar('ler', (c) async {
      final r = await c.execute(sql);
      return [for (final l in r.rows) l.colAt(0)];
    });

    Future<void> esvaziar() => banco.usar('esvaziar', (c) async {
      await c.execute('SET FOREIGN_KEY_CHECKS = 0');
      final tabelas = await c.execute(
        'SELECT CAST(table_name AS CHAR) FROM information_schema.tables '
        "WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE' "
        "AND table_name NOT IN ('operacao', 'parametros_fazenda')",
      );
      for (final t in tabelas.rows) {
        await c.execute('TRUNCATE TABLE `${t.colAt(0)}`');
      }
      await c.execute('SET FOREIGN_KEY_CHECKS = 1');
    });

    test('a cópia volta igual para um banco vazio, sem os PINs', () async {
      await esvaziar();
      await banco.usar('dados do teste', (c) async {
        for (final (i, texto) in _dificeis.indexed) {
          await inserirLinha(c, 'nota_fiscal_item', {
            'produto': texto,
            'descricao': '',
            'data_compra': i.isEven ? null : '2026-12-0$i',
            'quantidade': 1.5 + i,
            'numero_nf': '000$i',
          });
        }
        final area = await inserirLinha(c, 'area', {'nome': 'Área do teste'});
        await inserirLinha(c, 'talhao', {
          'nome': 'Talhão do teste',
          'hectares': 2.75,
          'id_area': area,
        });
        await inserirLinha(c, 'usuario_campo', {
          'nome': 'Pessoa do teste',
          'papel': 'trabalhador',
          'segredo_hash': 'não pode sair na cópia',
        });
        final tipo = await inserirLinha(c, 'conta_despesa', {
          'nome': 'Tipo do teste',
          'tipo': 'Variável',
        });
        final gasto = await inserirLinha(c, 'conta_mes', {
          'id_conta_despesa': tipo,
          'mes_referencia': '2026-12-01',
          'valor': 10,
        });
        final recibo = await inserirLinha(c, 'gasto_anexo', {
          'id_conta_mes': gasto,
          'nome': 'nota.jpg',
          'tipo': 'image/jpeg',
          'tamanho': 4,
          'enviado_em': '2026-12-01 10:00:00',
        });
        await c.execute(
          'INSERT INTO gasto_anexo_conteudo VALUES ($recibo, 0xFFD8FFE0)',
        );
      });
      const notas =
          'SELECT CONCAT_WS("|", id_nota_fiscal_item, produto, '
          'descricao, IFNULL(data_compra, "nada"), quantidade, numero_nf) '
          'FROM nota_fiscal_item ORDER BY id_nota_fiscal_item';
      const historico = 'SELECT COUNT(*) FROM historico_alteracoes';
      final notasAntes = await coluna(notas);
      final historicoAntes = await coluna(historico);

      final copia = await copiarBanco(banco, agora: DateTime(2026, 12, 23, 9));
      expect(copia.nome, 'systemagro-2026-12-23.zip');
      expect(copia.linhasPorTabela['nota_fiscal_item'], _dificeis.length);
      final arquivos = lerZip(copia.zip);
      expect(copia.linhasPorTabela['gasto_anexo'], 1);
      expect(arquivos.keys, isNot(contains('gasto_anexo_conteudo.csv')));
      expect(
        arquivos.values.map((a) => utf8.decode(a, allowMalformed: true)),
        everyElement(isNot(contains('não pode sair na cópia'))),
      );

      // Com dado da fazenda no banco, a volta é recusada e nada muda.
      await expectLater(
        voltarCopia(banco, copia.zip),
        throwsA(
          isA<CopiaRecusadaException>().having(
            (e) => e.mensagem,
            'mensagem',
            contains('já tem dados'),
          ),
        ),
      );
      expect(await coluna(notas), notasAntes);

      await esvaziar();
      final voltou = await voltarCopia(banco, copia.zip);
      expect(voltou['talhao'], 1);
      expect(await coluna(notas), notasAntes);
      expect(await coluna(historico), historicoAntes);
      expect(await coluna('SELECT hectares FROM talhao'), ['2.75']);
      expect(await coluna('SELECT segredo_hash FROM usuario_campo'), ['']);
      await esvaziar();
    });

    test('cópia mexida é recusada', () async {
      final copia = await copiarBanco(banco);
      final arquivos = lerZip(copia.zip);
      final zip = EscritorZip();
      for (final MapEntry(key: nome, value: conteudo) in arquivos.entries) {
        zip.escreverTexto(
          nome,
          nome == 'operacao.csv'
              ? (utf8.decode(conteudo).split('\r\n')..removeAt(1)).join('\r\n')
              : utf8.decode(conteudo),
        );
      }
      await expectLater(
        voltarCopia(banco, zip.terminar()),
        throwsA(
          isA<CopiaRecusadaException>().having(
            (e) => e.mensagem,
            'mensagem',
            contains('operacao.csv'),
          ),
        ),
      );
      expect(await coluna('SELECT COUNT(*) FROM operacao'), [
        '${copia.linhasPorTabela['operacao']}',
      ], reason: 'a transação volta atrás');
    });
  });
}
