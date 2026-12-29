import 'dart:io';

import 'package:caderno_fazenda/ajuda/manuais_embutidos.dart';
import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:test/test.dart';

/// Exceções curtas de trechos entre aspas nos manuais que NÃO são rótulos
/// literais fixos de tela (são perguntas de exemplo do glossário rural ou
/// marcador de nome dinâmico).
const _excecoesTrabalhador = <String>{
  'A turma de diarista / empreita trabalhou sem celular. Como anoto?',
  'Arranquei / desbrotei tantos pés de café. Coloco onde?',
  'Caiu a internet / estou sem sinal. Perdi o lançamento?',
  'Colhi tantos alqueires / quilos. Coloco onde?',
  'Fiz 12 carreiras / ruas de roçada. Coloco onde?',
  'O que tem no menu de baixo?',
  'Onde anoto o veneno / remédio / adubo?',
  'Plantei mudas / fiz covas. Qual unidade?',
  'Usei a bomba costal / trator / drone. Onde marco?',
};

const _excecoesAdministrador = <String>{
  // Espaço reservado dentro de `Cadastrar "<nome>" na equipe`.
  '<nome>',
};

String _normalizar(String texto) =>
    texto.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

String _carregarTelas() {
  final partes = <String>[];
  for (final pasta in ['lib/campo/web', 'lib/painel_web', 'lib/notas/painel']) {
    final dir = Directory(pasta);
    for (final arquivo in dir.listSync(recursive: true).whereType<File>()) {
      if (arquivo.path.endsWith('.dart') || arquivo.path.endsWith('.js')) {
        partes.add(arquivo.readAsStringSync());
      }
    }
  }
  return _normalizar(partes.join('\n'));
}

Set<String> _extrairRotulosEntreAspas(String manual) {
  final achados = <String>{};
  for (final m in RegExp(r'"([^"\n]{2,80})"').allMatches(manual)) {
    achados.add(m.group(1)!);
  }
  return achados;
}

void main() {
  group('rótulos dos manuais embutidos batem com as telas reais', () {
    late String telas;

    setUpAll(() {
      telas = _carregarTelas();
    });

    test('todo rótulo entre aspas do manual do trabalhador existe na tela', () {
      final faltando = [
        for (final rotulo in _extrairRotulosEntreAspas(manualTrabalhador))
          if (!_excecoesTrabalhador.contains(rotulo) &&
              !telas.contains(_normalizar(rotulo)))
            rotulo,
      ]..sort();
      expect(
        faltando,
        isEmpty,
        reason: 'Rótulos citados no manual do trabalhador que não aparecem nas telas',
      );
    });

    test(
      'todo rótulo entre aspas do manual do administrador existe na tela',
      () {
        final faltando = [
          for (final rotulo in _extrairRotulosEntreAspas(manualAdministrador))
            if (!_excecoesAdministrador.contains(rotulo) &&
                !telas.contains(_normalizar(rotulo)))
              rotulo,
        ]..sort();
        expect(
          faltando,
          isEmpty,
          reason: 'Rótulos citados no manual do administrador que não aparecem nas telas',
        );
      },
    );

    test('todo rótulo entre aspas das perguntas comuns existe na tela', () {
      final faltando = [
        for (final perfil in PerfilAjuda.values)
          for (final faq in perfil.faqOffline)
            for (final rotulo in _extrairRotulosEntreAspas(
              '${faq.pergunta}\n${faq.resposta}',
            ))
              if (!telas.contains(_normalizar(rotulo)))
                '${faq.pergunta}: $rotulo',
      ];
      expect(faltando, isEmpty);
    });

    // Quem exporta de um cofre sem as notas novas perderia estas partes.
    test('os dois manuais ensinam a colheita', () {
      expect(manualTrabalhador, contains('# Ajuda - Colheita do café'));
      expect(manualAdministrador, contains('# Admin Ajuda - Colheita do café'));
      expect(manualAdministrador, contains('### Com o arquivo da balança'));
      expect(manualTrabalhador, isNot(contains('`medidas`')));
    });

    test('as 14 operações e medidas de banco/servicos_campo.sql constam no manual do trabalhador', () {
      final sql = File('banco/servicos_campo.sql').readAsStringSync();
      final padraoOp = RegExp(
        r"SELECT\s+'([^']+)',\s+'[^']+',\s+'([^']+)',\s+([01]),\s+'[^']+',\s+(NULL|'[^']+'),\s+1",
      );
      final ops = padraoOp.allMatches(sql).toList();
      expect(ops, hasLength(14));

      final manualNormalizado = _normalizar(manualTrabalhador);
      for (final m in ops) {
        final nome = m.group(1)!;
        final categoria = m.group(2)!;
        final unidadeBruta = m.group(4)!;
        final unidade = unidadeBruta == 'NULL'
            ? 'sem medida'
            : unidadeBruta.replaceAll("'", '');
        expect(
          manualNormalizado,
          contains(_normalizar('| $nome | `$categoria` |')),
          reason: 'Falta operação "$nome" ($categoria) na tabela do manual',
        );
        expect(
          manualNormalizado,
          contains(_normalizar(unidade)),
          reason: 'Falta medida "$unidade" da operação "$nome" no manual',
        );
      }
    });
  });
}
