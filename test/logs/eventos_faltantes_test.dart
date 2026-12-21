import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/planilha_folha_csv.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../campo/ajuda_campo.dart';

List<Map<String, Object?>> _lerEventos() {
  final arquivo = File(RegistroSeguranca.caminho);
  if (!arquivo.existsSync()) {
    return [];
  }
  return [
    for (final linha in LineSplitter.split(arquivo.readAsStringSync()))
      if (linha.trim().isNotEmpty) jsonDecode(linha) as Map<String, Object?>,
  ];
}

DadosFolha _folhaFicticia() {
  const dez = Competencia(2026, 12);
  return DadosFolha(
    lancamentos: [
      const LancamentoFolha(
        mes: dez,
        codigo: '901',
        funcionario: 'Fulano Salario Secreto',
        cargo: 'Tratorista',
        vinculo: 'CLT',
        situacao: 'Ativo',
        salarioBase: 4321.99,
        proventos: 4321.99,
        inssDescontado: 410.00,
        totalDescontos: 410.00,
        liquido: 3911.99,
        fgts: 345.76,
      ),
      const LancamentoFolha(
        mes: dez,
        codigo: '902',
        funcionario: 'Beltrano Confidencial',
        cargo: 'Operador',
        vinculo: 'CLT',
        situacao: 'Ativo',
        salarioBase: 5678.50,
        proventos: 5678.50,
        inssDescontado: 520.00,
        totalDescontos: 520.00,
        liquido: 5158.50,
        fgts: 454.28,
      ),
    ],
  );
}

({String body, String contentType}) _envioCsv(String nome, String csv) {
  const limite = '----TesteEventosFolha';
  final body =
      '--$limite\r\n'
      'Content-Disposition: form-data; name="arquivo"; filename="$nome"\r\n'
      'Content-Type: text/csv\r\n\r\n'
      '$csv\r\n'
      '--$limite--\r\n';
  return (body: body, contentType: 'multipart/form-data; boundary=$limite');
}

String? _sessaoDe(List<String> cookies) {
  for (final c in cookies) {
    if (c.startsWith('$cookieSessao=')) {
      final valor = c.substring(cookieSessao.length + 1).split(';').first;
      return valor.isEmpty ? null : valor;
    }
  }
  return null;
}

Future<({int status, String? location, List<String> cookies})> _pedir(
  HttpClient cliente,
  String metodo,
  Uri url, {
  String? form,
  ({String body, String contentType})? multipart,
  String? sessao,
}) async {
  final req = await cliente.openUrl(metodo, url);
  req.followRedirects = false;
  req.headers.set('Host', 'fazenda.example.com');
  req.headers.set('Origin', 'https://fazenda.example.com');
  if (sessao != null) {
    req.headers.set(HttpHeaders.cookieHeader, '$cookieSessao=$sessao');
  }
  if (multipart != null) {
    req.headers.set(HttpHeaders.contentTypeHeader, multipart.contentType);
    req.add(utf8.encode(multipart.body));
  } else if (form != null) {
    req.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
      charset: 'utf-8',
    );
    req.write(form);
  }
  final res = await req.close();
  await res.drain<void>();
  return (
    status: res.statusCode,
    location: res.headers.value(HttpHeaders.locationHeader),
    cookies: res.headers[HttpHeaders.setCookieHeader] ?? const <String>[],
  );
}

