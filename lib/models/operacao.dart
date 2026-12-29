import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/entidade.dart';
import 'package:caderno_fazenda/models/validacoes.dart';

/// Se o tipo de serviço usa equipamento/aplicador.
enum UsoEquipamento {
  obrigatorio('obrigatorio'),
  opcional('opcional'),
  nao('nao');

  /// Valor gravado no banco e trocado pela API JSON.
  final String codigo;

  const UsoEquipamento(this.codigo);

  static UsoEquipamento deCodigo(String codigo) {
    final limpo = codigo.trim().toLowerCase();
    for (final v in values) {
      if (v.codigo == limpo) {
        return v;
      }
    }
    throw DadoInvalidoException(
      'equipamento',
      'use obrigatorio, opcional ou nao (recebido: "$codigo")',
    );
  }
}

/// Categorias oficiais dos serviços de campo.
const categoriasDeServico = [
  'Colheita',
  'Tratos culturais',
  'Aplicação',
  'Plantio',
  'Pós-colheita',
  'Manutenção',
  'Outros',
];

/// Medida da colheita do café. Todo serviço contado nela entra na tela
/// Colheita, no acerto e no recibo (ver `lib/colheita/`).
const unidadeColheita = 'alqueires';

/// Medidas oficiais para produção por pessoa.
const unidadesDeProducao = [
  'plantas',
  'mudas',
  'covas',
  unidadeColheita,
  'medidas',
  'latas',
  'litros',
  'sacas',
  'metros',
  'linhas',
  'hectares',
  'horas',
  'diárias',
];

/// Tipo de serviço/trabalho feito no campo (ex.: Pulverização, Desbrota, Colheita).
///
/// Mantém compatibilidade total com `Operacao(descricao: 'Pulverização')`:
/// por padrão é uma aplicação de insumo com equipamento obrigatório e sem
/// contagem de produção.
class Operacao extends Entidade {
  late String _descricao;
  late String _categoria;
  late bool _usaInsumo;
  late UsoEquipamento _equipamento;
  String? _unidadeProducao;
  bool ativo;

  /// Cria a operação/serviço. [descricao] é obrigatória; [id] fica nulo até o
  /// banco gerar um.
  Operacao({
    required String descricao,
    String categoria = 'Aplicação',
    bool usaInsumo = true,
    UsoEquipamento equipamento = UsoEquipamento.obrigatorio,
    String? unidadeProducao,
    this.ativo = true,
    super.id,
  }) {
    this.descricao = descricao;
    _categoria = _validarCategoria(categoria);
    _validarCombinacao(usaInsumo, equipamento);
    _usaInsumo = usaInsumo;
    _equipamento = equipamento;
    _unidadeProducao = _validarUnidade(unidadeProducao);
  }

  /// Descrição/nome da operação, sem espaços nas pontas.
  String get descricao => _descricao;

  set descricao(String valor) {
    _descricao = dentroDoLimite(
      textoObrigatorio(valor, 'descrição da operação'),
      'descrição da operação',
      100,
    )!;
  }

  /// Categoria do serviço (uma de [categoriasDeServico]).
  String get categoria => _categoria;

  set categoria(String valor) {
    _categoria = _validarCategoria(valor);
  }

  /// `true` quando o serviço consome insumo/produto do estoque.
  bool get usaInsumo => _usaInsumo;

  set usaInsumo(bool valor) {
    _validarCombinacao(valor, _equipamento);
    _usaInsumo = valor;
  }

  /// Se o serviço usa equipamento/aplicador.
  UsoEquipamento get equipamento => _equipamento;

  set equipamento(UsoEquipamento valor) {
    _validarCombinacao(_usaInsumo, valor);
    _equipamento = valor;
  }

  /// Medida de produção por pessoa (uma de [unidadesDeProducao]), ou `null`
  /// quando o serviço não conta produção.
  String? get unidadeProducao => _unidadeProducao;

  set unidadeProducao(String? valor) {
    _unidadeProducao = _validarUnidade(valor);
  }

  /// `true` quando o serviço aceita anotar produção por pessoa.
  bool get contaProducao => _unidadeProducao != null;

  /// `true` quando a produção é café colhido, contado em alqueires.
  bool get colheita => _unidadeProducao == unidadeColheita;

  /// Atualiza o perfil inteiro de uma vez, validando a combinação entre
  /// [usaInsumo] e [equipamento].
  void atualizarPerfil({
    String? categoria,
    bool? usaInsumo,
    UsoEquipamento? equipamento,
    String? unidadeProducao,
    bool atualizarUnidade = false,
    bool? ativo,
  }) {
    final novaCategoria = categoria == null
        ? _categoria
        : _validarCategoria(categoria);
    final novoUsaInsumo = usaInsumo ?? _usaInsumo;
    final novoEquipamento = equipamento ?? _equipamento;
    _validarCombinacao(novoUsaInsumo, novoEquipamento);
    final novaUnidade = atualizarUnidade
        ? _validarUnidade(unidadeProducao)
        : (unidadeProducao == null
              ? _unidadeProducao
              : _validarUnidade(unidadeProducao));
    _categoria = novaCategoria;
    _usaInsumo = novoUsaInsumo;
    _equipamento = novoEquipamento;
    _unidadeProducao = novaUnidade;
    if (ativo != null) {
      this.ativo = ativo;
    }
  }

  static String _validarCategoria(String valor) {
    final texto = textoObrigatorio(valor, 'categoria do serviço');
    if (!categoriasDeServico.contains(texto)) {
      throw DadoInvalidoException(
        'categoria',
        'use uma das categorias: ${categoriasDeServico.join(', ')}',
      );
    }
    return texto;
  }

  static String? _validarUnidade(String? valor) {
    final texto = textoOpcional(valor);
    if (texto == null) {
      return null;
    }
    if (!unidadesDeProducao.contains(texto)) {
      throw DadoInvalidoException(
        'unidade de produção',
        'use uma das medidas: ${unidadesDeProducao.join(', ')}',
      );
    }
    return texto;
  }

  static void _validarCombinacao(bool usaInsumo, UsoEquipamento equipamento) {
    if (usaInsumo && equipamento != UsoEquipamento.obrigatorio) {
      throw DadoInvalidoException(
        'equipamento',
        'serviço que usa produto exige equipamento obrigatório',
      );
    }
  }
}
