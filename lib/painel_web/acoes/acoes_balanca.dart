import 'dart:io';

import 'package:caderno_fazenda/balanca/arquivo_balanca.dart';
import 'package:caderno_fazenda/balanca/balanca_repository.dart';
import 'package:caderno_fazenda/balanca/balanca_service.dart';
import 'package:caderno_fazenda/balanca/previa_balanca.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_colheita.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show dataIso;
import 'package:caderno_fazenda/painel_web/acoes/campos_do_formulario.dart';
import 'package:caderno_fazenda/painel_web/acoes/em_espera.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/balanca_colheita.dart';
import 'package:caderno_fazenda/repositories/memoria/estoque_auditoria_memoria.dart';

/// Um arquivo da balança que a pessoa mandou e ainda não guardou, com o que ela
/// já respondeu.
class ArquivoParaConferir {
  final ArquivoBalanca arquivo;
  EscolhasDaBalanca escolhas = const EscolhasDaBalanca();

  /// O que já estava anotado e a tela mostrou por último. Quem responde por
  /// todas de uma vez responde só por estas.
  List<ColheitaDoDia> repetidas = const [];

  /// O número de cada pessoa e de cada talhão nos campos da tela. Não muda,
  /// nem se alguém guardar uma parte do arquivo no meio.
  final Map<PessoaNaBalanca, int> pessoas;
  final Map<TalhaoNaBalanca, int> talhoes;

  ArquivoParaConferir(this.arquivo)
    : pessoas = _numerar(arquivo.pesagens.map((p) => p.pessoa)),
      talhoes = _numerar(arquivo.pesagens.map((p) => p.talhao));

  static Map<T, int> _numerar<T>(Iterable<T> itens) => {
    for (final (i, item) in itens.toSet().indexed) item: i,
  };

  /// O que veio no formulário de conferir.
  void responder(Map<String, List<String>> form) {
    final semResposta = form.marcado('cadastrar_todas') ? 'nova' : null;
    QuemE? quem(PessoaNaBalanca pessoa, int n) {
      if (!form.containsKey('pessoa_$n')) {
        return null;
      }
      return switch (form.texto('pessoa_$n') ?? semResposta) {
        'nova' => QuemE.nova(form.texto('nome_$n') ?? pessoa.nome),
        'fora' => const QuemE.deFora(),
        final id? when int.tryParse(id) != null => QuemE.daEquipe(
          int.parse(id),
        ),
        _ => null,
      };
    }

    escolhas = EscolhasDaBalanca(
      operacaoId: int.tryParse(form.texto('operacao_id') ?? ''),
      pessoas: {
        for (final MapEntry(key: pessoa, value: n) in pessoas.entries)
          pessoa: ?quem(pessoa, n),
      },
      talhoes: {
        for (final MapEntry(key: talhao, value: n) in talhoes.entries)
          if (form.texto('talhao_$n') case final escolhido?)
            talhao: escolhido == 'fora' ? null : int.tryParse(escolhido),
      },
      eAMesma: {
        for (final qual in repetidas)
          if (form.texto(campoDaRepetida(qual)) ?? form.texto('mesma_todas')
              case final resposta?)
            qual: resposta == 'sim',
      },
      semAsRecusadas: form.marcado('sem_recusadas'),
      visto: form.texto('visto'),
      conferi: form.texto('conferi'),
    );
  }
}

/// O campo com a resposta de uma colheita que já estava anotada.
String campoDaRepetida(ColheitaDoDia qual) =>
    'mesma_${qual.pessoaId}_${qual.talhaoId}_${dataIso(qual.dia)}';

/// O que a parte **Balança** da tela Colheita grava.
///
/// Os recados vão no endereço da página: nada de nome neles.
class AcoesBalanca {
  final BalancaService _balanca;
  final AuditoriaMemoria _auditoria;
  final EmEspera<ArquivoParaConferir> _emEspera;

  const AcoesBalanca(this._balanca, this._auditoria, this._emEspera);

  /// Lê o arquivo que chegou e devolve a senha dele, para a tela de conferir.
  Future<String> receber(HttpRequest req) async {
    final envio = await lerMultipart(
      req,
      limite: limiteBytesUploadCsv,
      grandeDemais:
          'Esse arquivo é grande demais (o máximo são 2 MB). Tire da balança '
          'um período menor.',
    );
    final arquivo = lerArquivosCsv(envio.arquivos).first;
    return _emEspera.guardar(
      ArquivoParaConferir(lerArquivoBalanca(arquivo.conteudo)),
    );
  }

  /// Para onde a tela volta quando não dá certo.
  static Map<String, String> aoDarErrado(Map<String, List<String>> form) => {
    'ver': 'balanca',
    'previa': ?form.texto('previa'),
    'arquivo': ?form.texto('arquivo'),
    'dia': ?form.texto('dia'),
  };

