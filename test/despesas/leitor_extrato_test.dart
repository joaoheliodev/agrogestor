import 'dart:convert';

import 'package:caderno_fazenda/despesas/leitor_extrato.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:test/test.dart';

import '../ajuda/extrato_exemplo.dart';

void main() {
  final hoje = DateTime(2026, 12, 23);

  ExtratoLido ler(List<int> bytes) => lerExtratoOfx(bytes, hoje: hoje);

  Matcher recusa(String trecho) => throwsA(
    isA<DadoInvalidoException>().having(
      (e) => e.motivo,
      'motivo',
      contains(trecho),
    ),
  );

  final linhas = <LinhaDeTeste>[
    ('20261201', '1500.00', 'Pix - Recebido COMPRADOR DE CAFE', documento: ''),
    ('20261202', '-350.00', 'Pix - Enviado 02/12 AGROPECUÁRIA', documento: ''),
    ('20261205', '-1200.50', 'Cheque Compensado', documento: '850123'),
    ('20261205', '-0.00', 'Saldo do dia', documento: ''),
    ('20261206', '-900.00', 'BB Rende Fácil', documento: ''),
    ('20261230', '-80.00', 'Débito agendado', documento: ''),
  ];

  for (final fecha in [false, true]) {
    test('lê o que saiu, ${fecha ? 'fechando' : 'sem fechar'} as marcas', () {
      final e = ler(extratoDeTeste(linhas, fecharMarcas: fecha));
      expect(e.saidas.map((s) => (s.data, s.valor, s.historico, s.documento)), [
        (DateTime(2026, 12, 2), 350, 'Pix - Enviado 02/12 AGROPECUÁRIA', ''),
        (DateTime(2026, 12, 5), 1200.5, 'Cheque Compensado', '850123'),
      ]);
      expect(e.saidas.first.contaBanco, 'Banco do Brasil, conta 12345-6');
      expect(e.entradas, 1);
      expect(e.automaticas, 1);
      expect(e.futuras, 1);
      expect(e.de, DateTime(2026, 12, 1));
      expect(e.ate, DateTime(2026, 12, 6));
    });
  }

  test('saldo: vale o do arquivo, menos quando há aplicação automática', () {
    final comAplicacao = ler(extratoDeTeste(linhas));
    expect(comAplicacao.saldos, isEmpty);

    final sem = ler(
      extratoDeTeste([
        for (final l in linhas)
          if (!l.$3.contains('Rende')) l,
      ], saldo: '-15,30'),
    );
    expect(sem.saldos.single.valor, -15.3);
    expect(sem.saldos.single.data, hoje);
    expect(sem.saldos.single.contaBanco, 'Banco do Brasil, conta 12345-6');
  });

  test('lê o valor de todo jeito que os bancos escrevem', () {
    for (final (texto, valor) in [
      ('-1234.56', 1234.56),
      ('-1234,56', 1234.56),
      ('-1.234,56', 1234.56),
      ('-1,234.56', 1234.56),
      ('-1.234', 1234.0),
      ('-1234', 1234.0),
      ('1234.56-', 1234.56),
      ('- 0.50', 0.5),
      ('-.50', 0.5),
    ]) {
      final e = ler(
        extratoDeTeste([('20261202', texto, 'Tarifa', documento: '')]),
      );
      expect(e.saidas.single.valor, valor, reason: texto);
    }
  });

  test('banco que manda tudo sem sinal: vale o tipo', () {
    final e = ler(
      extratoDeTeste([
        ('20261202', '80.00', 'Energia', documento: ''),
      ], tipo: 'DEBIT'),
    );
    expect(e.saidas.single.valor, 80);
  });

  test('o texto vem em UTF-8 ou no padrão antigo, com os códigos do XML', () {
    final antigo = extratoDeTeste([
      ('20261202', '-10.00', 'Ração &amp; milho &#231;', documento: ''),
    ]);
    final novo = utf8.encode(latin1.decode(antigo));
    for (final bytes in [antigo, novo]) {
      expect(ler(bytes).saidas.single.historico, 'Ração & milho ç');
    }
  });

  test('cheque sem o número no campo: usa o que está no texto', () {
    final e = ler(
      extratoDeTeste([
        ('20261202', '-10.00', 'CHQ COMPENSADO 000321', documento: ''),
        ('20261203', '-11.00', '850124', documento: '850124'),
      ], tipo: 'CHECK'),
    );
    expect(e.saidas.first.documento, '000321');
    expect(e.saidas.last.historico, 'Cheque 850124');
    expect(e.saidas.every((s) => saiuPorCheque(s.historico)), isTrue);
  });

  test('juros do cheque especial e talão não são cheque descontado', () {
    expect(saiuPorCheque('Cheque Compensado'), isTrue);
    expect(saiuPorCheque('CH PAGO OUTRA AGENCIA'), isTrue);
    expect(saiuPorCheque('Juros Cheque Especial'), isFalse);
    expect(saiuPorCheque('TAR FORNEC TALAO CHEQUE'), isFalse);
    expect(saiuPorCheque('Cheque depositado devolvido'), isFalse);
    expect(saiuPorCheque('Pix - Enviado'), isFalse);
  });

  test('cheque que voltou não conta como saída', () {
    final e = ler(
      extratoDeTeste([
        ('20261202', '-500.00', 'Cheque Compensado', documento: '850125'),
        ('20261202', '-500.00', 'Cheque Compensado', documento: '850126'),
        ('20261204', '500.00', 'Cheque Devolvido', documento: '850125'),
        ('20261205', '-70.00', 'Pix - Enviado', documento: ''),
        ('20261205', '900.00', 'Pix devolvido por outro', documento: ''),
      ]),
    );
    expect(e.saidas.map((s) => s.documento), ['850126', '']);
    expect(e.voltaram.single.saida.documento, '850125');
    expect(e.voltaram.single.volta.data, DateTime(2026, 12, 4));
    expect(e.entradas, 1);
  });

  test('arquivo que veio pela metade é recusado', () {
    for (final fecha in [true, false]) {
      final inteiro = extratoDeTeste(linhas, fecharMarcas: fecha);
      final fimDaLista = latin1.decode(inteiro).indexOf('</BANKTRANLIST>');
      for (final corte in [
        300,
        inteiro.length ~/ 2,
        fimDaLista - 30,
        fimDaLista,
      ]) {
        expect(
          () => ler(inteiro.sublist(0, corte)),
          recusa('veio pela metade'),
          reason: 'cortado em $corte, fechando as marcas: $fecha',
        );
      }
      // Sem o saldo do fim, os lançamentos estão todos ali.
      expect(
        ler(inteiro.sublist(0, fimDaLista + 15)).saidas,
        hasLength(ler(inteiro).saidas.length),
      );
    }
  });

  test('linha de saldo sem dia não atrapalha', () {
    final e = ler(
      extratoDeTeste([
        ('00000000', '1000.00', 'Saldo Anterior', documento: ''),
        ('20261202', '-10.00', 'Tarifa', documento: ''),
      ]),
    );
    expect(e.saidas.single.valor, 10);
    expect(e.entradas, 0);
  });

  test('recusa o que não é extrato de conta e diz o que fazer', () {
    expect(() => ler(const []), recusa('vazio'));
    expect(() => ler(latin1.encode('%PDF-1.7 ...')), recusa('PDF'));
    expect(() => ler(latin1.encode('PK\u0003\u0004')), recusa('Excel'));
    expect(
      () => ler(utf8.encode('Data;Histórico;Valor')),
      recusa('não é um extrato em OFX'),
    );
    expect(() => ler(extratoDeTeste(const [])), recusa('nenhum lançamento'));
    expect(
      () => ler(
        latin1.encode(
          '<OFX><CREDITCARDMSGSRSV1><CCSTMTTRNRS><CCSTMTRS><BANKTRANLIST>'
          '<STMTTRN><TRNAMT>-10<DTPOSTED>20261202</STMTTRN>'
          '</BANKTRANLIST></CCSTMTRS></CCSTMTTRNRS></CREDITCARDMSGSRSV1></OFX>',
        ),
      ),
      recusa('fatura do cartão'),
    );
    expect(
      () => ler(extratoDeTeste([('2026', '-10.00', 'x', documento: '')])),
      recusa('sem data ou sem valor'),
    );
    for (final absurdo in ['9' * 13, '9' * 307, '9' * 320]) {
      for (final arquivo in [
        extratoDeTeste([('20261202', '-$absurdo.00', 'x', documento: '')]),
        extratoDeTeste([
          ('20261202', '-10.00', 'x', documento: ''),
        ], saldo: '$absurdo.00'),
      ]) {
        expect(() => ler(arquivo), recusa('tem um valor grande demais'));
      }
    }
  });
}
