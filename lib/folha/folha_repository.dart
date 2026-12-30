import 'dart:io';

import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/planilha_folha_csv.dart';
import 'package:caderno_fazenda/folha/salarios.dart';

/// Arquivo onde a folha fica quando não está no banco. A pasta `dados/` e
/// qualquer `*folha*.csv` estão no `.gitignore`: salário não vai para o git.
const String arquivoPadraoDaFolha = 'dados/folha/folha_de_pagamento.csv';

/// Onde a folha de pagamento fica guardada.
///
/// Como nas despesas, lê e grava tudo de uma vez (são poucas centenas de
/// linhas por ano).
abstract interface class FolhaRepository {
  String get origem;

  Future<DadosFolha> carregar();

  Future<void> gravar(DadosFolha dados);

  /// O salário combinado de cada pessoa, digitado no perfil dela.
  SalariosRepository get salarios;
}

class FolhaRepositoryMemoria implements FolhaRepository {
  DadosFolha _dados;

  FolhaRepositoryMemoria([DadosFolha? dados]) : _dados = dados ?? DadosFolha();

  @override
  final SalariosRepository salarios = SalariosRepositoryMemoria();

  @override
  String get origem => 'memória (some ao fechar)';

  @override
  Future<DadosFolha> carregar() async => _dados.copiar();

  @override
  Future<void> gravar(DadosFolha dados) async {
    _dados = dados.copiar();
  }
}

/// A folha num CSV no computador, no mesmo jeito da aba da planilha.
class FolhaRepositoryArquivo implements FolhaRepository {
  final File arquivo;

  FolhaRepositoryArquivo([String caminho = arquivoPadraoDaFolha])
    : arquivo = File(caminho);

  /// O arquivo é só da folha da contabilidade: o perfil da pessoa, onde se
  /// digita o salário, só abre com o banco da folha.
  @override
  final SalariosRepository salarios = SalariosRepositoryMemoria();

  @override
  String get origem => 'arquivo ${arquivo.path} (só neste computador)';

  @override
  Future<DadosFolha> carregar() async {
    try {
      if (!await arquivo.exists()) {
        return DadosFolha();
      }
      final texto = await arquivo.readAsString();
      if (texto.trim().isEmpty) {
        return DadosFolha();
      }
      return lerAbaFolha(texto).dados;
    } on FormatException catch (erro) {
      throw PersistenciaException('ler ${arquivo.path}', causa: erro.message);
    } on FileSystemException catch (erro) {
      throw PersistenciaException('ler ${arquivo.path}', causa: erro.message);
    }
  }

  @override
  Future<void> gravar(DadosFolha dados) async {
    try {
      await arquivo.parent.create(recursive: true);
      final temporario = File('${arquivo.path}.tmp');
      await temporario.writeAsString(escreverFolha(dados), flush: true);
      await temporario.rename(arquivo.path);
    } on FileSystemException catch (erro) {
      throw PersistenciaException(
        'gravar ${arquivo.path}',
        causa: erro.message,
      );
    }
  }
}
