import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/cli/interacao.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/conferencia_notas.dart';
import 'package:caderno_fazenda/notas/consultas_compras.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/ligacao_insumos.dart';
import 'package:caderno_fazenda/notas/nfe_xml.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';
import 'package:caderno_fazenda/notas/tela_texto.dart';
import 'package:caderno_fazenda/repositories/interfaces/insumo_repository.dart';

/// Quantas linhas uma lista mostra antes de perguntar se quer ver mais.
const int _linhasPorPagina = 15;

/// O menu "Notas fiscais e compras": a planilha "Nf 2026" dentro do Caderno.
///
/// Pensado para quem não é da informática: cada tela começa dizendo o
/// período que está sendo mostrado, os valores aparecem em reais e as
/// consultas são "abas" de um submenu (resumo, mês a mês, por tipo, por loja,
/// por produto, histórico de preço, procura, notas).
///
/// Recebe as compras por um [ComprasRepository] (arquivo, memória ou MySQL) e,
/// se houver, o repositório de insumos do Caderno para ligar as compras de
/// insumo ao cadastro.
class MenuNotas {
  final Interacao _ui;
  final ComprasRepository _compras;
  final InsumoRepository? _insumos;
  final DateTime Function() _agora;
  Periodo _periodo = const Periodo.tudo();

