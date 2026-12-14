import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/exceptions/agrogestor_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';

/// Colunas que saem em branco na cópia. O hash do PIN (6 números) num
/// pendrive perdido deixaria descobrir o PIN por tentativa; para voltar uma
/// cópia, os PINs são cadastrados de novo.
const colunasForaDaCopia = {'segredo_hash'};

/// Tira uma cópia de todas as tabelas do banco do Caderno para arquivos CSV.
///
/// É a cópia "de bolso": abre no Excel ou no Google Sheets e não depende da
/// AWS. Não substitui o backup automático do RDS (ligue no console da AWS);
/// serve para ter os dados também fora da AWS, por exemplo num pendrive, uma
/// vez por mês.
///
/// Uso, na raiz do projeto, com o `.env` preenchido:
///
/// ```
/// dart run tool/copia_de_seguranca.dart            # pasta copias/AAAA-MM-DD_HHMM
/// dart run tool/copia_de_seguranca.dart /media/pendrive/caderno
/// ```
///
/// Usa o usuário do aplicativo (só leitura aqui). A folha de pagamento fica
/// em outro banco, com outro usuário, e **não** entra nesta cópia: os
/// salários não podem ir parar num pendrive por engano. A pasta `copias/`
/// fica fora do Git.
Future<void> main(List<String> argumentos) async {
  final agora = DateTime.now();
  String dois(int n) => n.toString().padLeft(2, '0');
  final carimbo =
      '${agora.year}-${dois(agora.month)}-${dois(agora.day)}_'
      '${dois(agora.hour)}${dois(agora.minute)}';
  final pasta = Directory(
    argumentos.isEmpty ? 'copias/$carimbo' : '${argumentos.first}/$carimbo',
  );

  ConexaoMysql? banco;
  try {
    final config = ConfiguracaoBanco.carregar();
    banco = await ConexaoMysql.abrir(config);
    await pasta.create(recursive: true);

    final tabelas = await banco.usar('listar tabelas', (c) async {
      final r = await c.execute(
        'SELECT CONVERT(table_name USING utf8mb4) FROM information_schema.tables '
        "WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE' "
        'ORDER BY table_name',
      );
      return [for (final l in r.rows) l.colAt(0)!];
    });

    var totalLinhas = 0;
    for (final tabela in tabelas) {
      final linhas = await banco.usar('copiar $tabela', (c) async {
        // Nome vindo do próprio information_schema; as crases protegem.
        final r = await c.execute('SELECT * FROM `$tabela`');
        final nomes = [for (final col in r.cols) col.name];
        final saida = StringBuffer()
          ..writeln([for (final nome in nomes) _csv(nome)].join(','));
        var n = 0;
        for (final linha in r.rows) {
          saida.writeln(
            [
              for (var i = 0; i < r.numOfColumns; i++)
                _csv(
                  colunasForaDaCopia.contains(nomes[i])
                      ? ''
                      : _texto(linha.colAt(i)),
                ),
            ].join(','),
          );
          n++;
        }
        // BOM: o Excel abre os acentos certos.
        await File('${pasta.path}/$tabela.csv')
            .writeAsString('﻿$saida', flush: true);
        return n;
      });
      totalLinhas += linhas;
      print('  $tabela: $linhas linhas');
    }
    print(
      'Cópia pronta: ${tabelas.length} tabelas, $totalLinhas linhas em '
      '${pasta.path}',
    );
  } on PersistenciaException catch (erro) {
    stderr.writeln('FALHOU: ${diagnosticarErroBanco(erro)}');
    stderr.writeln('Erro técnico: ${erro.causa}');
    exitCode = 1;
  } on AgroGestorException catch (erro) {
    stderr.writeln('FALHOU: ${diagnosticarErroBanco(erro)}');
    exitCode = 1;
  } finally {
    await banco?.fechar();
  }
}

/// Coluna JSON (histórico de alterações) chega como Map: vira texto JSON.
String? _texto(Object? valor) =>
    valor == null || valor is String ? valor as String? : jsonEncode(valor);

String _csv(String? valor) {
  if (valor == null) {
    return '';
  }
  if (valor.contains(RegExp(r'[",\n\r]'))) {
    return '"${valor.replaceAll('"', '""')}"';
  }
  return valor;
}
