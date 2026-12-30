@Tags(['mysql'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/fotos_campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/bomba_costal.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

Uint8List _jpegGrande(int tamanho) {
  final b = Uint8List(tamanho);
  b[0] = 0xFF;
  b[1] = 0xD8;
  b[2] = 0xFF;
  b[3] = 0xE0;
  for (var i = 4; i < tamanho; i++) {
    b[i] = (i * 31) & 0xFF;
  }
  return b;
}

void main() {
  final amb = Platform.environment;
  final pode =
      (amb['DB_HOST'] ?? '').isNotEmpty &&
      amb['CADERNO_TESTE_PODE_APAGAR'] == 'sim';

  group('fotos do celular no MySQL', skip: pode ? null : 'precisa de DB_HOST e CADERNO_TESTE_PODE_APAGAR=sim', () {
    late ConexaoMysql banco;
    late Repositorios repos;
    late CampoRepositoryMysql campo;
    late FotosCampoRepositoryMysql fotos;
    late UsuarioCampo dono;
    late UsuarioCampo outro;
    late Talhao talhao;
    late Operacao operacao;
    late int bomba;
    late Insumo insumo;
    final sufixo = DateTime.now().microsecondsSinceEpoch.toString();

    setUpAll(() async {
      banco = await ConexaoMysql.abrir(ConfiguracaoBanco.doAmbiente());
      repos = Repositorios.mysql(banco);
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
      outro = await auth.criarUsuario(
        nome: 'Foto Outro $sufixo',
        papel: PapelUsuario.trabalhador,
        segredo: '654321',
      );
      final area = await repos.areas.salvar(Area(nome: 'Área Foto $sufixo'));
      talhao = await repos.talhoes.salvar(
        Talhao(nome: 'Talhão Foto $sufixo', hectares: 2, area: area),
      );
      operacao = await repos.operacoes.salvar(
        Operacao(descricao: 'Aplicação Foto $sufixo'),
      );
      bomba = (await repos.aplicadores.salvar(
        BombaCostal(modelo: 'Bomba $sufixo', capacidadeMaximaL: 20),
      )).id!;
      insumo = await repos.insumos.salvar(
        Insumo(nome: 'Insumo Foto $sufixo', tipo: 'Fungicida'),
      );
    });

    tearDownAll(() async => banco.fechar());

    LancamentoCampo novoLanc(String codigo, List<String> codigosFotos) =>
        LancamentoCampo(
          codigo: codigo,
          usuarioId: dono.id!,
          data: DateTime(2026, 12, 11),
          operacaoId: operacao.id,
          aplicadorId: bomba,
          talhaoIds: [talhao.id!],
          itens: [
            ItemLancamento(insumoId: insumo.id, quantidade: 1, unidade: 'L'),
          ],
          codigosFotos: codigosFotos,
          enviadoEm: DateTime.utc(2026, 12, 11, 12),
        );

    test('lê foto > 32 KB em pedaços, protege dono e é idempotente', () async {
      final codFoto1 = 'mysql-foto-a-$sufixo';
      final codFoto2 = 'mysql-foto-b-$sufixo';
      final lanc = await campo.inserirLancamento(
        novoLanc('mysql-lanc-foto-$sufixo', [codFoto1, codFoto2]),
      );
      final lido = (await campo.buscarLancamento(lanc.id!))!;
      expect(lido.codigosFotos, [codFoto1, codFoto2]);

      // Outro trabalhador não grava foto alheia.
      final bloqueado = await fotos.gravarConteudo(
        codigo: codFoto1,
        usuarioId: outro.id!,
        bytes: _jpegGrande(1024),
      );
      expect(bloqueado, isNull);

      // Código repetido em outro lançamento dá DadoInvalidoException (1062).
      await expectLater(
        campo.inserirLancamento(novoLanc('mysql-lanc-dup-$sufixo', [codFoto1])),
        throwsA(isA<DadoInvalidoException>()),
      );

      // Foto de 80 KB (vários pedaços de 16 KB).
      final original = _jpegGrande(80 * 1024);
      final enviada = (await fotos.gravarConteudo(
        codigo: codFoto1,
        usuarioId: dono.id!,
        bytes: original,
        agora: DateTime.utc(2026, 12, 11, 12, 5),
      ))!;
      expect(enviada.recebida, isTrue);
      expect(enviada.temConteudo, isTrue);
      expect(enviada.tamanho, original.length);

      final recuperada = await fotos.lerConteudo(enviada.id);
      expect(recuperada, original);

      // Reenvio duplicado devolve a mesma linha sem sobrescrever os bytes.
      final dup = (await fotos.gravarConteudo(
        codigo: codFoto1,
        usuarioId: dono.id!,
        bytes: _jpegGrande(2048),
        agora: DateTime.utc(2026, 12, 11, 12, 10),
      ))!;
      expect(dup.id, enviada.id);
      expect(dup.tamanho, original.length);
      expect(await fotos.lerConteudo(enviada.id), original);

      // Listagem em lote distingue recebida vs pendente.
      final mapa = await fotos.listarPorLancamentos([lanc.id!]);
      final lista = mapa[lanc.id!]!;
      expect(lista, hasLength(2));
      expect(lista[0].recebida, isTrue);
      expect(lista[0].temConteudo, isTrue);
      expect(lista[1].recebida, isFalse);
      expect(lista[1].temConteudo, isFalse);

      // Simula restauração de backup sem tabela de blobs.
      await banco.usar(
        'apagar blob',
        (c) => c.execute(
          'DELETE FROM lancamento_campo_foto_conteudo '
          'WHERE id_lancamento_campo_foto = :id',
          {'id': enviada.id},
        ),
      );
      final semBlob = (await fotos.buscarPorId(enviada.id))!;
      expect(semBlob.recebida, isTrue);
      expect(semBlob.temConteudo, isFalse);
      expect(await fotos.lerConteudo(enviada.id), isNull);

      // Apagar o lançamento apaga as fotos em cascata.
      await banco.usar(
        'apagar lançamento',
        (c) => c.execute(
          'DELETE FROM lancamento_campo WHERE id_lancamento_campo = :id',
          {'id': lanc.id},
        ),
      );
      expect(await fotos.buscarPorCodigo(codFoto1), isNull);
      expect(await fotos.buscarPorCodigo(codFoto2), isNull);
    });
  });
}