  MenuNotas(
    this._ui,
    this._compras, {
    this._insumos,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now;

  /// O período usado nas consultas (começa em "Tudo").
  Periodo get periodo => _periodo;

  Future<void> executar() async {
    await _ui.menu(
      'NOTAS FISCAIS E COMPRAS',
      [
        OpcaoMenu('Consultas de gastos', _consultas),
        OpcaoMenu('Importar nota fiscal (arquivo XML)', _importarXml),
        OpcaoMenu('Lançar uma compra à mão', _lancarAMao),
        OpcaoMenu('Trazer a planilha do Google (arquivo CSV)', _trazerPlanilha),
        OpcaoMenu(
          'Salvar uma cópia para a planilha do Google (CSV)',
          _salvarPlanilha,
        ),
        OpcaoMenu('Conferir erros nas compras', _conferir),
        OpcaoMenu('Corrigir ou excluir uma compra', _corrigirOuExcluir),
        OpcaoMenu('Insumos comprados x cadastro do Caderno', _ligarInsumos),
      ],
      dica:
          'Aqui ficam as compras da planilha de notas (ex.: "Nf 2026").\n'
          'Os dados estão em: ${_compras.origem}.',
    );
  }

  // -------------------------------------------------------------------------
  // Consultas
  // -------------------------------------------------------------------------

  Future<void> _consultas() async {
    await _ui.menu(
      'CONSULTAS DE GASTOS',
      [
        OpcaoMenu('Resumo geral', _resumo),
        OpcaoMenu('Gasto mês a mês', _porMes),
        OpcaoMenu('Gasto por tipo (espécie e descrição)', _porTipo),
        OpcaoMenu('Gasto por loja', _porLoja),
        OpcaoMenu('Produtos em que mais se gastou', _porProduto),
        OpcaoMenu('Histórico de preço de um produto', _historicoPreco),
        OpcaoMenu('Procurar compras (produto, loja ou nº da nota)', _procurar),
        OpcaoMenu('Notas fiscais (uma linha por nota)', _listarNotas),
        OpcaoMenu('Últimas compras', _ultimas),
        OpcaoMenu('Mudar o período das consultas', _mudarPeriodo),
      ],
      dica:
          'Todas as consultas usam o período escolhido na opção 10.\n'
          'Começa mostrando tudo.',
    );
  }

  Future<List<ItemNota>> _doPeriodo() async {
    final todos = await _compras.listarTodos();
    final filtrados = _periodo.filtrar(todos);
    _ui.linha(
      '  Período: ${_periodo.descricao}  (${filtrados.length} compras)',
    );
    _ui.linha();
    if (filtrados.isEmpty) {
      _ui.aviso(
        todos.isEmpty
            ? 'Ainda não há compras. Importe um XML ou traga a planilha.'
            : 'Nenhuma compra neste período. Mude o período (opção 10).',
      );
    }
    return filtrados;
  }

  Future<void> _resumo() async {
    _ui.subtitulo('Resumo geral');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    final r = resumir(itens);
    _ui.linha('  Total gasto ............ ${reais(r.total)}');
    _ui.linha('  Notas fiscais .......... ${r.notas}');
    _ui.linha('  Produtos comprados ..... ${r.linhas}');
    if (r.primeiraData != null) {
      _ui.linha('  De ${dataBr(r.primeiraData!)} até ${dataBr(r.ultimaData!)}');
    }
    _ui.linha('  Média por mês .......... ${reais(r.mediaPorMes)}');
    final maior = r.maiorCompra;
    if (maior != null) {
      _ui.linha(
        '  Maior compra ........... ${maior.produto} '
        '(${reais(maior.valorTotal ?? 0)}, ${maior.loja})',
      );
    }
    _mostrarGrupos('Onde mais se gastou (espécie)', r.topEspecies);
    _mostrarGrupos('Lojas com mais gasto', r.topLojas);
  }

  void _mostrarGrupos(String titulo, List<Grupo> grupos, {int? limite}) {
    _ui.subtitulo(titulo);
    final mostrar = limite == null ? grupos : grupos.take(limite).toList();
    final maximo = grupos.isEmpty ? 0.0 : grupos.first.total;
    for (final linha in tabela(
      ['', 'Gasto', '%', ''],
      [
        for (final g in mostrar)
          [
            g.nome,
            reais(g.total),
            '${g.percentual.toStringAsFixed(1).replaceAll('.', ',')}%',
            barra(g.total, maximo, 20),
          ],
      ],
      aDireita: {1, 2},
      larguraMaxima: {0: 32},
    )) {
      _ui.linha(linha);
    }
    if (limite != null && grupos.length > limite) {
      _ui.linha('  ... e mais ${grupos.length - limite}.');
    }
  }

  Future<void> _porMes() async {
    _ui.subtitulo('Gasto mês a mês');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    final meses = gastosPorMes(itens);
    final maximo = meses.fold(0.0, (m, g) => g.total > m ? g.total : m);
    for (final linha in tabela(
      ['Mês', 'Gasto', 'Compras', ''],
      [
        for (final m in meses)
          [m.rotulo, reais(m.total), '${m.linhas}', barra(m.total, maximo)],
      ],
      aDireita: {1, 2},
    )) {
      _ui.linha(linha);
    }
    final semData = itens.where((i) => i.data == null).length;
    if (semData > 0) {
      _ui.aviso('$semData compras sem data não entram neste gráfico.');
    }
  }

  Future<void> _porTipo() async {
    _ui.subtitulo('Gasto por tipo');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    _mostrarGrupos('Por espécie', agrupar(itens, (i) => i.especie));
    _mostrarGrupos('Por espécie e descrição', porTipo(itens), limite: 20);
  }

  Future<void> _porLoja() async {
    _ui.subtitulo('Gasto por loja');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    final grupos = agrupar(itens, (i) => i.loja);
    final maximo = grupos.first.total;
    for (final linha in tabela(
      ['Loja', 'Gasto', 'Notas', '%', ''],
      [
        for (final g in grupos)
          [
            g.nome,
            reais(g.total),
            '${g.quantidadeDeNotas}',
            '${g.percentual.toStringAsFixed(1).replaceAll('.', ',')}%',
            barra(g.total, maximo, 16),
          ],
      ],
      aDireita: {1, 2, 3},
      larguraMaxima: {0: 28},
    )) {
      _ui.linha(linha);
    }
  }

  Future<void> _porProduto() async {
    _ui.subtitulo('Produtos em que mais se gastou');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    final grupos = agrupar(itens, (i) => i.produto);
    final linhas = [
      for (final g in grupos)
        [
          g.nome,
          reais(g.total),
          '${g.itens.length}',
          () {
            final q = g.quantidadeTotal;
            return q == null
                ? ''
                : '${quantidadeBr(q.quantidade)} ${q.unidade}';
          }(),
        ],
    ];
    _paginar(
      tabela(
        ['Produto', 'Gasto', 'Vezes', 'Quantidade'],
        linhas,
        aDireita: {1, 2, 3},
        larguraMaxima: {0: 34},
      ),
      cabecalho: 2,
    );
  }

  Future<void> _historicoPreco() async {
    _ui.subtitulo('Histórico de preço');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    final busca = _ui.perguntarTexto(
      'Nome do produto (parte do nome serve; Enter = voltar)',
    );
    if (busca == null) {
      return;
    }
    final achados = produtosParecidos(itens, busca);
    if (achados.isEmpty) {
      _ui.aviso('Nenhum produto com "$busca" no nome.');
      return;
    }
    var produto = achados.first.$1;
    if (achados.length > 1) {
      final opcoes = [
        for (final (nome, vezes) in achados.take(20))
          '$nome (${_plural(vezes, 'compra')})',
      ];
      final escolha = _ui.escolherOpcao('Qual deles? (Enter = voltar)', opcoes);
      if (escolha == null) {
        return;
      }
      produto = achados[escolha].$1;
    }
    final historico = historicoDePreco(itens, produto);
    if (historico == null) {
      _ui.aviso('As compras de $produto não têm quantidade e valor juntos.');
      return;
    }
    final un = historico.unidade;
    _ui.subtitulo('${historico.produto}: preço por $un');
    for (final linha in tabela(
      ['Data', 'Loja', 'Qtd', 'Preço/$un', 'Variação'],
      [
        for (final p in historico.pontos)
          [
            dataBr(p.item.data!),
            p.item.loja,
            '${quantidadeBr(p.item.quantidade!)} $un',
            reais(p.preco),
            p.variacao == null ? '' : percentualComSinal(p.variacao!),
          ],
      ],
      aDireita: {2, 3, 4},
      larguraMaxima: {1: 20},
    )) {
      _ui.linha(linha);
    }
    _ui.linha();
    _ui.linha('  Menor preço: ${reais(historico.menor)} por $un');
    _ui.linha('  Maior preço: ${reais(historico.maior)} por $un');
    _ui.linha('  Preço médio: ${reais(historico.medio)} por $un');
    final variacao = historico.variacaoTotal;
    if (variacao != null) {
      final sentido = variacao > 0.05
          ? 'subiu'
          : (variacao < -0.05 ? 'caiu' : 'ficou igual');
      _ui.linha(
        '  Da primeira para a última compra o preço $sentido '
        '(${percentualComSinal(variacao)}).',
      );
    }
    _ui.linha();
    _ui.linha(
      '  Obs.: o preço é o total dividido pela quantidade, então dá para '
      'comparar\n  embalagens de tamanhos diferentes.',
    );
  }

  Future<void> _procurar() async {
    _ui.subtitulo('Procurar compras');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    final busca = _ui.perguntarTexto(
      'O que procurar? (produto, loja, tipo ou nº da nota; Enter = voltar)',
    );
    if (busca == null) {
      return;
    }
    final achados = procurar(itens, busca);
    if (achados.isEmpty) {
      _ui.aviso('Nada encontrado com "$busca".');
      return;
    }
    final total = achados.fold(0.0, (s, i) => s + (i.valorTotal ?? 0));
    _ui.linha(
      '  ${_plural(achados.length, 'compra')} encontradas, '
      'somando ${reais(total)}.',
    );
    _ui.linha();
    _mostrarCompras(achados);
  }

  void _mostrarCompras(List<ItemNota> itens, {bool comId = false}) {
    _paginar(
      tabela(
        [if (comId) 'Id', 'Data', 'Produto', 'Qtd', 'Loja', 'NF', 'Total'],
        [
          for (final i in itens)
            [
              if (comId) '${i.id}',
              i.data == null ? '--' : dataBr(i.data!),
              i.produto,
              i.quantidade == null
                  ? ''
                  : '${quantidadeBr(i.quantidade!)} ${i.unidadeCurta}',
              i.loja,
              i.numeroNf,
              i.valorTotal == null ? '--' : reais(i.valorTotal!),
            ],
        ],
        aDireita: {if (comId) 0, comId ? 3 : 2, comId ? 6 : 5},
        larguraMaxima: {(comId ? 2 : 1): 30, (comId ? 4 : 3): 16},
      ),
      cabecalho: 2,
    );
  }

  Future<void> _listarNotas() async {
    _ui.subtitulo('Notas fiscais');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    final notas = notasFiscais(itens);
    _paginar(
      tabela(
        ['Data', 'Loja', 'Número', 'Itens', 'Total'],
        [
          for (final n in notas)
            [
              n.data == null ? '--' : dataBr(n.data!),
              n.loja,
              n.numero,
              '${n.itens.length}',
              reais(n.total),
            ],
        ],
        aDireita: {3, 4},
        larguraMaxima: {1: 26},
      ),
      cabecalho: 2,
    );
    final numero = _ui.perguntarTexto(
      'Digite o número de uma nota para ver os produtos (Enter = voltar)',
    );
    if (numero == null) {
      return;
    }
    final daNota = notas.where((n) => n.numero == numero).toList();
    if (daNota.isEmpty) {
      _ui.aviso('A nota $numero não está na lista.');
      return;
    }
    for (final n in daNota) {
      _ui.subtitulo('NF ${n.numero} - ${n.loja} - ${reais(n.total)}');
      _mostrarCompras(n.itens);
    }
  }

  Future<void> _ultimas() async {
    _ui.subtitulo('Últimas compras');
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    _mostrarCompras(maisRecentes(itens));
  }

  Future<void> _mudarPeriodo() async {
    final hoje = _agora();
    _ui.subtitulo('Período das consultas (agora: ${_periodo.descricao})');
    final escolha = _ui.escolherOpcao('Escolha (Enter = manter)', [
      'Tudo',
      'Este ano (${hoje.year})',
      'Ano passado (${hoje.year - 1})',
      'Últimos 12 meses',
      'Este mês',
      'Um mês que eu escolher',
      'Entre duas datas',
    ]);
    switch (escolha) {
      case null:
        return;
      case 0:
        _periodo = const Periodo.tudo();
      case 1:
        _periodo = Periodo.ano(hoje.year);
      case 2:
        _periodo = Periodo.ano(hoje.year - 1);
      case 3:
        _periodo = Periodo.ultimos12Meses(hoje);
      case 4:
        _periodo = Periodo.mes(hoje.year, hoje.month);
      case 5:
        final mes = _perguntarMes();
        if (mes == null) {
          return;
        }
        _periodo = Periodo.mes(mes.$1, mes.$2);
      default:
        final inicio = _ui.perguntarData('Primeiro dia', hoje);
        final fim = _ui.perguntarData('Último dia', hoje);
        _periodo = fim.isBefore(inicio)
            ? Periodo.entre(fim, inicio)
            : Periodo.entre(inicio, fim);
    }
    _ui.sucesso('Período agora: ${_periodo.descricao}.');
  }

  (int, int)? _perguntarMes() {
    final padrao = RegExp(r'^(\d{1,2})/(\d{4})$');
    while (true) {
      final resposta = _ui.perguntar('Mês e ano, por exemplo 03/2026');
      if (resposta.isEmpty) {
        return null;
      }
      final m = padrao.firstMatch(resposta);
      if (m != null) {
        final mes = int.parse(m.group(1)!);
        if (mes >= 1 && mes <= 12) {
          return (int.parse(m.group(2)!), mes);
        }
      }
      _ui.linha('  Use mês/ano, por exemplo 03/2026.');
    }
  }

  /// Mostra as linhas de [_linhasPorPagina] em [_linhasPorPagina], com as
  /// [cabecalho] primeiras linhas fixas, perguntando se quer ver mais.
  void _paginar(List<String> linhas, {int cabecalho = 0}) {
    final topo = linhas.take(cabecalho).toList();
    final corpo = linhas.skip(cabecalho).toList();
    for (final l in topo) {
      _ui.linha(l);
    }
    for (var i = 0; i < corpo.length; i++) {
      if (i > 0 && i % _linhasPorPagina == 0) {
        final resta = corpo.length - i;
        if (!_ui.confirmar('  Ver mais $resta linhas?', padrao: true)) {
          return;
        }
      }
      _ui.linha(corpo[i]);
    }
  }

  // -------------------------------------------------------------------------
  // Entrada de compras
  // -------------------------------------------------------------------------

  /// Caminho digitado pelo usuário, sem aspas (o Windows põe aspas ao
  /// arrastar o arquivo para a janela) e com `~` trocado pela pasta pessoal.
  String? _perguntarCaminho(String rotulo) {
    var caminho = _ui.perguntarTexto(rotulo);
    if (caminho == null) {
      return null;
    }
    caminho = caminho.replaceAll('"', '').replaceAll("'", '').trim();
    final casa =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (caminho.startsWith('~') && casa != null) {
      caminho = casa + caminho.substring(1);
    }
    return caminho;
  }

  /// Lê um arquivo de texto em UTF-8 ou, se o XML disser, em ISO-8859-1.
  static String lerTexto(File arquivo) {
    final bytes = arquivo.readAsBytesSync();
    final inicio = latin1.decode(bytes.take(200).toList(), allowInvalid: true);
    if (RegExp(
      r'encoding="(ISO-8859-1|latin1|windows-1252)"',
      caseSensitive: false,
    ).hasMatch(inicio)) {
      return latin1.decode(bytes, allowInvalid: true);
    }
    return const Utf8Codec(allowMalformed: true).decode(bytes);
  }

  Future<void> _importarXml() async {
    _ui.subtitulo('Importar nota fiscal (XML)');
    _ui.linha(
      '  Digite o caminho do arquivo .xml da nota, ou de uma PASTA com\n'
      '  vários XML (dica: arraste o arquivo para esta janela).',
    );
    final caminho = _perguntarCaminho('Arquivo ou pasta (Enter = voltar)');
    if (caminho == null) {
      return;
    }
    final arquivos = <File>[];
    if (await Directory(caminho).exists()) {
      await for (final e in Directory(caminho).list(recursive: true)) {
        if (e is File && e.path.toLowerCase().endsWith('.xml')) {
          arquivos.add(e);
        }
      }
      arquivos.sort((a, b) => a.path.compareTo(b.path));
    } else if (await File(caminho).exists()) {
      arquivos.add(File(caminho));
    } else {
      _ui.aviso('Não achei "$caminho". Confira o caminho.');
      return;
    }
    if (arquivos.isEmpty) {
      _ui.aviso('A pasta não tem nenhum arquivo .xml.');
      return;
    }
    _ui.linha('  ${_plural(arquivos.length, 'arquivo')} XML encontrados.');
    var gravadas = 0;
    var linhasGravadas = 0;
    for (final arquivo in arquivos) {
      final NotaXml nota;
      try {
        nota = lerNotaXml(lerTexto(arquivo));
      } on NotaInvalidaException catch (erro) {
        _ui.aviso('${arquivo.uri.pathSegments.last}: $erro');
        continue;
      }
      final historico = HistoricoCompras(await _compras.listarTodos());
      final linhas = linhasDaNota(nota, historico);
      final salvou = _revisarNota(nota, linhas);
      if (salvou) {
        await _compras.adicionar([for (final l in linhas) l.item]);
        gravadas++;
        linhasGravadas += linhas.length;
        _ui.sucesso(
          'NF ${nota.numero} gravada (${_plural(linhas.length, 'produto')}).',
        );
      } else {
        _ui.linha('  NF ${nota.numero} não foi gravada.');
      }
    }
    _ui.sucesso(
      'Fim: ${_plural(gravadas, 'nota')} e ${_plural(linhasGravadas, 'produto')} '
      'gravados.',
    );
  }

  /// Mostra a prévia da nota, deixa corrigir nome e tipo e pergunta se grava.
  bool _revisarNota(NotaXml nota, List<LinhaSugerida> linhas) {
    final loja = linhas.isEmpty ? nota.fantasia : linhas.first.item.loja;
    _ui.secao(
      'NF ${nota.numero} - $loja - '
      '${nota.data == null ? 'sem data' : dataBr(nota.data!)} - '
      '${reais(nota.valorNota)}',
    );
    for (final aviso in nota.avisos) {
      _ui.linha('  [!] $aviso');
    }
    if (linhas.isEmpty) {
      _ui.aviso('A nota não tem produtos.');
      return false;
    }
    void mostrar() {
      for (var i = 0; i < linhas.length; i++) {
        final l = linhas[i];
        final it = l.item;
        _ui.linha();
        _ui.linha('  ${i + 1}. ${it.produto}');
        _ui.linha(
          '     ${quantidadeBr(it.quantidade ?? 0)} ${it.unidadeCurta}  |  '
          '${it.especie.isEmpty ? '?' : it.especie} > '
          '${it.descricao.isEmpty ? '?' : it.descricao}  |  '
          '${reais(it.valorTotal ?? 0)}',
        );
        _ui.linha('     Na nota: ${l.textoOriginal}');
        _ui.linha('     Sugestão: ${l.fonte}');
        if (l.observacoes.isNotEmpty) {
          _ui.linha('     Atenção: ${l.observacoes.join('; ')}');
        }
      }
    }

    mostrar();
    final jaExiste = linhas.first.notaJaExiste;
    if (jaExiste) {
      _ui.aviso(
        'Esta nota JÁ ESTÁ nas compras. Gravar de novo vai duplicar os gastos.',
      );
    }
    while (true) {
      _ui.linha();
      final n = _ui.perguntar(
        'Para mudar nome ou tipo digite o número do produto; '
        'Enter = seguir',
      );
      if (n.isEmpty) {
        break;
      }
      final i = int.tryParse(n);
      if (i == null || i < 1 || i > linhas.length) {
        _ui.linha('  Digite um número de 1 a ${linhas.length}.');
        continue;
      }
      final atual = linhas[i - 1].item;
      linhas[i - 1].item = atual.copiar(
        produto: _ui.editarTexto('Nome do produto', atual.produto),
        especie: _ui
            .editarTexto(
              'Espécie (Insumos, Carros, tratores, Geral...)',
              atual.especie.isEmpty ? '-' : atual.especie,
            )
            .replaceAll(RegExp(r'^-$'), ''),
        descricao: _ui
            .editarTexto(
              'Descrição (Herbicida, Gasolina, Oficina...)',
              atual.descricao.isEmpty ? '-' : atual.descricao,
            )
            .replaceAll(RegExp(r'^-$'), ''),
      );
      _ui.sucesso('Produto $i atualizado.');
    }
    return _ui.confirmar(
      'Gravar esta nota com ${_plural(linhas.length, 'produto')}?',
      padrao: !jaExiste,
    );
  }

  double? _perguntarValor(String rotulo) {
    while (true) {
      final resposta = _ui.perguntar(rotulo);
      if (resposta.isEmpty) {
        return null;
      }
      final valor = lerValorBr(resposta);
      if (valor != null && valor >= 0) {
        return valor;
      }
      _ui.linha('  Valor inválido. Exemplos: 150   1.234,56   25,5');
    }
  }

  Future<void> _lancarAMao() async {
    _ui.subtitulo('Lançar uma compra à mão');
    _ui.linha('  Enter em branco no nome do produto cancela.');
    final produto = _ui.perguntarTexto('Nome do produto');
    if (produto == null) {
      return;
    }
    final data = _ui.perguntarData('Data da compra', _agora());
    final quantidade = _perguntarValor('Quantidade (Enter = não sei)');
    final u = _ui.escolherOpcao(
      'Unidade (Enter = Unidade)',
      unidadesDaPlanilha,
    );
    final todos = await _compras.listarTodos();
    final especie = _escolherOuDigitar(
      'Espécie',
      {for (final i in todos) i.especie}.where((e) => e.isNotEmpty).toList(),
    );
    final descricao = _escolherOuDigitar(
      'Descrição',
      {
        for (final i in todos)
          if (especie.isEmpty || i.especie == especie) i.descricao,
      }.where((e) => e.isNotEmpty).toList(),
    );
    final loja = _ui.perguntarTexto('Loja') ?? '';
    final nf = _ui.perguntarTexto('Número da nota (Enter = sem nota)') ?? '';
    final total = _perguntarValor('Valor total pago (R\$)');
    final item = ItemNota(
      produto: produto,
      data: data,
      quantidade: quantidade,
      unidade: unidadesDaPlanilha[u ?? 0],
      especie: especie,
      descricao: descricao,
      loja: loja,
      numeroNf: nf,
      valorUnidade: quantidade != null && quantidade > 0 && total != null
          ? centavos(total / quantidade)
          : null,
      valorTotal: total,
      origem: nf.isEmpty ? 'Lançamento manual' : origemNotaFiscal,
    );
    _ui.linha();
    _mostrarCompras([item]);
    if (_ui.confirmar('Gravar esta compra?', padrao: true)) {
      await _compras.adicionar([item]);
      _ui.sucesso('Compra gravada.');
    }
  }

  /// Mostra as opções já usadas na planilha, numeradas, e aceita o número
  /// ou um texto novo.
  String _escolherOuDigitar(String rotulo, List<String> opcoes) {
    opcoes.sort();
    if (opcoes.isNotEmpty) {
      _ui.linha('  $rotulo já usadas:');
      for (var i = 0; i < opcoes.length; i++) {
        _ui.linha('    ${i + 1}. ${opcoes[i]}');
      }
    }
    final resposta = _ui.perguntar(
      '$rotulo (número da lista, ou escreva uma nova; Enter = deixar vazio)',
    );
    final numero = int.tryParse(resposta);
    if (numero != null && numero >= 1 && numero <= opcoes.length) {
      return opcoes[numero - 1];
    }
    return resposta;
  }

  // -------------------------------------------------------------------------
  // Planilha do Google
  // -------------------------------------------------------------------------

  Future<void> _trazerPlanilha() async {
    _ui.subtitulo('Trazer a planilha do Google');
    _ui.linha(
      '  1. Abra a planilha de notas do ano (ex.: "Nf 2026") no Google Sheets.\n'
      '  2. Arquivo > Fazer download > Valores separados por vírgula (.csv).\n'
      '  3. Digite abaixo onde o arquivo foi salvo.',
    );
    final caminho = _perguntarCaminho('Arquivo .csv (Enter = voltar)');
    if (caminho == null) {
      return;
    }
    final arquivo = File(caminho);
    if (!await arquivo.exists()) {
      _ui.aviso('Não achei "$caminho".');
      return;
    }
    final LeituraPlanilha leitura;
    try {
      leitura = lerPlanilha(lerTexto(arquivo));
    } on FormatException catch (erro) {
      _ui.aviso(erro.message);
      return;
    }
    final (limpos, repetidas) = semDuplicadas(leitura.itens);
    _ui.linha();
    _ui.linha('  Compras lidas ............ ${leitura.itens.length}');
    _ui.linha('  Linhas vazias puladas .... ${leitura.linhasVazias}');
    _ui.linha('  Linhas repetidas ......... $repetidas');
    _ui.linha('  Total da planilha ........ ${reais(resumir(limpos).total)}');
    if (leitura.avisos.isNotEmpty) {
      _ui.subtitulo('Linhas com problema (${leitura.avisos.length})');
      _paginar([for (final a in leitura.avisos) '  $a']);
    }
    final atuais = await _compras.listarTodos();
    final semRepetidas =
        repetidas > 0 &&
        _ui.confirmar(
          'Deixar de fora as $repetidas linhas repetidas?',
          padrao: true,
        );
    final novos = semRepetidas ? limpos : leitura.itens;
    if (atuais.isEmpty) {
      if (_ui.confirmar('Gravar ${novos.length} compras?', padrao: true)) {
        await _compras.substituirTudo(novos);
        _ui.sucesso('Planilha trazida: ${novos.length} compras.');
      }
      return;
    }
    _ui.linha();
    _ui.linha('  Já existem ${atuais.length} compras guardadas.');
    final escolha = _ui.escolherOpcao('O que fazer? (Enter = nada)', [
      'TROCAR tudo pelo que está na planilha (a planilha manda)',
      'Só ACRESCENTAR as compras que ainda não estão aqui',
    ]);
    if (escolha == 0) {
      await _compras.substituirTudo(novos);
      _ui.sucesso('Compras trocadas pela planilha: ${novos.length}.');
    } else if (escolha == 1) {
      final existentes = {for (final i in atuais) i.chaveDuplicata};
      final faltando = novos
          .where((i) => !existentes.contains(i.chaveDuplicata))
          .toList();
      await _compras.adicionar(faltando);
      _ui.sucesso('${_plural(faltando.length, 'compra')} acrescentadas.');
    }
  }

  Future<void> _salvarPlanilha() async {
    _ui.subtitulo('Salvar uma cópia para a planilha do Google');
    final itens = maisRecentes(await _compras.listarTodos());
    if (itens.isEmpty) {
      _ui.aviso('Não há compras para salvar.');
      return;
    }
    final hoje = _agora();
    final padrao = 'nf_${dataIso(hoje)}.csv';
    final caminho =
        _perguntarCaminho('Salvar como [Enter = $padrao]') ?? padrao;
    await File(caminho).writeAsString(escreverPlanilha(itens));
    _ui.sucesso('${_plural(itens.length, 'compra')} salvas em $caminho.');
    _ui.linha(
      '  Para levar ao Google: abra uma CÓPIA da planilha, Arquivo > Importar >\n'
      '  Fazer upload, escolha o arquivo e "Substituir a página atual".\n'
      '  Confira a cópia antes de mexer na planilha oficial.',
    );
  }

  // -------------------------------------------------------------------------
  // Conferência e correção
  // -------------------------------------------------------------------------

  Future<void> _conferir() async {
    _ui.subtitulo('Conferir erros nas compras');
    final itens = await _compras.listarTodos();
    final problemas = conferirCompras(itens);
    if (problemas.isEmpty) {
      _ui.sucesso('Nenhum problema encontrado em ${itens.length} compras.');
      return;
    }
    final porTipo = <TipoProblema, List<ProblemaNota>>{};
    for (final p in problemas) {
      porTipo.putIfAbsent(p.tipo, () => []).add(p);
    }
    for (final tipo in TipoProblema.values) {
      final lista = porTipo[tipo];
      if (lista != null) {
        _ui.linha('  ${lista.length.toString().padLeft(4)}  ${tipo.titulo}');
      }
    }
    final duplicadas = porTipo[TipoProblema.duplicada];
    final tipos = TipoProblema.values.where(porTipo.containsKey).toList();
    final escolha = _ui.escolherOpcao('Ver qual? (Enter = voltar)', [
      for (final t in tipos) t.titulo,
    ]);
    if (escolha != null) {
      final tipo = tipos[escolha];
      _ui.subtitulo(tipo.titulo);
      _paginar([
        for (final p in porTipo[tipo]!)
          '  [${p.itens.map((i) => i.id).join(', ')}] ${p.detalhe}',
      ]);
      _ui.linha();
      _ui.linha(
        '  Os números entre [ ] são os ids: use "Corrigir ou excluir uma '
        'compra".',
      );
    }
    if (duplicadas != null &&
        _ui.confirmar(
          'Apagar as cópias repetidas (fica uma de cada)?',
          padrao: false,
        )) {
      var apagadas = 0;
      for (final p in duplicadas) {
        for (final copia in p.itens.skip(1)) {
          if (await _compras.remover(copia.id!)) {
            apagadas++;
          }
        }
      }
      _ui.sucesso('${_plural(apagadas, 'cópia')} apagadas.');
    }
  }

  Future<void> _corrigirOuExcluir() async {
    _ui.subtitulo('Corrigir ou excluir uma compra');
    final todos = await _compras.listarTodos();
    final busca = _ui.perguntarTexto(
      'Procure pelo produto, loja ou nº da nota, ou digite o id '
      '(Enter = voltar)',
    );
    if (busca == null) {
      return;
    }
    final id = int.tryParse(busca);
    var achados = id == null
        ? procurar(todos, busca)
        : todos.where((i) => i.id == id).toList();
    if (id != null && achados.isEmpty) {
      achados = procurar(todos, busca);
    }
    if (achados.isEmpty) {
      _ui.aviso('Nada encontrado.');
      return;
    }
    if (achados.length > 40) {
      _ui.aviso(
        '${achados.length} compras encontradas. Seja mais específico '
        '(ex.: nome + loja).',
      );
      return;
    }
    _mostrarCompras(achados, comId: true);
    final item = achados.length == 1 ? achados.single : _escolherId(achados);
    if (item == null) {
      return;
    }
    final acao = _ui.escolherOpcao('O que fazer com "${item.produto}"?', [
      'Corrigir',
      'Excluir',
    ]);
    if (acao == 1) {
      if (_ui.confirmar('Excluir "${item.produto}" de verdade?')) {
        await _compras.remover(item.id!);
        _ui.sucesso('Compra excluída.');
      }
      return;
    }
    if (acao != 0) {
      return;
    }
    final data = item.data == null
        ? _ui.perguntarData('Data', _agora())
        : _ui.editarData('Data', item.data!);
    final corrigido = ItemNota(
      id: item.id,
      produto: _ui.editarTexto('Produto', item.produto),
      data: data,
      quantidade: _ui.editarNumeroOpcional(
        'Quantidade',
        item.quantidade,
        minimo: 0,
      ),
      unidade: () {
        final atual = unidadesDaPlanilha.indexOf(item.unidade);
        final u = _ui.editarOpcaoOpcional(
          'Unidade',
          unidadesDaPlanilha,
          atual < 0 ? null : atual,
        );
        return unidadesDaPlanilha[u ?? 0];
      }(),
      especie: _ui.editarTextoOpcional('Espécie', _ouNulo(item.especie)) ?? '',
      descricao:
          _ui.editarTextoOpcional('Descrição', _ouNulo(item.descricao)) ?? '',
      loja: _ui.editarTextoOpcional('Loja', _ouNulo(item.loja)) ?? '',
      numeroNf:
          _ui.editarTextoOpcional('Número da nota', _ouNulo(item.numeroNf)) ??
          '',
      valorUnidade: _ui.editarNumeroOpcional(
        'Valor unidade',
        item.valorUnidade,
        minimo: 0,
      ),
      valorTotal: _ui.editarNumeroOpcional(
        'Valor total',
        item.valorTotal,
        minimo: 0,
      ),
      origem: item.origem,
      link: item.link,
    );
    await _compras.atualizar(corrigido);
    _ui.sucesso('Compra corrigida.');
  }

  static String? _ouNulo(String texto) => texto.isEmpty ? null : texto;

  ItemNota? _escolherId(List<ItemNota> itens) {
    while (true) {
      final r = _ui.perguntar('Digite o id da compra (Enter = voltar)');
      if (r.isEmpty) {
        return null;
      }
      final id = int.tryParse(r);
      for (final i in itens) {
        if (i.id == id) {
          return i;
        }
      }
      _ui.linha('  Esse id não está na lista.');
    }
  }

  // -------------------------------------------------------------------------
  // Ligação com o Caderno de Campo
  // -------------------------------------------------------------------------

  Future<void> _ligarInsumos() async {
    _ui.subtitulo('Insumos comprados x cadastro do Caderno');
    final repositorio = _insumos;
    if (repositorio == null) {
      _ui.aviso(
        'Abra pelo Caderno de Campo (dart run bin/caderno.dart) para usar '
        'esta opção.',
      );
      return;
    }
    final itens = await _doPeriodo();
    if (itens.isEmpty) {
      return;
    }
    final cadastro = await repositorio.listarTodos();
    final lista = insumosComprados(itens, cadastro);
    if (lista.isEmpty) {
      _ui.aviso('Nenhuma compra com espécie "Insumos" neste período.');
      return;
    }
    for (final linha in tabela(
      ['Insumo comprado', 'Tipo', 'Quantidade', 'Gasto', 'No Caderno'],
      [
        for (final c in lista)
          [
            c.produto,
            c.tipo,
            c.quantidades.entries
                .map((e) => '${quantidadeBr(e.value)} ${e.key}')
                .join(' + '),
            reais(c.totalGasto),
            c.cadastrado == null ? 'NÃO' : '#${c.cadastrado!.id}',
          ],
      ],
      aDireita: {2, 3},
      larguraMaxima: {0: 28, 1: 14},
    )) {
      _ui.linha(linha);
    }
    final faltam = lista.where((c) => c.cadastrado == null).toList();
    if (faltam.isEmpty) {
      _ui.sucesso('Todos os insumos comprados estão no cadastro.');
      return;
    }
    _ui.linha();
    if (!_ui.confirmar(
      'Cadastrar no Caderno os ${_plural(faltam.length, 'insumo')} que faltam?',
    )) {
      return;
    }
    final jaFeitos = <String>{};
    for (final c in faltam) {
      // O mesmo produto pode aparecer em mais de uma nota: cadastra uma vez.
      if (!jaFeitos.add('${c.produto.trim().toLowerCase()}|${c.tipo}')) {
        continue;
      }
      await repositorio.salvar(Insumo(nome: c.produto, tipo: c.tipo));
    }
    _ui.sucesso(
      '${_plural(faltam.length, 'insumo')} cadastrados. Eles já aparecem ao '
      'registrar uma aplicação.',
    );
  }
}

/// "1 compra", "3 compras".
String _plural(int quantidade, String singular) {
  if (quantidade == 1) {
    return '1 $singular';
  }
  final plural = singular.endsWith('l')
      ? '${singular.substring(0, singular.length - 1)}is'
      : '${singular}s';
  return '$quantidade $plural';
}
