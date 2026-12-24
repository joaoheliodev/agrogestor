/// Leitura e escrita dos CSVs das abas da planilha "Controle de despesas da
/// fazenda" (Arquivo > Fazer download > CSV, uma aba por vez).
///
/// As colunas são achadas pelo nome do cabeçalho, não pela posição, e as
/// colunas "(automático)" são ignoradas na leitura.
library;

import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/despesas/conferencias.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart' show lerCsv;
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// As abas da planilha que guardam dados.
enum AbaDespesas {
  cadastro('Cadastro de contas'),
  contasDoMes('Contas do mês'),
  pagamentos('Pagamentos');

  final String titulo;

  const AbaDespesas(this.titulo);
}

/// Cabeçalho da aba "Cadastro de contas".
const List<String> cabecalhoCadastro = [
  'Nome da conta',
  'Tipo',
  'Ainda em uso?',
  'Observação',
];

/// Cabeçalho da aba "Contas do mês", na ordem da planilha.
const List<String> cabecalhoContasDoMes = [
  'Conta e mês (automático)',
  'Qual conta?',
  'Mês da conta',
  'Valor da conta (R\$)',
  'Vence em',
  'Tipo (automático)',
  'Já pago (automático)',
  'Falta pagar (automático)',
  'Situação (automático)',
  'Aviso (automático)',
  'Observação',
];

/// Cabeçalho da aba "Pagamentos", na ordem da planilha.
const List<String> cabecalhoPagamentos = [
  'Qual conta está pagando?',
  'Como pagou?',
  'Valor pago (R\$)',
  'Data do pagamento (ou da entrega do cheque)',
  'Nº do cheque',
  'Quem recebeu o cheque',
  'Dia em que o cheque foi descontado',
  'Mês em que saiu do banco (automático)',
  'Situação (automático)',
  'Aviso (automático)',
  'Dias com o cheque (automático)',
  'Conta (automático)',
  'Tipo (automático)',
  'Observação',
];

/// As colunas que precisam estar no cabeçalho para reconhecer cada aba.
const Map<AbaDespesas, List<String>> _colunasQueIdentificam = {
  AbaDespesas.cadastro: ['Nome da conta', 'Tipo'],
  AbaDespesas.contasDoMes: ['Qual conta?', 'Mês da conta'],
  AbaDespesas.pagamentos: ['Qual conta está pagando?', 'Como pagou?'],
};

/// O que saiu de um CSV: de que aba ele é, o que foi lido e os avisos.
class LeituraDespesas {
  final AbaDespesas aba;
  final List<ContaDespesa> contas;
  final List<ContaDoMes> contasDoMes;
  final List<Pagamento> pagamentos;
  final int linhasVazias;
  final List<String> avisos;

  const LeituraDespesas(
    this.aba, {
    this.contas = const [],
    this.contasDoMes = const [],
    this.pagamentos = const [],
    this.linhasVazias = 0,
    this.avisos = const [],
  });

  int get linhas => switch (aba) {
    AbaDespesas.cadastro => contas.length,
    AbaDespesas.contasDoMes => contasDoMes.length,
    AbaDespesas.pagamentos => pagamentos.length,
  };
}

/// Lê "TRUE", "VERDADEIRO", "sim", "x"... Vazio vale [padrao].
bool? lerSimNaoPlanilha(String texto, {bool padrao = true}) {
  final t = normalizar(texto);
  if (t.isEmpty) {
    return padrao;
  }
  if (const {'TRUE', 'VERDADEIRO', 'SIM', 'S', 'X', '1'}.contains(t)) {
    return true;
  }
  if (const {'FALSE', 'FALSO', 'NAO', 'N', '0'}.contains(t)) {
    return false;
  }
  return null;
}

