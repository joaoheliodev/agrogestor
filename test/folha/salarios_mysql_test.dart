@Tags(['mysql'])
library;

import 'dart:io';
import 'dart:math';

import 'package:caderno_fazenda/folha/folha_repository_mysql.dart';
import 'package:test/test.dart';

import 'regras_dos_salarios.dart';

/// Os salários no banco da folha, com o usuário dele.
void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_FOLHA_USER'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';
  final sorteio = Random();

  group(
    'salários no MySQL',
    skip: pode
        ? null
        : 'precisa de DB_FOLHA_USER e CADERNO_TESTE_PODE_APAGAR=sim',
    () {
      late InicioFolha inicio;

      setUpAll(() async {
        inicio = await abrirRepositorioDaFolha(tentarMysql: true);
      });
      tearDownAll(() => inicio.conexao?.fechar());

      regrasDosSalarios(
        abrir: () async {
          expect(
            inicio.repositorio,
            isA<FolhaRepositoryMysql>(),
            reason: inicio.aviso,
          );
          return inicio.repositorio.salarios;
        },
        primeiroId: () => 1000 + sorteio.nextInt(1 << 30),
      );
    },
  );
}