void main() {
  late Directory pasta;
  late String caminhoOriginal;

  setUp(() {
    pasta = Directory.systemTemp.createTempSync('eventos_faltantes_');
    caminhoOriginal = RegistroSeguranca.caminho;
    RegistroSeguranca.caminho = '${pasta.path}/seguranca.log';
  });

  tearDown(() {
    RegistroSeguranca.caminho = caminhoOriginal;
    pasta.deleteSync(recursive: true);
  });

  group('sessoes_encerradas', () {
    test('encerrarSessoes incrementa versaoSessao, invalida sessão e cookie de '
        'aparelho e registra o evento com campos esperados', () async {
      final a = await AmbienteCampo.criar();
      final sessao = await a.auth.entrar(
        a.trabalhador.id!,
        '123456',
        origem: '198.51.100.20',
      );
      final aparelho = a.auth.aparelhoDepoisDeEntrar(sessao, null)!;
      final versaoAntes = a.trabalhador.versaoSessao;

      await a.auth.encerrarSessoes(
        a.trabalhador,
        por: a.admin.nome,
        porId: a.admin.id,
        origem: '203.0.113.10',
        motivo: 'celular_perdido',
      );

      // Sessão antiga não vale mais e versaoSessao subiu.
      expect(a.trabalhador.versaoSessao, versaoAntes + 1);
      expect(await a.auth.usuarioDaSessao(sessao), isNull);

      // Cookie de aparelho conhecido também fica inválido com a nova versão.
      a.trabalhador.bloqueadoAte = a.agora.add(const Duration(hours: 1));
      await a.campo.salvarUsuario(a.trabalhador);
      await expectLater(
        a.auth.entrar(a.trabalhador.id!, '123456', aparelho: aparelho),
        throwsA(
          isA<AcessoNegadoException>().having(
            (e) => e.mensagem,
            'mensagem',
            contains('bloqueado'),
          ),
        ),
      );

      final evento = _lerEventos().singleWhere(
        (e) => e['evento'] == 'sessoes_encerradas',
      );
      expect(evento, {
        'quando': a.agora.toUtc().toIso8601String(),
        'origem': 'systemagro-campo',
        'evento': 'sessoes_encerradas',
        'motivo': 'celular_perdido',
        'usuario_id': a.trabalhador.id,
        'usuario': a.trabalhador.nome,
        'papel': PapelUsuario.trabalhador.codigo,
        'por_id': a.admin.id,
        'por': a.admin.nome,
        'ip': '203.0.113.10',
      });
    });

    test(
      'encerrarSessoes continua funcionando sem parâmetros opcionais',
      () async {
        final a = await AmbienteCampo.criar();
        final sessao = await a.auth.entrar(a.trabalhador.id!, '123456');

        await a.auth.encerrarSessoes(a.trabalhador);

        expect(await a.auth.usuarioDaSessao(sessao), isNull);
        final evento = _lerEventos().singleWhere(
          (e) => e['evento'] == 'sessoes_encerradas',
        );
        expect(evento['usuario_id'], a.trabalhador.id);
        expect(evento['usuario'], a.trabalhador.nome);
        expect(evento['papel'], PapelUsuario.trabalhador.codigo);
        expect(evento.containsKey('por'), isFalse);
        expect(evento.containsKey('por_id'), isFalse);
        expect(evento.containsKey('ip'), isFalse);
        expect(evento.containsKey('motivo'), isFalse);
      },
    );
  });

  group('folha_importada', () {
    test(
      'confirmarImportacao avisa aoImportar apenas após gravar e com total de '
      'linhas',
      () async {
        var agora = DateTime(2026, 12, 20, 10);
        final acoes = AcoesFolha(FolhaRepositoryMemoria(), agora: () => agora);
        final token = await acoes.prepararImportacao([
          ArquivoCsvEnviado('folha.csv', escreverFolha(_folhaFicticia())),
        ], sessao: 's');

        int? linhasRecebidas;
        await acoes.confirmarImportacao(
          token,
          sessao: 's',
          aoImportar: (linhas) => linhasRecebidas = linhas,
        );
        expect(linhasRecebidas, 2);
      },
    );

    test(
      'rota /acao/folha/importar-confirmar emite folha_importada sem salários '
      'nem nomes da planilha',
      () async {
        final repos = Repositorios.memoria(avisoOffline: 'teste');
        final folha = FolhaRepositoryMemoria();
        final servidor = ServidorPainel(
          ResultadoInicializacaoBanco(
            repositorios: repos,
            modo: ModoConexaoBanco.mysqlOfflineFallback,
            mensagemStatus: 'teste',
            instrucaoReconexao: '',
          ),
          chaveSessaoCampo: 'chave-de-teste-com-16-letras',
          dominios: {'fazenda.example.com'},
          dono: 'Dono Exemplo',
          folha: folha,
        );
        final dono = await servidor.autenticacaoCampo.criarUsuario(
          nome: 'Dono Exemplo',
          papel: PapelUsuario.administrador,
          segredo: 'senha-forte-1',
        );
        await servidor.iniciar(porta: 0);
        addTearDown(servidor.fechar);

        final cliente = HttpClient();
        addTearDown(cliente.close);
        final base = Uri.parse(servidor.url!);

        // Entra como dono
        var r = await _pedir(
          cliente,
          'POST',
          base.resolve('/entrar'),
          form: 'usuario_id=${dono.id}&senha=senha-forte-1',
        );
        expect(r.status, HttpStatus.seeOther);
        final sessao = _sessaoDe(r.cookies)!;

        // Abre a folha com reconfirmação de senha
        r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/folha/abrir'),
          form: 'senha=senha-forte-1',
          sessao: sessao,
        );
        expect(r.status, HttpStatus.seeOther);

        // Envia prévia com nomes e salários fictícios distintos
        final csv = escreverFolha(_folhaFicticia());
        r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/folha/importar-previa'),
          sessao: sessao,
          multipart: _envioCsv('Folha 2026 - dez.csv', csv),
        );
        final token = Uri.parse(r.location!).queryParameters['previa'];
        expect(token, isNotNull, reason: r.location);

        // Antes de confirmar não há folha_importada
        expect(
          _lerEventos().where((e) => e['evento'] == 'folha_importada'),
          isEmpty,
        );

        // Confirma importação
        r = await _pedir(
          cliente,
          'POST',
          base.resolve('/acao/folha/importar-confirmar'),
          form: 'previa=$token',
          sessao: sessao,
        );
        expect(r.status, HttpStatus.seeOther);

        final bruto = File(RegistroSeguranca.caminho).readAsStringSync();
        final evento = _lerEventos().singleWhere(
          (e) => e['evento'] == 'folha_importada',
        );

        expect(evento['origem'], 'systemagro-campo');
        expect(evento['evento'], 'folha_importada');
        expect(evento['motivo'], 'linhas:2');
        expect(evento['usuario_id'], dono.id);
        expect(evento['usuario'], 'Dono Exemplo');
        expect(evento['papel'], PapelUsuario.administrador.codigo);
        expect(evento['ip'], isNotEmpty);
        expect(
          evento.keys,
          unorderedEquals([
            'quando',
            'origem',
            'evento',
            'motivo',
            'usuario_id',
            'usuario',
            'papel',
            'ip',
          ]),
        );

        // Garantia estrita: nada da planilha (salários, valores, nomes) no log.
        // Exclui o carimbo `quando` para não coincidir ao acaso com
        // microssegundos do relógio.
        final semQuando = jsonEncode([
          for (final e in _lerEventos())
            {
              for (final par in e.entries)
                if (par.key != 'quando') par.key: par.value,
            },
        ]);
        for (final sensivel in [
          'Fulano Salario Secreto',
          'Beltrano Confidencial',
          '4321',
          '5678',
          '3911',
          '5158',
          '410',
          '520',
          '345',
          '454',
          'Tratorista',
          'Operador',
        ]) {
          expect(semQuando, isNot(contains(sensivel)));
        }
      },
    );
  });
}
