import 'package:caderno_fazenda/campo/receita.dart';
import 'package:caderno_fazenda/colheita/contas_colheita.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/validacoes.dart';
import 'package:caderno_fazenda/servicos/servico.dart' show conferirProducao;

/// Situação de um lançamento que veio do celular.
enum SituacaoLancamento {
  /// Chegou e espera o administrador. Não conta no estoque.
  pendente('pendente'),

  /// Virou aplicação de verdade (tabela `aplicacao`).
  aprovado('aprovado'),

  /// O administrador recusou, com um motivo. Não conta no estoque.
  recusado('recusado');

  /// Texto gravado no banco (coluna `situacao`).
  final String codigo;

  const SituacaoLancamento(this.codigo);

  /// Converte o texto do banco na situação. Lança [DadoInvalidoException].
  static SituacaoLancamento deCodigo(String codigo) {
    for (final s in values) {
      if (s.codigo == codigo.trim().toLowerCase()) {
        return s;
      }
    }
    throw DadoInvalidoException('situação', 'desconhecida: $codigo');
  }
}

/// Maior quantidade aceita num produto (a coluna é DECIMAL(10,3)).
const quantidadeMaxima = 9999999.999;

/// Ano mais antigo aceito numa data de aplicação.
const anoMinimo = 2000;

/// Deslocamento fixo de Brasília (UTC-3; sem horário de verão).
const deslocamentoBrasilia = Duration(hours: -3);

/// Data/hora civil em Brasília (UTC-3), independente do fuso do servidor.
DateTime agoraEmBrasilia([DateTime? instante]) =>
    (instante ?? DateTime.now()).toUtc().add(deslocamentoBrasilia);

/// Dia civil atual (00:00) em Brasília (UTC-3).
DateTime hojeEmBrasilia([DateTime? instante]) {
  final b = agoraEmBrasilia(instante);
  return DateTime(b.year, b.month, b.day);
}

/// Lê uma data no formato AAAA-MM-DD, conferindo se o dia existe (30/02 não
/// vira 02/03) e se o ano é de [anoMinimo] em diante. Lança
/// [DadoInvalidoException] com a frase para a tela.
DateTime lerDataIso(String texto) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(texto.trim());
  if (m == null) {
    throw DadoInvalidoException('data', 'use o formato AAAA-MM-DD');
  }
  final ano = int.parse(m.group(1)!);
  final mes = int.parse(m.group(2)!);
  final dia = int.parse(m.group(3)!);
  final data = DateTime(ano, mes, dia);
  if (data.year != ano || data.month != mes || data.day != dia) {
    throw DadoInvalidoException('data', 'o dia $texto não existe');
  }
  if (ano < anoMinimo) {
    throw DadoInvalidoException('data', 'use uma data de $anoMinimo em diante');
  }
  return data;
}

/// Maior texto aceito num campo "Outro" (o que o trabalhador escreve quando
/// a área, o talhão, o trabalho, o equipamento ou a pessoa não está na lista).
const tamanhoMaximoOutro = 120;

String? _outroValido(String? texto, String campo) {
  final t = textoOpcional(texto);
  if (t != null && t.length > tamanhoMaximoOutro) {
    throw DadoInvalidoException(campo, 'use até $tamanhoMaximoOutro letras');
  }
  return t;
}

/// Medidas que o trabalhador pode usar para dizer quanto gastou.
const unidadesDeQuantidade = ['L', 'mL', 'kg', 'g'];

/// Um produto do lançamento: quanto foi gasto no total, do jeito que o
/// trabalhador sabe (ex.: 1,5 L de herbicida na calda toda).
class ItemLancamento {
  /// Insumo do cadastro. Nulo quando o produto ainda não está cadastrado e o
  /// trabalhador escreveu o nome em [produtoOutro].
  final int? insumoId;

  /// Nome escrito pelo trabalhador quando o produto não estava na lista.
  final String? produtoOutro;

  /// Quantidade total gasta, maior que zero.
  final double quantidade;

  /// Uma de [unidadesDeQuantidade].
  final String unidade;

  /// A receita do agrônomo, se o trabalhador escreveu.
  final Receita? receita;

