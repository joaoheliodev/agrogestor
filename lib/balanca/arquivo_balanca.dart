/// O arquivo que a balança exporta: uma linha para cada pesagem
/// (docs/colheita/balanca.md).
library;

import 'dart:convert';

import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/servicos/servico.dart' show conferirProducao;

/// Uma pessoa como a balança conhece: o código e o nome.
typedef PessoaNaBalanca = ({String codigo, String nome});

/// Um talhão como a balança conhece: "Usuario N" e o nome cortado.
typedef TalhaoNaBalanca = ({String usuario, String nome});

/// O que identifica uma pesagem: a mesma, exportada de novo, não entra duas
/// vezes.
typedef ChaveDaPesagem = ({DateTime quando, int numero});

/// Tamanho de cada texto no banco (`pesagem_balanca`).
const letrasDoCodigo = 20;
const letrasDoNomeNaBalanca = 80;

/// Uma pesagem, como veio na linha [linha] do arquivo.
class Pesagem {
  final int linha;

  /// Dia e hora da balança (hora local, sem fuso).
  final DateTime quando;

  /// Número da pesagem na balança.
  final int numero;
  final String codigoPessoa;
  final String nomePessoa;

  /// "Usuario N" e o nome do talhão, cortado em 15 letras.
  final String usuario;
  final String nomeTalhao;
  final double brutoKg;
  final double liquidoKg;
  final double taraKg;

  /// Quanto pesava 1 alqueire nesta pesagem.
  final double pesoAlqueireKg;

  const Pesagem({
    required this.linha,
    required this.quando,
    required this.numero,
    required this.codigoPessoa,
    required this.nomePessoa,
    required this.usuario,
    required this.nomeTalhao,
    required this.brutoKg,
    required this.liquidoKg,
    required this.taraKg,
    required this.pesoAlqueireKg,
  });

  /// O dia da pesagem, sem a hora.
  DateTime get dia => DateTime(quando.year, quando.month, quando.day);

  ChaveDaPesagem get chave => (quando: quando, numero: numero);
  PessoaNaBalanca get pessoa => (codigo: codigoPessoa, nome: nomePessoa);
  TalhaoNaBalanca get talhao => (usuario: usuario, nome: nomeTalhao);

  /// Tudo o que a balança escreveu é igual em [outra], na linha que for.
  bool mesmosDados(Pesagem outra) => _dados == outra._dados;

  Object get _dados =>
      (chave, pessoa, talhao, brutoKg, liquidoKg, taraKg, pesoAlqueireKg);
}

/// Uma linha que não deu para ler. O [motivo] não repete o que está escrito
/// nela, que pode ter o nome de uma pessoa.
typedef LinhaRecusada = ({int linha, String motivo});

/// Um arquivo lido.
class ArquivoBalanca {
  final List<Pesagem> pesagens;
  final List<LinhaRecusada> recusadas;

  const ArquivoBalanca({required this.pesagens, required this.recusadas});
}

/// Lê o [conteudo] do arquivo. Lança [FormatException] quando não é um arquivo
/// da balança; linha ruim no meio de um arquivo bom vai para as recusadas.
///
/// A balança não põe nada entre aspas, e cada linha é lida sozinha: um apelido
/// com uma aspa só não pode engolir as linhas de baixo.
ArquivoBalanca lerArquivoBalanca(String conteudo) {
  final recusadas = <LinhaRecusada>[];
  final lidas = <ChaveDaPesagem, List<Pesagem>>{};
  final linhas = const LineSplitter().convert(
    conteudo.startsWith('\uFEFF') ? conteudo.substring(1) : conteudo,
  );
  for (final (i, escrita) in linhas.indexed) {
    if (escrita.trim().isEmpty) {
      continue;
    }
    try {
      final pesagem = _lerLinha(i + 1, escrita.split(';'));
      lidas.putIfAbsent(pesagem.chave, () => []).add(pesagem);
    } on DadoInvalidoException catch (e) {
      recusadas.add((linha: i + 1, motivo: e.frase));
    }
  }
  final pesagens = <Pesagem>[];
  for (final iguais in lidas.values) {
    final primeira = iguais.first;
    final outra = iguais.where((p) => !p.mesmosDados(primeira)).firstOrNull;
    if (outra == null) {
      pesagens.add(primeira);
      continue;
    }
    for (final p in iguais) {
      final par = p.mesmosDados(primeira) ? outra : primeira;
      recusadas.add((
        linha: p.linha,
        motivo:
            'Pesagem: a linha ${par.linha} tem a mesma hora e o mesmo número, '
            'com outros dados',
      ));
    }
  }
  recusadas.sort((a, b) => a.linha.compareTo(b.linha));
  if (pesagens.isEmpty) {
    throw FormatException(
      [
        'Não achei nenhuma pesagem nesse arquivo.',
        if (recusadas.firstOrNull case final r?)
          'Linha ${r.linha}: ${r.motivo}.',
        'Mande o .csv do jeito que a balança exportou, sem abrir e salvar em '
            'outro programa.',
      ].join(' '),
    );
  }
  _conferirQuantos({for (final p in pesagens) p.pessoa}.length, 'pessoas');
  _conferirQuantos({for (final p in pesagens) p.talhao}.length, 'talhões');
  return ArquivoBalanca(pesagens: pesagens, recusadas: recusadas);
}

