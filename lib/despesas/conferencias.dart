/// O que todo lançamento de dinheiro confere antes de gravar.
library;

import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/logica/retrato.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// O [texto] sem espaço nas pontas. Recusa se passar do tamanho da coluna.
String textoAte(String texto, String campo, int maximo) =>
    dentroDoLimite(texto.trim(), campo, maximo)!;

/// Como [textoAte], mas não aceita vazio.
String textoCheioAte(String texto, String campo, int maximo) =>
    textoAte(textoObrigatorio(texto, campo), campo, maximo);

/// Se o dinheiro cabe na coluna do banco (`DECIMAL(14,2)`).
bool valorPossivel(double valor) => valor.abs() < 1e12;

/// Recusa valor zerado, negativo ou grande demais ([valorPossivel]).
void exigirPositivo(double valor, String campo) {
  if (!valor.isFinite || centavos(valor) <= 0) {
    throw DadoInvalidoException(campo, 'deve ser maior que zero');
  }
  if (!valorPossivel(valor)) {
    throw DadoInvalidoException(campo, 'é grande demais');
  }
}

/// Recusa um ano que só pode ser erro de digitação.
void exigirAnoPossivel(DateTime? dia, String campo) {
  if (dia != null && !anoPossivel(dia.year)) {
    throw DadoInvalidoException(campo, 'confira o ano (${dia.year})');
  }
}

/// Para e pergunta quando há [avisos], a não ser que a pessoa já tenha
/// [confirmado].
void perguntarSeEstranho(String campo, List<String> avisos, bool confirmado) {
  if (avisos.isNotEmpty && !confirmado) {
    throw ValorForaDoComumException(campo, avisos.join(' '));
  }
}

/// Recusa quando o registro já não é o que a tela mostrava: ir em frente
/// desfaria, sem ninguém ver, o que outra pessoa mudou no meio.
///
/// [visto] é o retrato que a tela mandou de volta (null se não veio de uma
/// tela), e [agora], o do registro como está.
void exigirComoVisto(String? visto, String agora, String campo) {
  if (visto != null && visto != agora) {
    throw DadoInvalidoException(
      campo,
      'alguém mudou depois que você abriu a tela, e nada foi feito. Confira '
      'como está agora e faça de novo',
    );
  }
}

/// O que a tela mostra de um gasto. Com [pagamentos], é o que sai junto quando
/// ele é apagado.
String retratoDoGasto(
  ContaDoMes g, {
  Iterable<Pagamento> pagamentos = const [],
}) => retrato([
  g.conta,
  g.mes.iso,
  g.descricao,
  centavos(g.valor),
  _dia(g.data),
  _dia(g.vencimento),
  ...[for (final p in g.pessoas) p.idPessoa]..sort(),
  g.naoIdentificado,
  g.explicacao,
  g.observacao,
  ...[...pagamentos.map(retratoDoPagamento)]..sort(),
]);

/// O que a tela mostra de um pagamento.
String retratoDoPagamento(Pagamento p) => retrato([
  p.forma.name,
  centavos(p.valor),
  _dia(p.data),
  p.numeroCheque,
  p.chequeBanco,
  _dia(p.bomPara),
  _dia(p.dataDesconto),
  p.quemRecebeu,
  p.observacao,
]);

String _dia(DateTime? dia) => dia == null ? '' : dataIso(dia);

/// Um tipo de gasto novo, com o nome conferido.
ContaDespesa tipoNovo(
  DadosDespesas dados,
  String nome, {
  TipoConta tipo = TipoConta.variavel,
  String observacao = '',
}) {
  final novo = ContaDespesa(
    nome: textoCheioAte(nome, 'nome do tipo de gasto', 80),
    tipo: tipo,
    observacao: textoAte(observacao, 'observação', 255),
  );
  final existente = dados.conta(novo.nome);
  if (existente != null) {
    throw DadoInvalidoException(
      'tipo de gasto',
      'já existe "${existente.nome}"',
    );
  }
  return novo;
}

/// O que impede gravar no banco: gasto sem tipo no cadastro, pagamento sem
/// gasto, saída do banco que não existe ou nome repetido.
List<String> ligacoesQueFaltam(DadosDespesas dados) {
  final indice = dados.indice;
  final faltam = <String>[];
  void conferirConta(String conta) {
    if (indice.conta(conta) == null) {
      faltam.add('conta "$conta" no cadastro');
    }
  }

  final vistos = <ChaveGasto>{};
  for (final g in dados.contasDoMes) {
    conferirConta(g.conta);
    if (!vistos.add(indice.chave(g.conta, g.mes, g.numero))) {
      faltam.add('"${g.chave}" aparece duas vezes em Contas do mês');
    }
  }
  final saidas = {for (final s in dados.saidasDoBanco) s.chave};
  for (final p in dados.pagamentos) {
    if (indice.gastoDe(p) == null) {
      faltam.add('"${p.chave}" em Contas do mês');
    }
    if (p.saidaDoBanco != null && !saidas.contains(p.saidaDoBanco)) {
      faltam.add('a saída do banco do pagamento de "${p.chave}"');
    }
  }
  for (final f in dados.valoresFixos) {
    conferirConta(f.conta);
  }
  for (final e in dados.explicacoesFixos) {
    conferirConta(e.conta);
  }
  final nomes = <String>{};
  for (final c in dados.contas) {
    if (!nomes.add(normalizar(c.nome))) {
      faltam.add('conta "${c.nome}" repetida no cadastro');
    }
  }
  return faltam.toSet().toList();
}