  /// Cria o item. Lança [DadoInvalidoException] para quantidade ou medida
  /// inválida, ou se não houver nem insumo nem nome do produto.
  ItemLancamento({
    required this.insumoId,
    required this.quantidade,
    required this.unidade,
    this.receita,
    String? produtoOutro,
  }) : produtoOutro = textoOpcional(produtoOutro) {
    if (insumoId == null && this.produtoOutro == null) {
      throw DadoInvalidoException('produto', 'escolha um produto da lista');
    }
    if (!quantidade.isFinite || quantidade <= 0) {
      throw DadoInvalidoException('quantidade', 'deve ser maior que zero');
    }
    cabeNaColuna(quantidade, 'quantidade', casas: 3, maximo: quantidadeMaxima);
    if ((this.produtoOutro?.length ?? 0) > 80) {
      throw DadoInvalidoException('nome do produto', 'use até 80 letras');
    }
    if (!unidadesDeQuantidade.contains(unidade)) {
      throw DadoInvalidoException(
        'medida',
        'use ${unidadesDeQuantidade.join(', ')}',
      );
    }
    if (receita != null && receita!.liquido != liquido) {
      throw DadoInvalidoException(
        'receita',
        'use litros ou quilos, igual à quantidade gasta',
      );
    }
  }

  /// Produto líquido vai na calda. O sólido só vai quando a receita diz quanto
  /// pôr na água: o adubo, sem receita, não vai.
  bool get vaiEmCalda => liquido || receita != null;

  /// `true` se a medida é de volume (L ou mL); `false` se é de massa.
  bool get liquido => unidade == 'L' || unidade == 'mL';

  /// A quantidade em L (líquido) ou kg (sólido).
  double get quantidadeBase =>
      (unidade == 'mL' || unidade == 'g') ? quantidade / 1000 : quantidade;
}

/// Maior quantidade de pessoas aceita num lançamento de campo. Na colheita
/// uma turma passa fácil de 60.
const maximoPessoasLancamento = 200;

/// Uma pessoa que trabalhou no serviço e, opcionalmente, quanto ela fez.
class PessoaLancamento {
  /// Id em `pessoa_equipe`. Nulo quando veio como "Outra pessoa" ([nomeOutro]).
  final int? pessoaId;

  /// Nome escrito pelo trabalhador quando a pessoa não está na equipe.
  final String? nomeOutro;

  /// Produção individual (opcional). Quando preenchida: > 0 e <= 1.000.000.
  final double? quantidade;

  /// Colheita: quilos que a balança marcou, no lugar da [quantidade] em
  /// alqueires.
  final double? pesoKg;

  PessoaLancamento({
    this.pessoaId,
    String? nomeOutro,
    this.quantidade,
    this.pesoKg,
  }) : nomeOutro = textoOpcional(nomeOutro) {
    final temId = pessoaId != null;
    final temOutro = this.nomeOutro != null;
    if (temId == temOutro) {
      throw DadoInvalidoException(
        'pessoas',
        'informe a pessoa da equipe ou o nome de outra pessoa',
      );
    }
    if (pessoaId != null && pessoaId! <= 0) {
      throw DadoInvalidoException('pessoas', 'pessoa inválida');
    }
    if ((this.nomeOutro?.length ?? 0) > 80) {
      throw DadoInvalidoException('nome da pessoa', 'use até 80 letras');
    }
    conferirProducao(quantidade, 'quantidade');
    conferirProducao(pesoKg, 'quilos');
  }

  /// `true` quando há produção anotada, na medida do serviço ou em quilos.
  bool get temProducao => quantidade != null || pesoKg != null;
}

/// Na colheita, ou todo mundo está em alqueires ou todo mundo em quilos: a
/// conta e o total são de uma medida só.
void conferirUmaMedidaSo(Iterable<PessoaLancamento> pessoas) {
  if (pessoas.any((p) => p.pesoKg != null) &&
      pessoas.any((p) => p.quantidade != null)) {
    throw DadoInvalidoException(
      'colheita',
      'anote todo mundo em alqueires ou todo mundo em quilos',
    );
  }
}

/// Quantas fotos cabem em cada anotação.
const int maximoDeFotos = 3;

/// Uma aplicação ou serviço anotado no celular, esperando aprovação (tabela
/// `lancamento_campo`).
///
/// Fica separada das tabelas `aplicacao` e `servico` de propósito: estoque,
/// desperdício e consultas só leem registros aprovados. Ao aprovar,
/// [aplicacaoId] guarda a aplicação criada (quando usa produto).
class LancamentoCampo extends Entidade {
  /// Código gerado no celular. Se o envio cair e for repetido, o servidor
  /// reconhece o código e não grava duas vezes.
  final String codigo;

  /// Quem enviou.
  final int usuarioId;