/// Lê um CSV de qualquer uma das três abas e descobre de qual aba ele é pelo
/// cabeçalho. Lança [FormatException] se não reconhecer.
LeituraDespesas lerAbaDespesas(String texto) {
  final linhas = lerCsv(texto);
  for (var i = 0; i < linhas.length && i < 10; i++) {
    final nomes = [for (final c in linhas[i]) normalizar(c)];
    for (final e in _colunasQueIdentificam.entries) {
      if (e.value.every((c) => nomes.contains(normalizar(c)))) {
        final pos = <String, int>{
          for (var j = 0; j < nomes.length; j++)
            if (nomes[j].isNotEmpty) nomes[j]: j,
        };
        return _lerLinhas(e.key, linhas.sublist(i + 1), i + 2, pos);
      }
    }
  }
  throw const FormatException(
    'Não reconheci a aba. O CSV precisa ser de "Cadastro de contas", '
    '"Contas do mês" ou "Pagamentos", com o cabeçalho na primeira linha.',
  );
}

LeituraDespesas _lerLinhas(
  AbaDespesas aba,
  List<List<String>> linhas,
  int primeiraLinha,
  Map<String, int> pos,
) {
  final avisos = <String>[];
  final contas = <ContaDespesa>[];
  final contasDoMes = <ContaDoMes>[];
  final pagamentos = <Pagamento>[];
  var vazias = 0;
  for (var i = 0; i < linhas.length; i++) {
    final linha = linhas[i];
    final numero = primeiraLinha + i;
    String campo(String coluna) {
      final j = pos[normalizar(coluna)];
      return j == null || j >= linha.length ? '' : linha[j].trim();
    }

    // As colunas automáticas aparecem mesmo em linha sem dado (fórmula com
    // resultado vazio ou "✓ OK"), então "vazia" olha só as de entrada.
    final entrada = switch (aba) {
      AbaDespesas.cadastro => cabecalhoCadastro,
      AbaDespesas.contasDoMes => cabecalhoContasDoMes,
      AbaDespesas.pagamentos => cabecalhoPagamentos,
    }.where((c) => !c.contains('(automático)'));
    if (entrada.every((c) => campo(c).isEmpty)) {
      vazias++;
      continue;
    }
    void avisar(String texto) => avisos.add('Linha $numero: $texto');

    /// O texto da [coluna], ou [escrito], no tamanho que cabe no banco.
    String ate(int maximo, String coluna, [String? escrito]) {
      final texto = escrito ?? campo(coluna);
      final letras = texto.runes;
      if (letras.length <= maximo) {
        return texto;
      }
      avisar('$coluna ${entreAspas(texto)}: comprido demais, ficou o começo.');
      return String.fromCharCodes(letras.take(maximo)).trimRight();
    }

    DateTime? data(String coluna) {
      final bruto = campo(coluna);
      final d = lerDataBr(bruto);
      if (bruto.isNotEmpty && d == null) {
        avisar('$coluna "$bruto" não é uma data (use dia/mês/ano).');
      }
      return d;
    }

    switch (aba) {
      case AbaDespesas.cadastro:
        final nome = ate(80, 'Nome da conta');
        if (nome.isEmpty) {
          avisar('sem "Nome da conta", pulada.');
          continue;
        }
        final tipoTexto = campo('Tipo');
        final tipo = TipoConta.ler(tipoTexto);
        if (tipo == null) {
          avisar(
            '$nome: tipo "$tipoTexto" não é Fixa nem Variável (usei Variável).',
          );
        }
        final usoTexto = campo('Ainda em uso?');
        final uso = lerSimNaoPlanilha(usoTexto);
        if (uso == null) {
          avisar('$nome: "Ainda em uso?" = "$usoTexto" (usei sim).');
        }
        contas.add(
          ContaDespesa(
            nome: nome,
            tipo: tipo ?? TipoConta.variavel,
            emUso: uso ?? true,
            observacao: ate(255, 'Observação'),
          ),
        );
      case AbaDespesas.contasDoMes:
        final conta = ate(80, 'Qual conta?');
        final mesTexto = campo('Mês da conta');
        final mes = Competencia.ler(mesTexto);
        final valorTexto = campo('Valor da conta (R\$)');
        final valor = lerValorBr(valorTexto);
        if (conta.isEmpty ||
            mes == null ||
            valor == null ||
            valor < 0 ||
            !valorPossivel(valor)) {
          avisar(
            'conta "$conta", mês "$mesTexto", valor ${entreAspas(valorTexto)}: '
            'falta algum desses ou não deu para ler, pulada.',
          );
          continue;
        }
        contasDoMes.add(
          ContaDoMes(
            conta: conta,
            mes: mes,
            valor: valor,
            vencimento: data('Vence em'),
            observacao: ate(255, 'Observação'),
            origem: OrigemGasto.planilha,
          ),
        );
      case AbaDespesas.pagamentos:
        final chaveTexto = campo('Qual conta está pagando?');
        final chave = lerChaveDaConta(chaveTexto);
        final formaTexto = campo('Como pagou?');
        final forma = FormaPagamento.ler(formaTexto);
        final valorTexto = campo('Valor pago (R\$)');
        final valor = lerValorBr(valorTexto);
        if (chave == null) {
          avisar(
            'conta "$chaveTexto" não está no formato "Conta | AAAA-MM", '
            'pulada.',
          );
          continue;
        }
        if (forma == null ||
            valor == null ||
            valor < 0 ||
            !valorPossivel(valor)) {
          avisar(
            '${chave.$1}: forma "$formaTexto" ou valor '
            '${entreAspas(valorTexto)} não deu para ler, pulada.',
          );
          continue;
        }
        pagamentos.add(
          Pagamento(
            conta: ate(80, 'Qual conta está pagando?', chave.$1),
            mesDaConta: chave.$2,
            forma: forma,
            valor: valor,
            data: data('Data do pagamento (ou da entrega do cheque)'),
            numeroCheque: ate(20, 'Nº do cheque'),
            quemRecebeu: ate(120, 'Quem recebeu o cheque'),
            dataDesconto: data('Dia em que o cheque foi descontado'),
            observacao: ate(255, 'Observação'),
          ),
        );
    }
  }
  return LeituraDespesas(
    aba,
    contas: contas,
    contasDoMes: contasDoMes,
    pagamentos: pagamentos,
    linhasVazias: vazias,
    avisos: avisos,
  );
}