  Future<DepoisDaColheita> guardar(
    Map<String, List<String>> form, {
    required String por,
    int? criadoPor,
  }) async {
    final senha = form.texto('previa');
    final conferindo = _emEspera.ver(senha);
    if (conferindo == null) {
      // A tela diz que precisa escolher o arquivo de novo.
      return (ok: null, lugar: aoDarErrado(form), recibos: const <int>[]);
    }
    conferindo.responder(form);
    final (:importacao, :cadastradas, :jaAnotadas, :deFora) = await _balanca
        .guardar(
          conferindo.arquivo,
          conferindo.escolhas,
          por: por,
          criadoPor: criadoPor,
        );
    _emEspera.tirar(senha);
    _anotar('IMPORTACAO', importacao, 'guardada', por: por);
    for (final p in cadastradas) {
      _auditoria.registrar(
        tabela: 'pessoa_equipe',
        chaveRegistro: '${p.id}',
        acao: 'CADASTRO',
        resumo: 'Pessoa ${p.nome}, da balança',
        origem: por,
      );
    }
    final novas = cadastradas.length;
    return (
      ok: [
        'Balança de ${diasDaBalanca(importacao)} guardada: '
            '${somaPorExtenso(importacao.soma)}.',
        if (novas > 0)
          '$novas ${plural(novas, 'pessoa entrou', 'pessoas entraram')} na '
              'equipe.',
        if (jaAnotadas > 0)
          '$jaAnotadas ${plural(jaAnotadas, 'pesagem não somou', 'pesagens não somaram')}, '
              'porque a colheita já estava anotada.',
        if (deFora > 0)
          '$deFora ${plural(deFora, 'pesagem ficou', 'pesagens ficaram')} de '
              'fora: mande o mesmo arquivo de novo quando souber de quem '
              '${plural(deFora, 'é', 'são')}.',
      ].join(' '),
      lugar: {'ver': 'balanca', 'arquivo': '${importacao.id}'},
      recibos: const <int>[],
    );
  }

  Future<DepoisDaColheita> corrigir(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final id = form.id('arquivo', 'o arquivo');
    final quantas = await _balanca.corrigir(
      CorrecaoDaBalanca(
        importacaoId: id,
        marcadas: {
          for (final marcada in form['pesagem'] ?? const <String>[])
            if (marcada.split(':') case [final numero, final visto])
              int.tryParse(numero) ?? 0: visto,
        },
        pessoaId: int.tryParse(form.texto('pessoa_certa') ?? ''),
        talhaoId: int.tryParse(form.texto('talhao_certo') ?? ''),
        pesoAlqueireKg: form.numero(
          'peso_certo',
          'no peso do alqueire',
          exemplo: '31,5',
        ),
        naConta: switch (form.texto('conta')) {
          'tirar' => false,
          'voltar' => true,
          _ => null,
        },
        motivo: form.texto('motivo') ?? '',
        nosProximos: form.marcado('nos_proximos'),
      ),
      por: por,
      confirmado: form.confirmado,
    );
    final oQue =
        '$quantas ${plural(quantas, 'pesagem corrigida', 'pesagens corrigidas')}';
    _auditoria.registrar(
      tabela: 'importacao_balanca',
      chaveRegistro: '$id',
      acao: 'ALTERACAO',
      resumo: 'Balança: $oQue no arquivo nº $id',
      origem: por,
    );
    return (
      ok: '$oQue.',
      lugar: {'ver': 'balanca', 'arquivo': '$id', 'dia': ?form.texto('dia')},
      recibos: const <int>[],
    );
  }

  Future<DepoisDaColheita> desfazer(
    Map<String, List<String>> form, {
    required String por,
  }) async {
    final desfeita = await _balanca.desfazer(
      form.id('arquivo', 'o arquivo'),
      visto: form.texto('visto'),
      por: por,
    );
    _anotar('EXCLUSAO', desfeita, 'desfeita', por: por);
    return (
      ok:
          'Balança de ${diasDaBalanca(desfeita)} desfeita. Saiu da colheita: '
          '${somaPorExtenso(desfeita.soma)}.',
      lugar: const {'ver': 'balanca', 'pagina': '1'},
      recibos: const <int>[],
    );
  }

  void _anotar(
    String acao,
    ImportacaoBalanca importacao,
    String oQue, {
    required String por,
  }) => _auditoria.registrar(
    tabela: 'importacao_balanca',
    chaveRegistro: '${importacao.id}',
    acao: acao,
    resumo:
        'Balança de ${diasDaBalanca(importacao)} $oQue: '
        '${somaPorExtenso(importacao.soma)}',
    origem: por,
  );
}
