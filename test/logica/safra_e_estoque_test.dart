import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/logica/alertas_operacionais.dart';
import 'package:caderno_fazenda/logica/calculo_desperdicio.dart';
import 'package:caderno_fazenda/logica/calculo_estoque.dart';
import 'package:caderno_fazenda/logica/calculos_calda.dart';
import 'package:caderno_fazenda/logica/safra_cafe.dart';
import 'package:caderno_fazenda/logica/totais_desperdicio.dart';
import 'package:test/test.dart';

void main() {
  group('safraDeCafe e periodoDaSafra', () {
    test('separa corretamente a safra cafeeira de julho a junho', () {
      expect(safraDeCafe(DateTime(2026, 6, 30)), '2025/2026');
      expect(safraDeCafe(DateTime(2026, 7, 1)), '2026/2027');
      expect(safraDeCafe(DateTime(2025, 11, 7)), '2025/2026');
    });

    test('aceita mesInicio=1 para ano civil e rejeita mes invalido', () {
      expect(safraDeCafe(DateTime(2026, 5, 10), mesInicio: 1), '2026');
      expect(
        () => safraDeCafe(DateTime(2026, 5, 10), mesInicio: 0),
        throwsA(isA<DadoInvalidoException>()),
      );
      expect(
        () => safraDeCafe(DateTime(2026, 5, 10), mesInicio: 13),
        throwsA(isA<DadoInvalidoException>()),
      );
    });

    test(
      'converte rotulos de safra em intervalos e devolve null para invalidos',
      () {
        final p2526 = periodoDaSafra('2025/2026');
        expect(p2526, isNotNull);
        expect(p2526!.inicio, DateTime(2025, 7, 1));
        expect(p2526.fim, DateTime(2026, 6, 30));

        final civil = periodoDaSafra('2026', mesInicio: 1);
        expect(civil, isNotNull);
        expect(civil!.inicio, DateTime(2026, 1, 1));
        expect(civil.fim, DateTime(2026, 12, 31));

        expect(periodoDaSafra('2025/2027'), isNull);
        expect(periodoDaSafra('abc'), isNull);
        expect(periodoDaSafra('2025/2026', mesInicio: 1), isNull);
        expect(periodoDaSafra('2025/2026', mesInicio: 0), isNull);
      },
    );
  });

  group('normalizarEntradaEstoque e calcularSaldoEstoque', () {
    test('converte unidades liquidas e solidas para base do sistema', () {
      final ml = normalizarEntradaEstoque(500, 'mL');
      expect(ml, isNotNull);
      expect(ml!.quantidadeBase, closeTo(0.5, 1e-9));
      expect(ml.unidadeDoseBase, 'L/ha');

      final litros = normalizarEntradaEstoque(12, 'Litros');
      expect(litros!.quantidadeBase, closeTo(12, 1e-9));
      expect(litros.unidadeDoseBase, 'L/ha');

      final gramas = normalizarEntradaEstoque(250, 'g');
      expect(gramas!.quantidadeBase, closeTo(0.25, 1e-9));
      expect(gramas.unidadeDoseBase, 'kg/ha');

      final quilos = normalizarEntradaEstoque(30, 'kg');
      expect(quilos!.quantidadeBase, closeTo(30, 1e-9));
      expect(quilos.unidadeDoseBase, 'kg/ha');

      final ton = normalizarEntradaEstoque(1.5, 'ton');
      expect(ton!.quantidadeBase, closeTo(1500, 1e-9));
      expect(ton.unidadeDoseBase, 'kg/ha');
    });

    test('devolve null para galao/unidade e falha em quantidade invalida', () {
      expect(normalizarEntradaEstoque(3, 'galão'), isNull);
      expect(normalizarEntradaEstoque(5, 'unidade'), isNull);

      for (final ruim in [0.0, -2.0, double.nan, double.infinity]) {
        expect(
          () => normalizarEntradaEstoque(ruim, 'L'),
          throwsA(isA<CaldaException>()),
        );
      }
    });

    test('calcula situacoes de estoque e sugestao com fator 0.95', () {
      final semEntrada = calcularSaldoEstoque(
        entradas: 0,
        temEntradaRegistrada: false,
        consumoRealizado: 0,
        reservadoPendente: 0,
      );
      expect(semEntrada.situacao, SituacaoEstoque.semEntradaInformada);

      final disponivel = calcularSaldoEstoque(
        entradas: 100,
        temEntradaRegistrada: true,
        consumoRealizado: 30,
        reservadoPendente: 10,
      );
      expect(disponivel.saldoAtual, closeTo(70, 1e-9));
      expect(disponivel.saldoAposReservado, closeTo(60, 1e-9));
      expect(disponivel.faltaParaReservado, 0);
      expect(disponivel.sugestaoCompra, 0);
      expect(disponivel.situacao, SituacaoEstoque.disponivel);

      final baixo = calcularSaldoEstoque(
        entradas: 100,
        temEntradaRegistrada: true,
        consumoRealizado: 70,
        reservadoPendente: 10,
      );
      expect(baixo.saldoAposReservado, closeTo(20, 1e-9));
      expect(baixo.situacao, SituacaoEstoque.estoqueBaixo);

      final falta = calcularSaldoEstoque(
        entradas: 10,
        temEntradaRegistrada: true,
        consumoRealizado: 8,
        reservadoPendente: 7,
      );
      expect(falta.saldoAtual, closeTo(2, 1e-9));
      expect(falta.saldoAposReservado, closeTo(-5, 1e-9));
      expect(falta.faltaParaReservado, closeTo(5, 1e-9));
      expect(falta.sugestaoCompra, closeTo(5 * 0.95, 1e-9));
      expect(falta.situacao, SituacaoEstoque.faltaRepor);
    });

    test('com anos de compras, o estoque baixo olha o último ano', () {
      ResumoCalculoEstoque comSobra(double sobra, {double? referencia}) =>
          calcularSaldoEstoque(
            entradas: 10000,
            temEntradaRegistrada: true,
            consumoRealizado: 10000 - sobra,
            reservadoPendente: 0,
            referencia: referencia,
          );
      // Dez anos comprando mil litros por ano: sobrar 900 é galpão cheio.
      expect(comSobra(900).situacao, SituacaoEstoque.estoqueBaixo);
      expect(
        comSobra(900, referencia: 1000).situacao,
        SituacaoEstoque.disponivel,
      );
      expect(
        comSobra(200, referencia: 1000).situacao,
        SituacaoEstoque.estoqueBaixo,
      );
      expect(comSobra(0, referencia: 0).situacao, SituacaoEstoque.estoqueBaixo);
    });

    test('produto abandonado há anos não pede compra', () {
      ResumoCalculoEstoque parado({
        double consumo = 12,
        double reservado = 0,
        bool parado = true,
      }) => calcularSaldoEstoque(
        entradas: 10,
        temEntradaRegistrada: true,
        consumoRealizado: consumo,
        reservadoPendente: reservado,
        referencia: 0,
        paradoHaMuitoTempo: parado,
      );
      expect(parado().situacao, SituacaoEstoque.semUso);
      expect(parado().sugestaoCompra, 0);
      expect(parado(consumo: 10).situacao, SituacaoEstoque.semUso);
      // Uma aplicação esperando por ele faz a falta valer de novo.
      expect(parado(reservado: 1).situacao, SituacaoEstoque.faltaRepor);
      expect(parado(reservado: 1).sugestaoCompra, greaterThan(0));
      // Usado há pouco tempo: é falta mesmo.
      expect(parado(parado: false).situacao, SituacaoEstoque.faltaRepor);
      // Sobrou no galpão: continua aparecendo como disponível.
      expect(parado(consumo: 4).situacao, SituacaoEstoque.disponivel);
    });

    test('rejeita entradas, consumos ou reservas negativas/NaN', () {
      expect(
        () => calcularSaldoEstoque(
          entradas: -1,
          temEntradaRegistrada: false,
          consumoRealizado: 0,
          reservadoPendente: 0,
        ),
        throwsA(isA<DesperdicioException>()),
      );
      expect(
        () => calcularSaldoEstoque(
          entradas: 10,
          temEntradaRegistrada: true,
          consumoRealizado: double.nan,
          reservadoPendente: 0,
        ),
        throwsA(isA<DesperdicioException>()),
      );
      expect(
        () => calcularSaldoEstoque(
          entradas: 10,
          temEntradaRegistrada: true,
          consumoRealizado: 0,
          reservadoPendente: double.infinity,
        ),
        throwsA(isA<DesperdicioException>()),
      );
    });
  });

  group('regressao de NaN/Infinity e precisao de ponto flutuante', () {
    test('rejeita NaN e Infinity em calculos_calda', () {
      for (final invalido in [double.nan, double.infinity, -double.infinity]) {
        expect(() => volumeCalda(invalido, 10), throwsA(isA<CaldaException>()));
        expect(() => volumeCalda(10, invalido), throwsA(isA<CaldaException>()));
        expect(
          () => quantidadeProdutoPorHa(invalido, 2),
          throwsA(isA<CaldaException>()),
        );
        expect(
          () => quantidadeProdutoPorHa(2, invalido),
          throwsA(isA<CaldaException>()),
        );
        expect(
          () => quantidadeProdutoPor1000L(invalido, 1),
          throwsA(isA<CaldaException>()),
        );
        expect(
          () => quantidadeProdutoPor1000L(100, invalido),
          throwsA(isA<CaldaException>()),
        );
        expect(
          () => normalizarDose(invalido, 'L/ha', 10),
          throwsA(isA<CaldaException>()),
        );
        expect(
          () => normalizarDose(1, 'L/ha', invalido),
          throwsA(isA<CaldaException>()),
        );
        expect(
          () => normalizarDoseMassa(invalido, 'kg/ha'),
          throwsA(isA<CaldaException>()),
        );
        expect(
          () => converterUnidade(invalido, 'L', 'mL'),
          throwsA(isA<CaldaException>()),
        );
      }
    });

    test('rejeita NaN e Infinity em desperdicio e totalizarPorUnidade', () {
      for (final invalido in [double.nan, double.infinity]) {
        expect(
          () => desvioDose(invalido, 1),
          throwsA(isA<DesperdicioException>()),
        );
        expect(
          () => desvioDose(1, invalido),
          throwsA(isA<DesperdicioException>()),
        );
        expect(
          () => percentualDesperdicio(invalido, 1),
          throwsA(isA<DesperdicioException>()),
        );
        expect(
          () => quantidadeAComprar(invalido),
          throwsA(isA<DesperdicioException>()),
        );
        expect(
          () => quantidadeAComprar(10, fator: invalido),
          throwsA(isA<DesperdicioException>()),
        );
        expect(
          () => quantidadeDesperdicadaNaArea(invalido, 1, 2),
          throwsA(isA<DesperdicioException>()),
        );
        expect(
          () => totalizarPorUnidade([
            DoseNaArea(
              areaHa: 2,
              dosePrevista: 1,
              doseRealizada: invalido,
              unidade: 'L/ha',
            ),
          ]),
          throwsA(isA<DesperdicioException>()),
        );
      }
    });

    test(
      'avaliarCapacidade e viagensNecessarias concordam em 0.1 + 0.2 vs 0.3',
      () {
        final volume = 0.1 + 0.2;
        expect(
          avaliarCapacidade(volume, 0.3),
          ResultadoCapacidade.dentroDaCapacidade,
        );
        expect(viagensNecessarias(volume, 0.3), 1);
        expect(quantidadeDesperdicadaNaArea(2.0, 0.3, 0.2), 0.0);
        expect(quantidadeDesperdicadaNaArea(2.0, 0.3, 0.4), closeTo(0.2, 1e-9));
      },
    );
  });
}