/// Põe aspas no campo se ele tiver vírgula, aspas ou quebra de linha.
String _campoCsv(String valor) {
  if (valor.contains(',') ||
      valor.contains('"') ||
      valor.contains('\n') ||
      valor.contains(';')) {
    return '"${valor.replaceAll('"', '""')}"';
  }
  return valor;
}

String _montar(List<String> cabecalho, List<List<String>> linhas) {
  final saida = StringBuffer()..writeln(cabecalho.map(_campoCsv).join(','));
  for (final l in linhas) {
    saida.writeln(l.map(_campoCsv).join(','));
  }
  return saida.toString();
}

String _data(DateTime? d) => d == null ? '' : dataBr(d);

/// CSV da aba "Cadastro de contas", na ordem do nome.
String escreverCadastro(DadosDespesas dados) {
  return _montar(cabecalhoCadastro, [
    for (final c in dados.contasPorNome)
      [c.nome, c.tipo.texto, c.emUso ? 'TRUE' : 'FALSE', c.observacao],
  ]);
}

/// CSV da aba "Contas do mês", com as colunas automáticas já calculadas
/// (servem para conferir; na planilha elas são fórmulas).
///
/// A planilha só aceita uma linha por conta e mês, então os gastos do mesmo
/// tipo no mesmo mês saem somados. Vem na ordem do mês e da conta.
String escreverContasDoMes(DadosDespesas dados, DateTime hoje) {
  final indice = dados.indice;
  final grupos = <(String, Competencia), List<SituacaoConta>>{};
  for (final s in situacaoDeTodos(dados, hoje, indice: indice)) {
    (grupos[(indice.nome(s.conta.conta), s.conta.mes)] ??= []).add(s);
  }
  final emOrdem = grupos.entries.toList()
    ..sort((a, b) {
      final porMes = a.key.$2.compareTo(b.key.$2);
      return porMes != 0 ? porMes : a.key.$1.compareTo(b.key.$1);
    });
  return _montar(cabecalhoContasDoMes, [
    for (final MapEntry(value: grupo) in emOrdem)
      () {
        double somar(double Function(SituacaoConta) de) =>
            centavos(grupo.fold(0.0, (soma, s) => soma + de(s)));
        final primeiro = grupo.first;
        final pior = grupo.reduce(
          (a, b) => _gravidade(b.estado) > _gravidade(a.estado) ? b : a,
        );
        final avisos = {
          for (final s in grupo)
            if (s.aviso.isNotEmpty) s.aviso,
        };
        return [
          primeiro.conta.chave,
          primeiro.conta.conta,
          primeiro.conta.mes.curto,
          reais(somar((s) => s.conta.valor)),
          _data(pior.conta.vencimento ?? primeiro.conta.vencimento),
          primeiro.tipo?.texto ?? '',
          reais(somar((s) => s.pago)),
          reais(somar((s) => s.falta)),
          pior.estado.texto,
          avisos.isEmpty ? 'OK' : avisos.join('; '),
          _observacaoDoGrupo(grupo),
        ];
      }(),
  ]);
}

