import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/conferencia_notas.dart';
import 'package:caderno_fazenda/notas/consultas_compras.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/nfe_xml.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/painel/pagina_painel.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/moldura_painel.dart';
import 'package:caderno_fazenda/painel_web/protecao_pedidos.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/util/um_por_vez.dart';

/// As compras no navegador: a tela "Compras e notas" (resumo, notas, gastos,
/// preços, importar, conferir) e a pequena API em JSON que ela usa.
///
/// Toda conta é feita aqui, pelas mesmas funções do menu do terminal
/// (`consultas_compras.dart`, `nfe_xml.dart`...): a página só desenha.
class ServidorCompras {
  final ComprasRepository compras;
  final DateTime Function() agora;

  /// Ajuste na página antes de enviar (o painel online usa para ligar a tela
  /// ao app instalável).
  final String Function(String html)? ajustarPagina;

  ServidorCompras(
    this.compras, {
    DateTime Function()? agora,
    this.ajustarPagina,
  }) : agora = agora ?? DateTime.now;

  /// Quantas notas a tela mostra de cada vez.
  static const notasPorPagina = 50;

  /// O maior envio aceito: cabem centenas de notas em XML ou a planilha
  /// inteira de muitos anos.
  static const tamanhoMaximoEnvio = 24 * 1024 * 1024;

  /// Quem grava espera a vez: duas pessoas importando a mesma planilha ao
  /// mesmo tempo gravariam tudo em dobro.
  final _gravacoes = UmPorVez();

  Future<List<ItemNota>>? _lidas;
  final _desdeALeitura = Stopwatch();

  /// Descarta a leitura guardada na memória (usado ao enviar notas novas de
  /// outro lugar do painel).
  void limparCache() => _lidas = null;