  /// Dia da aplicação, sem horário.
  final DateTime data;

  /// Área escolhida no celular. Nula quando os talhões são de áreas
  /// diferentes, quando o trabalhador escolheu "Outra"
  /// e escreveu o nome em [areaOutro] (ou em lançamentos antigos).
  final int? areaId;

  /// Nome da área escrito pelo trabalhador quando ela não estava na lista.
  final String? areaOutro;

  /// Tipo de trabalho (pulverização, adubação...). Nulo quando veio como
  /// "Outro" ([operacaoOutro]).
  final int? operacaoId;

  /// Trabalho escrito pelo trabalhador quando não estava na lista.
  final String? operacaoOutro;

  /// Equipamentos (aplicadores) usados na operação. Pode ficar vazio só se
  /// o trabalhador escreveu um equipamento fora da lista em [aplicadorOutro].
  final List<int> aplicadorIds;

  /// Equipamento escrito pelo trabalhador quando não estava na lista.
  final String? aplicadorOutro;

  /// Primeiro equipamento da lista, ou nulo se todos vieram como "Outro".
  int? get aplicadorId => aplicadorIds.isEmpty ? null : aplicadorIds.first;

  /// Talhões onde aplicou. Pode ficar vazio só se o trabalhador escreveu um
  /// talhão fora da lista em [talhaoOutro].
  final List<int> talhaoIds;

  /// Talhão escrito pelo trabalhador quando não estava na lista.
  final String? talhaoOutro;

  /// Pessoas que aplicaram junto (usuários do celular). Sempre inclui quem
  /// enviou ([usuarioId]).
  final List<int> trabalhadorIds;

  /// Nome de quem aplicou junto e não tem cadastro no celular (formato antigo).
  final String? trabalhadorOutro;

  /// Quem trabalhou e quanto fez (formato novo). Vazio no formato antigo.
  final List<PessoaLancamento> pessoas;

  /// Medida de produção quando o trabalho veio como "Outro" ([operacaoOutro]).
  final String? unidadeProducaoOutro;

  /// Produtos e quanto foi gasto (exigido em serviço com produto e no formato antigo).
  final List<ItemLancamento> itens;

  /// O código de cada foto que o celular ainda vai mandar. Só a anotação que
  /// acabou de chegar tem: depois, as fotos são lidas à parte.
  final List<String> codigosFotos;

  /// Quantas bombas ou tanques foram usados, se o trabalhador informou.
  final double? tanques;

  /// Litros de calda ao todo, água mais produto, se o trabalhador informou.
  final double? caldaTotalL;

  /// Horas entre o fim da aplicação e a chuva; nulo se não choveu.
  final double? horasAteChuva;

  /// Observação livre do trabalhador.
  final String? observacao;

  /// Quando chegou no servidor.
  final DateTime enviadoEm;

  /// Pendente, aprovado ou recusado.
  SituacaoLancamento situacao;

  /// Motivo da recusa, que o trabalhador vê no celular.
  String? motivoRecusa;

  /// Administrador que aprovou ou recusou.
  int? decididoPor;

  /// Quando foi aprovado ou recusado.
  DateTime? decididoEm;

  /// Aplicação criada na aprovação.
  int? aplicacaoId;