/// Qual situação mostrar quando os gastos somados têm situações diferentes: a
/// que mais precisa de atenção.
int _gravidade(EstadoConta estado) => switch (estado) {
  EstadoConta.paga => 0,
  EstadoConta.aberta => 1,
  EstadoConta.parcial => 2,
  EstadoConta.pagaAMais => 3,
  EstadoConta.vencida => 4,
};

String _observacaoDoGrupo(List<SituacaoConta> grupo) {
  final textos = {
    for (final s in grupo)
      for (final t in [s.conta.descricao, s.conta.observacao])
        if (t.isNotEmpty) t,
  }.join('; ');
  return textos.length <= 250 ? textos : '${textos.substring(0, 247)}...';
}

/// CSV da aba "Pagamentos", com as colunas automáticas já calculadas, na ordem
/// do dia. Os que estão sem data vêm primeiro.
String escreverPagamentos(DadosDespesas dados, DateTime hoje) {
  final indice = dados.indice;
  final repetidos = <String>{};
  final vistos = <String>{};
  for (final p in dados.pagamentos) {
    final n = p.numeroCheque.trim();
    if (p.eCheque && n.isNotEmpty && !vistos.add(n)) {
      repetidos.add(n);
    }
  }
  final emOrdem = dados.pagamentos.indexed.toList()
    ..sort((a, b) {
      final porDia = (a.$2.data ?? DateTime(0)).compareTo(
        b.$2.data ?? DateTime(0),
      );
      return porDia != 0 ? porDia : a.$1.compareTo(b.$1);
    });
  return _montar(cabecalhoPagamentos, [
    for (final (_, p) in emOrdem)
      () {
        final saiu = p.saiuDoBanco;
        final dias = diasComCheque(p, hoje);
        final avisos = [
          if (indice.gastoDe(p) == null) 'conta não está em Contas do mês',
          if (repetidos.contains(p.numeroCheque.trim())) 'nº repetido',
        ];
        return [
          p.chave,
          p.forma.texto,
          reais(p.valor),
          _data(p.data),
          p.numeroCheque,
          p.quemRecebeu,
          _data(p.dataDesconto),
          saiu == null ? '' : Competencia.de(saiu).curto,
          situacaoDoPagamento(p),
          avisos.isEmpty ? 'OK' : avisos.join('; '),
          dias == null ? '' : '$dias',
          p.conta,
          indice.conta(p.conta)?.tipo.texto ?? '',
          p.observacao,
        ];
      }(),
  ]);
}