  /// Todas as compras. A tela pede várias contas de uma vez e cada uma leria a
  /// tabela inteira, então a leitura vale por meio minuto. Quem vai gravar lê
  /// [deNovo].
  Future<List<ItemNota>> _todas({bool deNovo = false}) {
    final lidas = _lidas;
    if (!deNovo &&
        lidas != null &&
        _desdeALeitura.elapsed < const Duration(seconds: 30)) {
      return lidas;
    }
    final leitura = compras.listarTodos();
    _lidas = leitura;
    _desdeALeitura
      ..reset()
      ..start();
    // Leitura que falhou não fica guardada.
    unawaited(
      leitura.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_lidas, leitura)) {
            _lidas = null;
          }
        },
      ),
    );
    return leitura;
  }

  /// Abre o servidor na [porta] e devolve o [HttpServer] já escutando, só no
  /// próprio computador.
  Future<HttpServer> iniciar({int porta = 8080}) async {
    final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, porta);
    servidor.listen(atender);
    return servidor;
  }

  /// Atende um pedido HTTP. Com [prefixo] (ex.: `/compras`), a tela funciona
  /// dentro de outro servidor, no endereço `/compras/`, com o [menu] dele.
  Future<void> atender(
    HttpRequest pedido, {
    String prefixo = '',
    Future<ContextoMenu> Function()? menu,
  }) async {
    var caminho = pedido.uri.path;
    final resposta = pedido.response;
    if (prefixo.isNotEmpty) {
      if (caminho == prefixo) {
        // Sem a barra no fim, os endereços relativos da página quebrariam.
        resposta.statusCode = HttpStatus.movedPermanently;
        resposta.headers.set(HttpHeaders.locationHeader, '$prefixo/');
        await resposta.close();
        return;
      }
      if (caminho.startsWith(prefixo)) {
        caminho = caminho.substring(prefixo.length);
      }
    }
    if (await tentarServirAtivo(pedido, caminho)) {
      return;
    }
    try {
      if (!caminho.startsWith('/api/')) {
        if (caminho != '/' || pedido.method == 'POST') {
          resposta.statusCode = HttpStatus.notFound;
          resposta.headers.contentType = ContentType.text;
          resposta.write('Esta página não existe.');
          return;
        }
        final html = paginaDeCompras(menu: await menu?.call());
        porCabecalhosDePagina(resposta.headers);
        resposta.write(ajustarPagina?.call(html) ?? html);
        return;
      }
      if (caminho == '/api/exportar.csv') {
        final itens = maisRecentes(await _todas(deNovo: true));
        resposta.headers
          ..contentType = ContentType('text', 'csv', charset: 'utf-8')
          ..set(
            'Content-Disposition',
            'attachment; filename="nf_${dataIso(agora())}.csv"',
          );
        resposta.write(escreverPlanilha(itens));
        return;
      }
      final corpo = pedido.method == 'POST' ? await _lerCorpo(pedido) : '';
      final dados = await responder(
        pedido.method,
        caminho,
        pedido.uri.queryParameters,
        corpo,
      );
      _escreverJson(resposta, HttpStatus.ok, dados);
    } on _ErroDoPedido catch (erro) {
      _escreverJson(resposta, erro.status, {'erro': erro.mensagem});
    } on SystemAgroException catch (erro) {
      _escreverJson(resposta, HttpStatus.badRequest, {
        'erro': fraseNaTela(erro),
      });
    } catch (erro, pilha) {
      // O detalhe fica no registro de erros: pode ter dado digitado.
      RegistroErros.registrar('compras ${pedido.method} $caminho', erro, pilha);
      _escreverJson(resposta, HttpStatus.internalServerError, {
        'erro': 'Não deu certo agora. O problema ficou anotado; tente de novo.',
      });
    } finally {
      await resposta.close();
    }
  }

  static void _escreverJson(HttpResponse resposta, int status, Object? dados) {
    resposta
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(dados));
  }

  static Future<String> _lerCorpo(HttpRequest pedido) async {
    final bytes = BytesBuilder(copy: false);
    try {
      await for (final pedaco in pedido.timeout(const Duration(minutes: 1))) {
        if (bytes.length + pedaco.length > tamanhoMaximoEnvio) {
          throw const _ErroDoPedido(
            'É muita coisa de uma vez. Mande menos arquivos.',
            status: HttpStatus.requestEntityTooLarge,
          );
        }
        bytes.add(pedaco);
      }
    } on TimeoutException {
      throw const _ErroDoPedido(
        'A internet caiu no meio do envio. Nada foi gravado; tente de novo.',
        status: HttpStatus.requestTimeout,
      );
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }

  /// A API, separada do HTTP para dar para testar sem abrir porta.
  Future<Object?> responder(
    String metodo,
    String caminho,
    Map<String, String> parametros,
    String corpo,
  ) async {
    if (metodo == 'POST') {
      return _gravacoes.fazer(() async {
        try {
          return await _receber(caminho, corpo, await _todas(deNovo: true));
        } on FormatException {
          throw const _ErroDoPedido('Não deu para ler o que foi enviado.');
        } finally {
          _lidas = null;
        }
      });
    }
    final todos = await _todas();
    final periodo = _periodo(parametros);
    final itens = periodo.filtrar(todos);
    switch ((metodo, caminho)) {
      case ('GET', '/api/resumo'):
        return _resumo(todos, itens, periodo);
      case ('GET', '/api/meses'):
        return [
          for (final m in gastosPorMes(itens))
            {
              'rotulo': m.rotulo,
              'ano': m.ano,
              'mes': m.mes,
              'total': m.total,
              'compras': m.linhas,
            },
        ];
      case ('GET', '/api/grupos'):
        return switch (parametros['por']) {
          'loja' => [for (final g in agrupar(itens, (i) => i.loja)) _grupo(g)],
          'produto' => [
            for (final g in agrupar(itens, (i) => i.produto)) _grupo(g),
          ],
          _ => [
            for (final g in agrupar(itens, (i) => i.especie))
              {
                ..._grupo(g),
                'partes': [
                  for (final parte in agrupar(g.itens, (i) => i.descricao))
                    _grupo(parte),
                ],
              },
          ],
        };
      case ('GET', '/api/produtos'):
        return [
          for (final (nome, vezes) in produtosParecidos(
            itens,
            parametros['busca'] ?? '',
          ).take(30))
            {'nome': nome, 'vezes': vezes},
        ];
      case ('GET', '/api/preco'):
        final h = historicoDePreco(itens, parametros['produto'] ?? '');
        if (h == null) {
          return null;
        }
        return {
          'produto': h.produto,
          'unidade': h.unidade,
          'menor': h.menor,
          'maior': h.maior,
          'medio': h.medio,
          'variacaoTotal': h.variacaoTotal,
          'pontos': [
            for (final p in h.pontos)
              {..._item(p.item), 'preco': p.preco, 'variacao': p.variacao},
          ],
        };
      case ('GET', '/api/notas'):
        return _notas(itens, parametros);
      case ('GET', '/api/conferencia'):
        return [
          for (final p in conferirCompras(todos))
            {
              'tipo': p.tipo.name,
              'titulo': p.tipo.titulo,
              'detalhe': p.detalhe,
              'linhas': [for (final i in p.itens.take(5)) _item(i)],
            },
        ];
    }
    throw _ErroDoPedido('Endereço desconhecido: $metodo $caminho');
  }

  Future<Object?> _receber(
    String caminho,
    String corpo,
    List<ItemNota> todos,
  ) async {
    switch (caminho) {
      case '/api/xml/previa':
        return _previaXml(corpo, todos);
      case '/api/xml/gravar':
        return _gravarLinhas(corpo, todos);
      case '/api/planilha/previa':
        return _previaPlanilha(corpo, todos);
      case '/api/planilha/gravar':
        return _gravarPlanilha(corpo, todos);
      case '/api/duplicadas/apagar':
        var apagadas = 0;
        for (final p in conferirCompras(todos)) {
          if (p.tipo == TipoProblema.duplicada) {
            for (final copia in p.itens.skip(1)) {
              if (await compras.remover(copia.id!)) {
                apagadas++;
              }
            }
          }
        }
        return {'apagadas': apagadas};
    }
    throw _ErroDoPedido('Endereço desconhecido: POST $caminho');
  }

  /// Uma página da lista de notas, com a busca e o tipo escolhido. O que não
  /// passa no filtro vem marcado, para a tela mostrar a nota inteira mas somar
  /// só o que foi pedido.
  Map<String, Object?> _notas(
    List<ItemNota> itens,
    Map<String, String> parametros,
  ) {
    final busca = (parametros['q'] ?? '').trim();
    final achados = busca.isEmpty ? itens : procurar(itens, busca);
    // "-" escolhe o que ainda não tem tipo.
    final tipo = switch (parametros['tipo']) {
      '-' => '',
      final escolhido => escolhido,
    };
    final passam = Set<ItemNota>.identity()
      ..addAll(
        tipo == null
            ? achados
            : achados.where((i) => normalizar(i.especie) == normalizar(tipo)),
      );
    final notas = [
      for (final n in comprasPorNota(itens))
        if (n.itens.any(passam.contains)) n,
    ];
    final paginas = (notas.length / notasPorPagina).ceil();
    final int pagina = (int.tryParse(parametros['pagina'] ?? '') ?? 1).clamp(
      1,
      max(1, paginas),
    );
    double soma(Iterable<ItemNota> lista) =>
        lista.fold(0, (s, i) => s + (i.valorTotal ?? 0));
    return {
      'total': notas.length,
      'valor': soma(passam),
      'pagina': pagina,
      'paginas': paginas,
      'tipos': [
        for (final g in agrupar(achados, (i) => i.especie, vazio: ''))
          {
            'nome': g.nome,
            'total': g.total,
            'notas': comprasPorNota(g.itens).length,
          },
      ],
      'notas': [
        for (final n
            in notas.skip((pagina - 1) * notasPorPagina).take(notasPorPagina))
          {
            'loja': n.loja,
            'numero': n.numero,
            'data': n.data == null ? null : dataBr(n.data!),
            'total': n.total,
            'doFiltro': soma(n.itens.where(passam.contains)),
            'itens': [
              for (final i in n.itens)
                {..._item(i), if (!passam.contains(i)) 'fora': true},
            ],
          },
      ],
    };
  }

  Periodo _periodo(Map<String, String> p) {
    final inicio = lerDataBr(p['inicio']);
    final fim = lerDataBr(p['fim']);
    if (inicio == null && fim == null) {
      return const Periodo.tudo();
    }
    return Periodo(
      inicio,
      fim,
      p['nome'] ??
          'De ${inicio == null ? '...' : dataBr(inicio)} a '
              '${fim == null ? '...' : dataBr(fim)}',
    );
  }

  Map<String, Object?> _resumo(
    List<ItemNota> todos,
    List<ItemNota> itens,
    Periodo periodo,
  ) {
    final r = resumir(itens);
    final datas = [for (final i in todos) ?i.data]..sort();
    final maior = r.maiorCompra;
    return {
      'totalDeCompras': todos.length,
      'primeiraDataGeral': datas.isEmpty ? null : dataIso(datas.first),
      'ultimaDataGeral': datas.isEmpty ? null : dataIso(datas.last),
      'hoje': dataIso(agora()),
      'periodo': periodo.descricao,
      'total': r.total,
      'linhas': r.linhas,
      'notas': r.notas,
      'primeiraData': r.primeiraData == null ? null : dataBr(r.primeiraData!),
      'ultimaData': r.ultimaData == null ? null : dataBr(r.ultimaData!),
      'mediaPorMes': r.mediaPorMes,
      'maiorCompra': maior == null ? null : _item(maior),
      'especies': [for (final g in r.topEspecies) _grupo(g)],
      'lojas': [for (final g in r.topLojas) _grupo(g)],
      'ultimas': [for (final i in maisRecentes(itens).take(8)) _item(i)],
      'problemas': conferirCompras(todos)
          .where((p) => p.tipo.mudaOTotal)
          .length,
    };
  }

  Map<String, Object?> _grupo(Grupo g) {
    final q = g.quantidadeTotal;
    return {
      'nome': g.nome,
      'total': g.total,
      'percentual': g.percentual,
      'compras': g.itens.length,
      'notas': g.quantidadeDeNotas,
      'quantidade': q?.quantidade,
      'unidade': q?.unidade,
    };
  }

  static Map<String, Object?> _item(ItemNota i) {
    return {
      'id': i.id,
      'produto': i.produto,
      'data': i.data == null ? null : dataBr(i.data!),
      'quantidade': i.quantidade,
      'unidade': i.unidade,
      'unidadeCurta': i.unidadeCurta,
      'especie': i.especie,
      'descricao': i.descricao,
      'loja': i.loja,
      'numeroNf': i.numeroNf,
      'valorUnidade': i.valorUnidade,
      'valorTotal': i.valorTotal,
      'origem': i.origem,
      'link': i.link,
    };
  }

  /// A lista que a tela mandou no [corpo].
  static List<Map<String, dynamic>> _lista(String corpo) {
    final lista = jsonDecode(corpo);
    if (lista is List && lista.every((l) => l is Map<String, dynamic>)) {
      return lista.cast();
    }
    throw const FormatException();
  }

  static ItemNota _deJson(Map<String, dynamic> j) {
    double? n(Object? v) =>
        v is num? ? v?.toDouble() : throw const FormatException();
    return ItemNota(
      produto: (j['produto'] ?? '').toString(),
      data: lerDataBr(j['data']?.toString()),
      quantidade: n(j['quantidade']),
      unidade: (j['unidade'] ?? 'Unidade').toString(),
      especie: (j['especie'] ?? '').toString(),
      descricao: (j['descricao'] ?? '').toString(),
      loja: (j['loja'] ?? '').toString(),
      numeroNf: (j['numeroNf'] ?? '').toString(),
      valorUnidade: n(j['valorUnidade']),
      valorTotal: n(j['valorTotal']),
      origem: (j['origem'] ?? origemNotaFiscal).toString(),
      link: (j['link'] ?? '').toString(),
    );
  }

  Object _previaXml(String corpo, List<ItemNota> todos) {
    final arquivos = _lista(corpo);
    final historico = HistoricoCompras(todos);
    final escolhidas = <String>{};
    return [
      for (final a in arquivos)
        () {
          try {
            final nota = lerNotaXml(a['conteudo'].toString());
            final linhas = linhasDaNota(nota, historico);
            // O mesmo arquivo baixado duas vezes: "nota.xml" e "nota (1).xml".
            final repetida =
                linhas.isNotEmpty &&
                !escolhidas.add(linhas.first.item.chaveNota);
            return {
              'arquivo': a['nome'],
              'numero': nota.numero,
              'loja': linhas.isEmpty ? nota.fantasia : linhas.first.item.loja,
              'data': nota.data == null ? null : dataBr(nota.data!),
              'valorNota': nota.valorNota,
              'avisos': nota.avisos,
              'jaExiste': linhas.isNotEmpty && linhas.first.notaJaExiste,
              'repetida': repetida,
              'linhas': [
                for (final l in linhas)
                  {
                    ..._item(l.item),
                    'original': l.textoOriginal,
                    'fonte': l.fonte,
                    'observacoes': l.observacoes,
                  },
              ],
            };
          } on NotaInvalidaException catch (erro) {
            return {'arquivo': a['nome'], 'erro': erro.mensagem};
          } on DadoInvalidoException catch (erro) {
            return {'arquivo': a['nome'], 'erro': erro.mensagem};
          }
        }(),
    ];
  }

  Future<Object> _gravarLinhas(String corpo, List<ItemNota> todos) async {
    final linhas = _lista(corpo);
    final itens = [for (final l in linhas) _deJson(l)];
    // Entre a prévia e o botão, outra pessoa pode ter guardado a mesma nota, ou
    // a internet caiu depois de gravar e a pessoa apertou de novo.
    final guardadas = {for (final i in todos) i.chaveNota};
    for (final (n, item) in itens.indexed) {
      if (linhas[n]['jaExiste'] != true && guardadas.contains(item.chaveNota)) {
        throw _ErroDoPedido(
          'A nota ${item.numeroNf} de ${item.loja} já foi guardada. '
          'Escolha o arquivo de novo para conferir.',
          status: HttpStatus.conflict,
        );
      }
    }
    await compras.adicionar(itens);
    return {'gravadas': itens.length};
  }

  Object _previaPlanilha(String corpo, List<ItemNota> todos) {
    final LeituraPlanilha leitura;
    try {
      leitura = lerPlanilha(corpo);
    } on FormatException catch (erro) {
      throw _ErroDoPedido(erro.message);
    }
    _recusarVazia(leitura);
    final (limpos, repetidas) = semDuplicadas(leitura.itens);
    final existentes = {for (final i in todos) i.chaveDuplicata};
    return {
      'lidas': leitura.itens.length,
      'vazias': leitura.linhasVazias,
      'repetidas': repetidas,
      'total': resumir(limpos).total,
      'novas': limpos
          .where((i) => !existentes.contains(i.chaveDuplicata))
          .length,
      'jaGuardadas': todos.length,
      'avisos': leitura.avisos,
    };
  }

  /// Uma planilha só com o cabeçalho, em "Trocar tudo", apagava todas as
  /// compras.
  static void _recusarVazia(LeituraPlanilha leitura) {
    if (leitura.itens.isEmpty) {
      throw _ErroDoPedido(
        'A planilha não tem nenhuma compra. Nada foi mudado.'
        '${leitura.avisos.isEmpty ? '' : ' ${leitura.avisos.first}'}',
      );
    }
  }

  Future<Object> _gravarPlanilha(String corpo, List<ItemNota> todos) async {
    final pedido = jsonDecode(corpo);
    if (pedido is! Map) {
      throw const FormatException();
    }
    final leitura = lerPlanilha(pedido['csv'].toString());
    _recusarVazia(leitura);
    final (limpos, _) = semDuplicadas(leitura.itens);
    if (pedido['modo'] == 'trocar') {
      await compras.substituirTudo(limpos);
      return {'gravadas': limpos.length};
    }
    final existentes = {for (final i in todos) i.chaveDuplicata};
    final novas = limpos
        .where((i) => !existentes.contains(i.chaveDuplicata))
        .toList();
    await compras.adicionar(novas);
    return {'gravadas': novas.length};
  }
}

class _ErroDoPedido implements Exception {
  final String mensagem;
  final int status;

  const _ErroDoPedido(this.mensagem, {this.status = HttpStatus.badRequest});
}