/// Mais nomes do que isto num arquivo só não é a balança desta fazenda, e a
/// tela que pergunta quem é cada um não abriria.
const _nomesDemais = 300;

void _conferirQuantos(int quantos, String oQue) {
  if (quantos > _nomesDemais) {
    throw FormatException(
      'Esse arquivo tem $quantos $oQue diferentes, mais do que uma colheita '
      'tem. Confira se ele é mesmo o da balança.',
    );
  }
}

const _colunas = 12;

Pesagem _lerLinha(int linha, List<String> campos) {
  if (campos.length != _colunas) {
    throw DadoInvalidoException(
      'colunas',
      'tem ${campos.length}, e a balança escreve $_colunas',
    );
  }
  final [
    dia,
    hora,
    codigo,
    nome,
    bruto,
    liquido,
    tara,
    unidade,
    numero,
    usuario,
    talhao,
    alqueire,
  ] = campos;
  final pesagem = Pesagem(
    linha: linha,
    quando: _quando(dia, hora),
    numero: _numeroDaPesagem(numero.trim()),
    codigoPessoa: _texto(codigo, 'código da pessoa', letrasDoCodigo),
    nomePessoa: _texto(nome, 'nome da pessoa', letrasDoNomeNaBalanca),
    usuario: _texto(usuario, 'usuário', letrasDoNomeNaBalanca),
    nomeTalhao: _texto(talhao, 'talhão', letrasDoNomeNaBalanca),
    brutoKg: _numero(bruto, 'peso bruto'),
    liquidoKg: _numero(liquido, 'peso líquido'),
    taraKg: _numero(tara, 'tara'),
    pesoAlqueireKg: _numero(alqueire, 'peso do alqueire'),
  );
  if (unidade.trim().toLowerCase() != 'kg') {
    throw DadoInvalidoException('unidade', 'não é kg');
  }
  conferirProducao(pesagem.liquidoKg, 'peso líquido');
  conferirProducao(pesagem.brutoKg, 'peso bruto');
  final sobra =
      centesimos(pesagem.brutoKg) -
      centesimos(pesagem.taraKg) -
      centesimos(pesagem.liquidoKg);
  if (sobra.abs() > 1) {
    throw DadoInvalidoException('pesos', 'bruto menos tara não dá o líquido');
  }
  // O mesmo limite de Peso e valor, e o que cabe no banco.
  if (pesagem.pesoAlqueireKg < 1 || pesagem.pesoAlqueireKg > 9999.99) {
    throw DadoInvalidoException('peso do alqueire', 'não pode ser esse número');
  }
  return pesagem;
}

DateTime _quando(String dia, String hora) {
  final data = lerDataBr(dia);
  if (data == null) {
    throw DadoInvalidoException('dia', 'essa data não existe');
  }
  final partes = _hora.firstMatch(hora.trim());
  final [h, min, s] = [
    for (var i = 1; i <= 3; i++) int.parse(partes?.group(i) ?? '99'),
  ];
  if (h > 23 || min > 59 || s > 59) {
    throw DadoInvalidoException('hora', 'essa hora não existe');
  }
  return DateTime(data.year, data.month, data.day, h, min, s);
}

final _hora = RegExp(r'^(\d{1,2}):(\d{2}):(\d{2})$');

/// Até 9 dígitos, o que cabe numa coluna INT.
final _inteiro = RegExp(r'^\d{1,9}$');

int _numeroDaPesagem(String escrito) => _inteiro.hasMatch(escrito)
    ? int.parse(escrito)
    : throw DadoInvalidoException('número da pesagem', 'não é um número');

String _texto(String escrito, String campo, int maximo) =>
    dentroDoLimite(textoObrigatorio(escrito, campo), campo, maximo)!;

final _decimal = RegExp(r'^\d{1,12}(\.\d+)?$');

/// Um peso como a balança escreve: com vírgula, ela é a decimal e o ponto é
/// milhar; sem vírgula, o ponto é a decimal. O `lerValorBr` da planilha não
/// serve, porque lê a tara "2.500" como dois mil e quinhentos.
double _numero(String escrito, String campo) {
  final limpo = escrito.trim();
  final emPonto = limpo.contains(',')
      ? limpo.replaceAll('.', '').replaceAll(',', '.')
      : limpo;
  if (!_decimal.hasMatch(emPonto)) {
    throw DadoInvalidoException(campo, 'não é um número');
  }
  return centesimos(double.parse(emPonto)) / 100;
}
