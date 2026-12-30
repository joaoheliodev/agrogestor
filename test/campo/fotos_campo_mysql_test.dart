@Tags(['mysql'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/fotos_campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/bomba_costal.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

/// Uma imagem de [tamanho] bytes em que cada pedaço é diferente do outro.
Uint8List _jpeg(int tamanho) => Uint8List.fromList([
  0xFF, 0xD8, 0xFF, 0xE0, //
  for (var i = 4; i < tamanho; i++) (i * 31 + i ~/ 251) & 0xFF,
]);

void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';

  group('fotos do celular no MySQL', skip: pode ? null : 'precisa de DB_HOST e CADERNO_TESTE_PODE_APAGAR=sim', () {
    late ConexaoMysql banco;
    late CampoRepositoryMysql campo;
    late FotosCampoRepositoryMysql fotos;
    late UsuarioCampo dono;
    late UsuarioCampo colega;
    late int talhao;
    late int operacao;
    late int bomba;
    late int insumo;
    final sufixo = DateTime.now().microsecondsSinceEpoch.toString();

    setUpAll(() async {
      banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
      final repos = Repositorios.mysql(banco);
      campo = CampoRepositoryMysql(banco);
      fotos = FotosCampoRepositoryMysql(banco);
      final auth = Autenticacao(
        campo,
        chaveAssinatura: 'chave-de-teste-com-mais-de-16',
        voltas: 10,
      );
      dono = await auth.criarUsuario(
        nome: 'Foto Dono $sufixo',
        papel: PapelUsuario.trabalhador,
        segredo: '123456',
      );
      colega = await auth.criarUsuario(
        nome: 'Foto Colega $sufixo',
        papel: PapelUsuario.trabalhador,
        segredo: '654321',
      );
      final area = await repos.areas.salvar(Area(nome: 'Área Foto $sufixo'));
      talhao = (await repos.talhoes.salvar(
        Talhao(nome: 'Talhão Foto $sufixo', hectares: 2, area: area),
      )).id!;
      operacao = (await repos.operacoes.salvar(
        Operacao(descricao: 'Aplicação Foto $sufixo'),
      )).id!;
      bomba = (await repos.aplicadores.salvar(
        BombaCostal(modelo: 'Bomba $sufixo', capacidadeMaximaL: 20),
      )).id!;
      insumo = (await repos.insumos.salvar(
        Insumo(nome: 'Insumo Foto $sufixo', tipo: 'Fungicida'),
      )).id!;
    });

    tearDownAll(() async => banco.fechar());

    Future<int> anotar(String codigo, List<String> codigosFotos) async =>
        (await campo.inserirLancamento(
          LancamentoCampo(
            codigo: '$codigo-$sufixo',
            usuarioId: dono.id!,
            data: DateTime(2026, 12, 11),
            operacaoId: operacao,
            aplicadorId: bomba,
            talhaoIds: [talhao],
            itens: [
              ItemLancamento(insumoId: insumo, quantidade: 1, unidade: 'L'),
            ],
            codigosFotos: codigosFotos,
            enviadoEm: DateTime.utc(2026, 12, 11, 12),
          ),
        )).id!;

    Future<List<(bool, bool)>> situacao(int lancamento) async => [
      for (final f
          in (await fotos.listarPorLancamentos([lancamento]))[lancamento] ?? [])
        (f.recebida, f.temImagem),
    ];

    Future<void> executar(String sql) =>
        banco.usar('preparar teste', (c) => c.execute(sql));

    test('a foto entra uma vez, na anotação de quem tirou', () async {
      final (a, b) = ('foto-a-$sufixo', 'foto-b-$sufixo');
      final id = await anotar('anotacao-foto', [a, b]);
      expect(await situacao(id), [(false, false), (false, false)]);

      final imagem = _jpeg(80 * 1024 + 7); // passa de um pedaço de leitura
      for (final (codigo, usuario) in [
        (a, colega.id!),
        ('nao-existe-$sufixo', dono.id!),
      ]) {
        final guardou = await fotos.guardar(
          codigo: codigo,
          usuarioId: usuario,
          imagem: imagem,
        );
        expect(guardou, isFalse, reason: codigo);
      }

      // A mesma foto pode chegar duas vezes ao mesmo tempo, ou de novo depois.
      Future<bool> mandar(Uint8List imagem) =>
          fotos.guardar(codigo: a, usuarioId: dono.id!, imagem: imagem);
      expect(await Future.wait([mandar(imagem), mandar(imagem)]), [true, true]);
      expect(await mandar(_jpeg(2048)), isTrue);

      expect(await situacao(id), [(true, true), (false, false)]);
      final [daFoto, semImagem] = (await fotos.listarPorLancamentos([id]))[id]!;
      expect(await fotos.imagem(daFoto.id), imagem);
      expect(await fotos.imagem(semImagem.id), isNull);
      expect(await fotos.listarPorLancamentos(const []), isEmpty);
    });

    test('código de foto repetido não segura a anotação', () async {
      final primeira = await anotar('repetida-1', ['foto-r-$sufixo']);
      final segunda = await anotar('repetida-2', ['foto-r-$sufixo']);
      expect(await situacao(primeira), [(false, false)]);
      expect(await situacao(segunda), isEmpty);
    });

    test('sem a imagem da cópia, a foto consta como recebida', () async {
      final id = await anotar('da-copia', ['foto-c-$sufixo']);
      await fotos.guardar(
        codigo: 'foto-c-$sufixo',
        usuarioId: dono.id!,
        imagem: _jpeg(100),
      );
      final [foto] = (await fotos.listarPorLancamentos([id]))[id]!;
      await executar(
        'DELETE FROM lancamento_campo_foto_conteudo '
        'WHERE id_lancamento_campo_foto = ${foto.id}',
      );
      expect(await situacao(id), [(true, false)]);
      expect(await fotos.imagem(foto.id), isNull);
    });

    test('apagar a anotação leva as fotos junto', () async {
      final id = await anotar('apagada', ['foto-d-$sufixo']);
      await fotos.guardar(
        codigo: 'foto-d-$sufixo',
        usuarioId: dono.id!,
        imagem: _jpeg(100),
      );
      final [foto] = (await fotos.listarPorLancamentos([id]))[id]!;
      await executar(
        'DELETE FROM lancamento_campo WHERE id_lancamento_campo = $id',
      );
      expect(await situacao(id), isEmpty);
      expect(await fotos.imagem(foto.id), isNull);
    });
  });
}
