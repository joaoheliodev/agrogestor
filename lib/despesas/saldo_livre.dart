/// Quanto do dinheiro que está no banco ainda é da fazenda: o saldo menos os
/// cheques que alguém ainda vai descontar.
library;

import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Com mais dias que isto o saldo é velho demais para confiar.
const int diasDeSaldoVelho = 7;

class SaldoLivre {
  /// O último saldo conhecido (a soma das contas do banco) e de que dia ele é.
  /// Null quando ninguém disse quanto tem no banco.
  final double? saldo;
  final DateTime? dia;

  /// Pagamentos lançados aqui que saíram do banco depois desse saldo.
  final double saiuDepois;

  /// Cheques entregues que ainda não caíram.
  final double cheques;
  final int quantosCheques;
  final DateTime _hoje;

  const SaldoLivre._({
    required this.saldo,
    required this.dia,
    required this.saiuDepois,
    required this.cheques,
    required this.quantosCheques,
    required this._hoje,
  });

  /// O que sobra quando todos os cheques caírem.
  double? get livre {
    final s = saldo;
    return s == null ? null : centavos(s - saiuDepois - cheques);
  }

  /// Os cheques passam do que tem no banco.
  bool get faltaDinheiro => (livre ?? 0) < 0;

  int? get diasDoSaldo => dia == null ? null : diasEntre(dia!, _hoje);

  bool get saldoVelho => (diasDoSaldo ?? 0) > diasDeSaldoVelho;
}

SaldoLivre saldoLivre(DadosDespesas dados, DateTime hoje) {
  // Uma fazenda pode ter mais de uma conta: vale o último saldo de cada uma.
  final porConta = <String, SaldoDoBanco>{};
  for (final s in dados.saldos) {
    final conta = normalizar(s.contaBanco);
    final atual = porConta[conta];
    if (atual == null || s.data.isAfter(atual.data)) {
      porConta[conta] = s;
    }
  }
  if (porConta.length > 1) {
    // O saldo sem conta foi digitado antes de vir o primeiro extrato, que diz
    // de qual conta é: somar os dois contaria o mesmo dinheiro duas vezes.
    porConta.remove('');
  }
  DateTime? dia;
  double? saldo;
  for (final s in porConta.values) {
    saldo = (saldo ?? 0) + s.valor;
    if (dia == null || s.data.isAfter(dia)) {
      dia = s.data;
    }
  }

  final cheques = chequesAguardando(dados, hoje);
  var depois = 0.0;
  for (final p in dados.pagamentos) {
    final saiu = p.saiuDoBanco;
    if (dia != null &&
        saiu != null &&
        p.forma.saiNoExtrato &&
        !p.conferidoNoBanco &&
        diasEntre(dia, saiu) > 0 &&
        diasEntre(saiu, hoje) >= 0) {
      depois += p.valor;
    }
  }
  return SaldoLivre._(
    saldo: saldo == null ? null : centavos(saldo),
    dia: dia,
    saiuDepois: centavos(depois),
    cheques: centavos(cheques.fold(0.0, (soma, c) => soma + c.valor)),
    quantosCheques: cheques.length,
    hoje: hoje,
  );
}