  /// Cria o lançamento. Lança [DadoInvalidoException] se faltar código,
  /// equipamento, talhão ou produto, ou se um número for negativo.
  LancamentoCampo({
    required String codigo,
    required this.usuarioId,
    required DateTime data,
    required this.operacaoId,
    String? operacaoOutro,
    int? aplicadorId,
    List<int>? aplicadorIds,
    String? aplicadorOutro,
    required List<int> talhaoIds,
    String? talhaoOutro,
    this.areaId,
    String? areaOutro,
    List<int> trabalhadorIds = const [],
    String? trabalhadorOutro,
    List<PessoaLancamento> pessoas = const [],
    String? unidadeProducaoOutro,
    required List<ItemLancamento> itens,
    List<String> codigosFotos = const [],
    required this.enviadoEm,
    this.tanques,
    this.caldaTotalL,
    this.horasAteChuva,
    String? observacao,
    this.situacao = SituacaoLancamento.pendente,
    this.motivoRecusa,
    this.decididoPor,
    this.decididoEm,
    this.aplicacaoId,
    super.id,
  }) : codigo = _codigoValido(codigo),
       data = DateTime(data.year, data.month, data.day),
       aplicadorIds = List.unmodifiable(
         (aplicadorIds ?? (aplicadorId == null ? const <int>[] : [aplicadorId]))
             .toSet(),
       ),
       talhaoIds = List.unmodifiable(talhaoIds.toSet()),
       trabalhadorIds = List.unmodifiable(
         pessoas.isNotEmpty
             ? trabalhadorIds.toSet()
             : {usuarioId, ...trabalhadorIds},
       ),
       pessoas = List.unmodifiable(pessoas),
       unidadeProducaoOutro = textoOpcional(unidadeProducaoOutro),
       operacaoOutro = _outroValido(operacaoOutro, 'trabalho (outro)'),
       aplicadorOutro = _outroValido(aplicadorOutro, 'equipamento (outro)'),
       talhaoOutro = _outroValido(talhaoOutro, 'talhão (outro)'),
       areaOutro = _outroValido(areaOutro, 'área (outra)'),
       trabalhadorOutro = _outroValido(trabalhadorOutro, 'quem aplicou'),
       itens = List.unmodifiable(itens),
       codigosFotos = _fotosValidas(codigosFotos),
       observacao = textoOpcional(observacao) {
    if (operacaoId == null && this.operacaoOutro == null) {
      throw DadoInvalidoException('trabalho', 'escolha o trabalho feito');
    }
    if (this.unidadeProducaoOutro != null &&
        !unidadesDeProducao.contains(this.unidadeProducaoOutro)) {
      throw DadoInvalidoException(
        'unidade de produção',
        'use uma das medidas: ${unidadesDeProducao.join(', ')}',
      );
    }
    if (this.talhaoIds.isEmpty && this.talhaoOutro == null) {
      throw DadoInvalidoException('talhões', 'escolha ao menos um talhão');
    }
    if (areaId != null && this.areaOutro != null) {
      throw DadoInvalidoException('área', 'escolha uma área só');
    }
    if (this.areaOutro != null && this.talhaoIds.isNotEmpty) {
      throw DadoInvalidoException(
        'talhões',
        'a área não está na lista: escreva o nome do talhão',
      );
    }

    if (formatoNovo) {
      if (this.pessoas.length > maximoPessoasLancamento) {
        throw DadoInvalidoException(
          'pessoas',
          'marque no máximo $maximoPessoasLancamento pessoas por lançamento',
        );
      }
      final vistos = <int>{};
      for (final p in this.pessoas) {
        if (p.pessoaId != null && !vistos.add(p.pessoaId!)) {
          throw DadoInvalidoException(
            'pessoas',
            'a mesma pessoa não pode ser marcada duas vezes',
          );
        }
      }
      conferirUmaMedidaSo(this.pessoas);
      if (temQuantidadeProducao) {
        final maisDeUmTalhao =
            this.talhaoIds.length > 1 ||
            (this.talhaoIds.isNotEmpty && this.talhaoOutro != null);
        if (maisDeUmTalhao) {
          throw DadoInvalidoException(
            'talhões',
            'para anotar quanto cada um fez, marque um talhão só',
          );
        }
        if (operacaoId == null && this.unidadeProducaoOutro == null) {
          throw DadoInvalidoException(
            'quantidade',
            'escolha a medida da produção antes de anotar quantidades',
          );
        }
      }
    } else {
      // Formato antigo: exige equipamento e ao menos um produto.
      if (this.aplicadorIds.isEmpty && this.aplicadorOutro == null) {
        throw DadoInvalidoException(
          'equipamentos',
          'escolha ao menos um equipamento',
        );
      }
      if (this.itens.isEmpty) {
        throw DadoInvalidoException('produtos', 'informe ao menos um produto');
      }
    }
    if (tanques != null && (!tanques!.isFinite || tanques! <= 0)) {
      throw DadoInvalidoException('tanques', 'deve ser maior que zero');
    }
    cabeNaColuna(tanques, 'tanques', casas: 2, maximo: 999999.99);
    positivoOuNulo(caldaTotalL, 'total de calda');
    cabeNaColuna(
      caldaTotalL,
      'total de calda',
      casas: 2,
      maximo: 9999999999.99,
    );
    if (horasAteChuva != null &&
        (!horasAteChuva!.isFinite || horasAteChuva! < 0)) {
      throw DadoInvalidoException('horas até a chuva', 'não pode ser negativa');
    }
    if (horasAteChuva != null && horasAteChuva! > 9999.99) {
      throw DadoInvalidoException('horas até a chuva', 'número grande demais');
    }
    if (this.data.year < anoMinimo) {
      throw DadoInvalidoException(
        'data',
        'use uma data de $anoMinimo em diante',
      );
    }
    if ((this.observacao?.length ?? 0) > 255) {
      throw DadoInvalidoException('observação', 'use até 255 letras');
    }
  }

