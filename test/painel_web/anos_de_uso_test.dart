import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_copia.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/aplicacao_service.dart';
import 'package:caderno_fazenda/services/dose_informada.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:test/test.dart';

/// As listas que crescem com os anos: cada tela mostra um pedaço por vez, e a
/// página pedida no endereço nunca deixa a tela vazia.
void main() {
  late Repositorios repos;
  late DadosExemplo ex;
  late CampoRepositoryMemoria campo;
  late ComprasRepositoryMemoria compras;
  late ServidorPainel servidor;
  late HttpClient cliente;
  late Uri base;

  setUp(() async {
    repos = Repositorios.memoria();
    ex = await garantirDadosExemplo(repos);
    campo = CampoRepositoryMemoria();
    compras = ComprasRepositoryMemoria();
    servidor = ServidorPainel(
      ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.memoriaLocal,
        mensagemStatus: 'Teste local em memória',
      ),
      campo: campo,
      compras: compras,
    );
    await servidor.iniciar(porta: 0);
    base = Uri.parse(servidor.url!);
    cliente = HttpClient();
  });

  tearDown(() async {
    cliente.close(force: true);
    await servidor.fechar();
  });

  Future<String> abrir(String endereco) async {
    final req = await cliente.getUrl(base.resolve(endereco));
    final res = await req.close();
    final corpo = await utf8.decoder.bind(res).join();
    expect(res.statusCode, 200, reason: endereco);
    return corpo;
  }

  int linhas(String html) => RegExp('<tbody>.*?</tbody>', dotAll: true)
      .allMatches(html)
      .map((t) => '<tr'.allMatches(t.group(0)!).length)
      .fold(0, (a, b) => a > b ? a : b);

  Future<void> anotarNoCelular(
    int quantos, {
    SituacaoLancamento situacao = SituacaoLancamento.pendente,
  }) async {
    final quem = await campo.salvarUsuario(
      UsuarioCampo(
        nome: 'Fulano ${situacao.codigo}',
        papel: PapelUsuario.trabalhador,
        segredoHash: 'x',
      ),
    );
    for (var i = 1; i <= quantos; i++) {
      await campo.inserirLancamento(
        LancamentoCampo(
          codigo: 'anos-${situacao.codigo}-$i',
          usuarioId: quem.id!,
          data: DateTime(2026, 1, 1).add(Duration(days: i)),
          operacaoId: ex.operacao.id,
          aplicadorId: ex.drone.id,
          talhaoIds: [ex.chico1.id!],
          itens: [
            ItemLancamento(
              insumoId: ex.orkestra.id,
              quantidade: 1,
              unidade: 'L',
            ),
          ],
          enviadoEm: DateTime(2026, 1, 1).add(Duration(days: i, hours: 12)),
          situacao: situacao,
        ),
      );
    }
  }

  test('Aprovações: 20 por página, do mais antigo para o mais novo', () async {
    await anotarNoCelular(45);
    List<int> cartoes(String html) => [
      for (final m in RegExp('id="lancamento-([0-9]+)"').allMatches(html))
        int.parse(m.group(1)!),
    ];

    final primeira = await abrir('/?aba=aprovacoes');
    expect(cartoes(primeira), [for (var i = 1; i <= 20; i++) i]);
    expect(primeira, contains('Página 1 de 3'));

    final terceira = await abrir('/?aba=aprovacoes&pagina=3');
    expect(cartoes(terceira), [41, 42, 43, 44, 45]);
    expect(terceira, contains('Página 3 de 3'));

    // Quem aprova o último da página volta para a última que existe.
    expect(cartoes(await abrir('/?aba=aprovacoes&pagina=9')), hasLength(5));
    expect(cartoes(await abrir('/?aba=aprovacoes&pagina=-2')).first, 1);
  });

  test('Aprovações já decididas: 50 por página', () async {
    await anotarNoCelular(60, situacao: SituacaoLancamento.recusado);
    final primeira = await abrir('/?aba=aprovacoes&situacao=recusado');
    expect(linhas(primeira), 50);
    expect(primeira, contains('Página 1 de 2'));
    final segunda = await abrir('/?aba=aprovacoes&situacao=recusado&pagina=2');
    expect(linhas(segunda), 10);
  });

  test('Histórico e Correções mostram as aplicações aos poucos', () async {
    final servico = AplicacaoService(
      repos.operacoes,
      repos.aplicadores,
      repos.talhoes,
      repos.insumos,
      repos.aplicacoes,
      ParametrosOperacionais(toleranciaSobredosePercentual: 10),
    );
    for (var i = 0; i < 95; i++) {
      await servico.registrar(
        data: DateTime(2026, 7, 1).add(Duration(days: i)),
        operacaoId: ex.operacao.id!,
        aplicadorId: ex.drone.id!,
        talhaoIds: [ex.chico1.id!],
        doses: [
          DoseInformada(
            insumoId: ex.orkestra.id!,
            dosePrevista: 300,
            doseRealizada: 300,
            unidade: 'mL/ha',
          ),
        ],
        taxaLitrosPorHa: 10,
      );
    }

    final historico = await abrir('/?aba=historico&safra=2026/2027');
    expect(linhas(historico), 40);
    expect(historico, contains('95 aplicações.'));
    expect(historico, contains('Página 1 de 3'));
    // O link da página seguinte leva o filtro junto.
    expect(historico, contains('safra=2026%2F2027&amp;pagina=2'));
    final fim = await abrir('/?aba=historico&safra=2026/2027&pagina=77');
    expect(linhas(fim), 15);
    expect(fim, contains('Página 3 de 3'));

    final correcoes = await abrir('/?aba=correcoes&tipo=aplicacao');
    expect(linhas(correcoes), 50);
    expect(linhas(await abrir('/?aba=correcoes&tipo=aplicacao&pagina=2')), 45);
  });

  test('Serviços: 50 por página, com o filtro do período', () async {
    final desbrota = (await repos.operacoes.buscarPorDescricao('Desbrota'))!;
    final fulano = (await repos.pessoas.buscarPorNome('Fulano'))!;
    for (var i = 0; i < 70; i++) {
      await repos.servicos.salvar(
        Servico(
          operacao: desbrota,
          data: DateTime(2026, 3, 1).add(Duration(days: i % 28)),
          talhaoIds: [ex.chico1.id!],
          pessoas: [ProducaoPessoa(pessoaId: fulano.id!, quantidade: 10)],
          unidadeProducao: 'plantas',
        ),
      );
    }
    String lista(String html) =>
        html.substring(html.indexOf('id="sec-servicos-lista"'));
    const periodo = '/?aba=servicos&periodo=outro&de=2026-03-01&ate=2026-03-31';
    final primeira = lista(await abrir(periodo));
    expect(linhas(primeira), 50);
    expect(primeira, contains('Página 1 de 2'));
    expect(primeira, contains('de=2026-03-01'));
    expect(linhas(lista(await abrir('$periodo&pagina=2'))), 20);
  });

  test('Compras: 50 notas por vez, sem mandar a lista inteira', () async {
    await compras.adicionar([
      for (var i = 1; i <= 120; i++)
        ItemNota(
          produto: 'Produto $i',
          loja: 'Loja A',
          numeroNf: '$i',
          data: DateTime(2026, 1, 1).add(Duration(days: i)),
          valorTotal: 10,
        ),
    ]);
    Future<Map<String, dynamic>> pagina(int n) async =>
        jsonDecode(await abrir('/compras/api/notas?pagina=$n'))
            as Map<String, dynamic>;
    final primeira = await pagina(1);
    expect(primeira['total'], 120);
    expect(primeira['valor'], 1200);
    expect(primeira['paginas'], 3);
    expect(primeira['notas'], hasLength(50));
    final alem = await pagina(50);
    expect(alem['pagina'], 3);
    expect(alem['notas'], hasLength(20));
  });

  test('o lembrete da cópia aparece depois de 35 dias', () {
    final hoje = DateTime(2030, 3, 1, 8);
    DadosTelaCopia copiaDe(int dias, {bool temBanco = true}) => DadosTelaCopia(
      temBanco: temBanco,
      hoje: hoje,
      ultima: (
        feitaEm: DateTime(2030, 3, 1 - dias, 23, 59),
        feitaPor: 'Fulano',
        linhas: 10,
      ),
    );
    expect(copiaDe(0).atrasada, isFalse);
    expect(copiaDe(35).atrasada, isFalse);
    expect(copiaDe(36).atrasada, isTrue);
    expect(copiaDe(36).diasDesdeAUltima, 36);
    // Nunca baixou nenhuma.
    expect(DadosTelaCopia(temBanco: true, hoje: hoje).atrasada, isTrue);
    // Aberto só para teste, sem banco: não há o que copiar.
    expect(copiaDe(400, temBanco: false).atrasada, isFalse);
  });
}