  static String _codigoValido(String codigo) {
    final texto = codigo.trim();
    if (!RegExp(r'^[A-Za-z0-9-]{8,64}$').hasMatch(texto)) {
      throw DadoInvalidoException('código', 'código do celular inválido');
    }
    return texto;
  }

  static List<String> _fotosValidas(List<String> codigos) {
    if (codigos.length > maximoDeFotos) {
      throw DadoInvalidoException(
        'fotos',
        'cabem no máximo $maximoDeFotos em cada anotação',
      );
    }
    return List.unmodifiable({for (final c in codigos) _codigoValido(c)});
  }

  /// `true` enquanto espera o administrador.
  bool get pendente => situacao == SituacaoLancamento.pendente;

  /// `true` quando veio no formato novo (lista `pessoas`).
  bool get formatoNovo => pessoas.isNotEmpty;

  /// `true` quando alguma pessoa tem quantidade informada.
  bool get temQuantidadeProducao => pessoas.any((p) => p.temProducao);

  /// `true` quando a colheita foi anotada em quilos da balança.
  bool get emQuilos => pessoas.any((p) => p.pesoKg != null);

  /// Soma dos quilos da balança; `null` se não foi anotado em quilos.
  double? get totalKg =>
      emQuilos ? somar([for (final p in pessoas) p.pesoKg ?? 0]) : null;

  /// Soma da produção de quem tem quantidade; `null` se ninguém informou.
  double? get totalProducao {
    var soma = 0.0;
    var temAlguma = false;
    for (final p in pessoas) {
      final q = p.quantidade;
      if (q != null) {
        soma += q;
        temAlguma = true;
      }
    }
    return temAlguma ? soma : null;
  }

  /// Confere o lançamento contra o perfil do serviço [operacao].
  /// No formato antigo não altera as regras legadas.
  void validarComOperacao(Operacao operacao) {
    if (!formatoNovo) {
      return;
    }
    if (operacao.usaInsumo && itens.isEmpty) {
      throw DadoInvalidoException('produtos', 'informe ao menos um produto');
    }
    if (!operacao.usaInsumo && itens.isNotEmpty) {
      throw DadoInvalidoException(
        'produtos',
        '${operacao.descricao} não usa produto',
      );
    }
    switch (operacao.equipamento) {
      case UsoEquipamento.obrigatorio:
        if (aplicadorIds.isEmpty && aplicadorOutro == null) {
          throw DadoInvalidoException(
            'equipamentos',
            'escolha ao menos um equipamento',
          );
        }
      case UsoEquipamento.nao:
        if (aplicadorIds.isNotEmpty || aplicadorOutro != null) {
          throw DadoInvalidoException(
            'equipamentos',
            '${operacao.descricao} não usa equipamento',
          );
        }
      case UsoEquipamento.opcional:
        break;
    }
    if (!operacao.contaProducao && temQuantidadeProducao) {
      throw DadoInvalidoException(
        'quantidade',
        '${operacao.descricao} não conta produção; deixe as quantidades em branco',
      );
    }
    if (emQuilos && !operacao.colheita) {
      throw DadoInvalidoException(
        'quantidade',
        '${operacao.descricao} não é anotado em quilos da balança',
      );
    }
  }

  /// O que veio escrito à mão ("Outro") e o administrador precisa ligar a um
  /// cadastro antes de aprovar. No formato antigo, quem aplicou junto não
  /// entra (vai na observação). No formato novo, "Outra pessoa" entra.
  List<String> get foraDoCadastro => [
    ...itensForaDoCadastro,
    for (final p in pessoas)
      if (p.pessoaId == null) 'pessoa "${p.nomeOutro}"',
  ];

  /// O mesmo que [foraDoCadastro], sem as pessoas.
  List<String> get itensForaDoCadastro => [
    if (areaOutro != null) 'área "$areaOutro"',
    if (talhaoOutro != null) 'talhão "$talhaoOutro"',
    if (operacaoOutro != null) 'trabalho "$operacaoOutro"',
    if (aplicadorOutro != null) 'equipamento "$aplicadorOutro"',
    for (final i in itens)
      if (i.insumoId == null) 'produto "${i.produtoOutro}"',
  ];
}
