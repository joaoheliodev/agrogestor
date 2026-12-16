// Simulação de vários usuários ao mesmo tempo no servidor do celular.
//
// Sobe o ServidorCampo de verdade (HTTP numa porta livre) e solta, ao mesmo
// tempo, vários trabalhadores lançando aplicações e dois administradores
// aprovando e recusando. Confere no fim se nada duplicou, sumiu ou ficou
// pela metade, e grava cada pedido num JSON (para o replay no celular).
//
// Como rodar:
//   dart run test/carga/varios_usuarios.dart                  (em memória)
//   dart run test/carga/varios_usuarios.dart --mysql          (MySQL do .env/DB_*)
//   ... --saida=/tmp/simulacao.json   --trabalhadores=8   --por-pessoa=6
//
// Com --mysql cria cadastros e usuários com um sufixo único e deixa as
// linhas para trás: use só num banco de teste.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/bomba_costal.dart';
import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';

final _relogio = Stopwatch()..start();
final eventos = <Map<String, Object?>>[];
final problemas = <Map<String, Object?>>[];
var faseAtual = '';

void anotarProblema(String gravidade, String titulo, String detalhe) {
  problemas.add({
    'fase': faseAtual,
    'gravidade': gravidade,
    'titulo': titulo,
    'detalhe': detalhe,
  });
  stdout.writeln('  !! [$gravidade] $titulo: $detalhe');
}

void anotarOk(String titulo) {
  eventos.add({
    't': _relogio.elapsedMilliseconds,
    'fase': faseAtual,
    'ator': 'conferência',
    'tipo': 'conferencia',
    'texto': titulo,
    'status': 200,
    'ms': 0,
  });
  stdout.writeln('  ok $titulo');
}

/// Um celular ou uma aba do administrador: guarda o cookie de sessão.
class Cliente {
  final String nome;
  final String papel;
  final int porta;
  final String ip;
  final _http = HttpClient()..maxConnectionsPerHost = 4;
  String? sessao;

  Cliente(this.nome, this.papel, this.porta, {this.ip = '10.0.0.1'});

  Future<({int status, Object? json, int ms})> pedir(
    String metodo,
    String caminho, {
    Object? corpo,
    String acao = '',
  }) async {
    final inicio = _relogio.elapsedMilliseconds;
    final cronometro = Stopwatch()..start();
    int status;
    Object? json;
    try {
      final req = await _http.open(metodo, '127.0.0.1', porta, caminho);
      req.headers.set('x-forwarded-for', ip);
      if (sessao != null) {
        req.cookies.add(Cookie(cookieSessao, sessao!));
      }
      if (corpo != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(corpo));
      }
      final resp = await req.close();
      final texto = await resp.transform(utf8.decoder).join();
      status = resp.statusCode;
      for (final c in resp.cookies) {
        if (c.name == cookieSessao) {
          sessao = c.value.isEmpty ? null : c.value;
        }
      }
      try {
        json = texto.isEmpty ? null : jsonDecode(texto);
      } on FormatException {
        json = texto;
      }
    } catch (e) {
      status = 0;
      json = {'erro': '$e'};
    }
    final ms = cronometro.elapsedMilliseconds;
    eventos.add({
      't': inicio,
      'fase': faseAtual,
      'ator': nome,
      'papel': papel,
      'tipo': acao.isEmpty ? '$metodo $caminho' : acao,
      'status': status,
      'ms': ms,
      if (json is Map && json['erro'] != null) 'erro': json['erro'],
    });
    if (status == 500 || status == 0) {
      anotarProblema(
        'alta',
        'Erro no servidor',
        '$nome $metodo $caminho: $json',
      );
    }
    return (status: status, json: json, ms: ms);
  }

  void fechar() => _http.close(force: true);
}

class Cenario {
  final Repositorios repos;
  final CampoRepository campo;
  final ServidorCampo servidor;
  final Autenticacao auth;
  final List<UsuarioCampo> trabalhadores;
  final List<UsuarioCampo> admins;
  final Area area;
  final List<Talhao> talhoes;
  final Operacao operacao;
  final int bomba;
  final List<Insumo> insumos;
  final String sufixo;
  final ConexaoMysql? banco;

  Cenario(
    this.repos,
    this.campo,
    this.servidor,
    this.auth,
    this.trabalhadores,
    this.admins,
    this.area,
    this.talhoes,
    this.operacao,
    this.bomba,
    this.insumos,
    this.sufixo,
    this.banco,
  );

  int get porta => servidor.porta!;
}

Future<Cenario> montar({required bool mysql, required int quantos}) async {
  final sufixo = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  ConexaoMysql? banco;
  final Repositorios repos;
  final CampoRepository campo;
  if (mysql) {
    banco = await ConexaoMysql.abrir(ConfiguracaoBanco.carregar());
    repos = Repositorios.mysql(banco);
    campo = CampoRepositoryMysql(banco);
  } else {
    repos = Repositorios.memoria();
    campo = CampoRepositoryMemoria();
  }
  // PIN com o custo de verdade (120 mil voltas), para medir o login.
  final auth = Autenticacao(
    campo,
    chaveAssinatura: 'chave-simulacao-0123456789',
  );
  final aprovacao = AprovacaoService(
    campo,
    repos,
    parametros: () => ParametrosOperacionais(toleranciaSobredosePercentual: 10),
  );
  final nomes = [
    'Zé',
    'Tião',
    'Maria',
    'Dito',
    'Lurdes',
    'Preto',
    'Cida',
    'Juca',
    'Nego',
    'Fia',
    'Tonho',
    'Bia',
  ];
  final trabalhadores = <UsuarioCampo>[
    for (var i = 0; i < quantos; i++)
      await auth.criarUsuario(
        nome: '${nomes[i % nomes.length]} $sufixo$i',
        papel: PapelUsuario.trabalhador,
        segredo: '${100000 + i}',
      ),
  ];
  final admins = <UsuarioCampo>[
    for (final n in ['joao (PC)', 'joao (aba 2)'])
      await auth.criarUsuario(
        nome: '$n $sufixo',
        papel: PapelUsuario.administrador,
        segredo: 'senha-do-admin',
      ),
  ];
  final area = await repos.areas.salvar(Area(nome: 'Sede $sufixo'));
  final talhoes = <Talhao>[
    for (final (n, ha) in [('Chico1', 2.8), ('Chico2', 3.8), ('Baixada', 5.0)])
      await repos.talhoes.salvar(
        Talhao(nome: '$n $sufixo', hectares: ha, area: area),
      ),
  ];
  final operacao = await repos.operacoes.salvar(
    Operacao(descricao: 'Pulverização $sufixo'),
  );
  final bomba = (await repos.aplicadores.salvar(
    BombaCostal(modelo: 'Jacto $sufixo', capacidadeMaximaL: 20),
  )).id!;
  final insumos = [
    await repos.insumos.salvar(
      Insumo(nome: 'Orkestra $sufixo', tipo: 'Fungicida'),
    ),
    await repos.insumos.salvar(
      Insumo(nome: 'Boro $sufixo', tipo: 'Fertilizante'),
    ),
  ];
  final servidor = ServidorCampo(repos, campo, auth, aprovacao);
  await servidor.iniciar(porta: 0);
  return Cenario(
    repos,
    campo,
    servidor,
    auth,
    trabalhadores,
    admins,
    area,
    talhoes,
    operacao,
    bomba,
    insumos,
    sufixo,
    banco,
  );
}

Map<String, Object?> lancamento(Cenario c, String codigo, int n) {
  final talhao = c.talhoes[n % c.talhoes.length];
  return {
    'codigo': codigo,
    'data': '2026-12-15',
    'areaId': c.area.id,
    'operacaoId': c.operacao.id,
    'aplicadorIds': [c.bomba],
    'talhaoIds': [talhao.id],
    'itens': [
      {
        'insumoId': c.insumos[n % 2].id,
        'quantidade': (talhao.hectares * 0.5).toStringAsFixed(1),
        'unidade': 'L',
      },
    ],
    'tanques': 4,
    'horasAteChuva': null,
    'observacao': 'simulação',
  };
}

String fase(String nome) {
  faseAtual = nome;
  stdout.writeln('\n== $nome');
  return nome;
}

Future<void> rodar(Cenario c, {required int porPessoa}) async {
  final celulares = [
    for (final (i, t) in c.trabalhadores.indexed)
      Cliente(
        t.nome.split(' ').first,
        'trabalhador',
        c.porta,
        ip: '10.0.1.${i + 1}',
      ),
  ];
  final abas = [
    Cliente('Admin aba 1', 'administrador', c.porta, ip: '10.0.0.200'),
    Cliente('Admin aba 2', 'administrador', c.porta, ip: '10.0.0.201'),
  ];

  // ---------------------------------------------------------------------
  fase('1. Todo mundo entra ao mesmo tempo');
  final inicioLogin = _relogio.elapsedMilliseconds;
  final logins = await Future.wait([
    for (final (i, cel) in celulares.indexed)
      cel.pedir(
        'POST',
        '/api/entrar',
        acao: 'entrar',
        corpo: {'usuarioId': c.trabalhadores[i].id, 'segredo': '${100000 + i}'},
      ),
    for (final (i, aba) in abas.indexed)
      aba.pedir(
        'POST',
        '/api/entrar',
        acao: 'entrar',
        corpo: {'usuarioId': c.admins[i].id, 'segredo': 'senha-do-admin'},
      ),
  ]);
  final tempoLogin = _relogio.elapsedMilliseconds - inicioLogin;
  final falhasLogin = logins.where((r) => r.status != 200).length;
  final piorLogin = logins.map((r) => r.ms).reduce((a, b) => a > b ? a : b);
  if (falhasLogin > 0) {
    anotarProblema('alta', 'Login falhou', '$falhasLogin de ${logins.length}');
  } else {
    anotarOk(
      '${logins.length} pessoas entraram; o último esperou $piorLogin ms',
    );
  }
  if (piorLogin > 3000) {
    anotarProblema(
      'média',
      'Login em massa trava o servidor',
      '${logins.length} logins juntos levaram $tempoLogin ms; o último esperou '
          '$piorLogin ms (o cálculo do PIN roda na mesma linha que atende todo mundo)',
    );
  }
  // Enquanto 10 pessoas entram, um pedido simples (abrir a lista) espera?
  final pingInicio = _relogio.elapsedMilliseconds;
  final loginsDeNovo = [
    for (final (i, cel) in celulares.indexed)
      Cliente(
        '${cel.nome} (2º aparelho)',
        'trabalhador',
        c.porta,
        ip: '10.0.2.${i + 1}',
      )..pedir(
        'POST',
        '/api/entrar',
        acao: 'entrar de novo',
        corpo: {'usuarioId': c.trabalhadores[i].id, 'segredo': '${100000 + i}'},
      ),
  ];
  await Future<void>.delayed(const Duration(milliseconds: 20));
  // Outro isolate faz o papel de outro aparelho: mede o que o servidor
  // demora para responder uma coisa simples enquanto confere os PINs.
  final porta = c.porta;
  final msPing = await pingarEmOutroIsolate(porta);
  eventos.add({
    't': pingInicio + 20,
    'fase': faseAtual,
    'ator': 'Admin aba 1',
    'papel': 'administrador',
    'tipo': 'abre a lista de pessoas',
    'status': 200,
    'ms': msPing,
  });
  if (msPing > 1000) {
    anotarProblema(
      'média',
      'Todo mundo espera enquanto alguém entra',
      'abrir a lista de pessoas levou $msPing ms enquanto '
          '${loginsDeNovo.length} celulares entravam',
    );
  } else {
    anotarOk('lista de pessoas abriu em $msPing ms durante os logins');
  }
  await Future<void>.delayed(const Duration(seconds: 6));
  for (final cl in loginsDeNovo) {
    cl.fechar();
  }

  // ---------------------------------------------------------------------
  fase('2. Campo lançando enquanto dois administradores aprovam');
  final codigos = <String, List<String>>{};
  var lancando = true;
  final decisoes = <int, List<String>>{};
  final latenciasEnvio = <int>[];

  Future<void> trabalhador(int i) async {
    final cel = celulares[i];
    for (var n = 0; n < porPessoa; n++) {
      final codigo = 'sim-${c.sufixo}-$i-$n';
      (codigos[cel.nome] ??= []).add(codigo);
      final r = await cel.pedir(
        'POST',
        '/api/lancamentos',
        acao: 'envia lançamento',
        corpo: lancamento(c, codigo, i + n),
      );
      latenciasEnvio.add(r.ms);
      if (r.status != 200) {
        anotarProblema(
          'alta',
          'Lançamento não entrou',
          '${cel.nome}: ${r.json}',
        );
      }
      await Future<void>.delayed(
        Duration(milliseconds: 20 + (i * 13 + n * 7) % 60),
      );
    }
  }

  final prefixo = 'sim-${c.sufixo}-';
  Future<bool> temPendenteMeu() async =>
      (await c.campo.listarLancamentos(situacao: SituacaoLancamento.pendente))
          .any((l) => l.codigo.startsWith(prefixo));

  Future<void> administrador(int a) async {
    final aba = abas[a];
    while (lancando || await temPendenteMeu()) {
      final lista = await aba.pedir(
        'GET',
        '/api/admin/lancamentos',
        acao: 'abre a fila',
      );
      final itens = (lista.json is List) ? lista.json as List : const [];
      // As duas abas pegam os mesmos itens de propósito (o mais velho primeiro).
      for (final item
          in itens.reversed
              .where((x) => '${(x as Map)['codigo']}'.startsWith(prefixo))
              .take(3)) {
        final id = (item as Map)['id'] as int;
        final recusa = id % 5 == 0;
        var r = recusa
            ? await aba.pedir(
                'POST',
                '/api/admin/lancamentos/$id/recusar',
                acao: 'recusa #$id',
                corpo: {'motivo': 'dose errada'},
              )
            : await aba.pedir(
                'POST',
                '/api/admin/lancamentos/$id/aprovar',
                acao: 'aprova #$id',
                corpo: {'taxa': 150},
              );
        if (r.status == 409) {
          r = await aba.pedir(
            'POST',
            '/api/admin/lancamentos/$id/aprovar',
            acao: 'aprova mesmo assim #$id',
            corpo: {'taxa': 150, 'confirmado': true},
          );
        }
        if (r.status == 200) {
          (decisoes[id] ??= []).add(aba.nome);
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
  }

  final admins = [administrador(0), administrador(1)];
  await Future.wait([
    for (var i = 0; i < celulares.length; i++) trabalhador(i),
  ]);
  lancando = false;
  await Future.wait(admins);
  latenciasEnvio.sort();
  final p95 =
      latenciasEnvio[(latenciasEnvio.length * 0.95).floor().clamp(
        0,
        latenciasEnvio.length - 1,
      )];
  anotarOk('${latenciasEnvio.length} envios; 95% responderam em até $p95 ms');
  if (p95 > 2000) {
    anotarProblema('média', 'Envio lento com admin aprovando', 'p95 = $p95 ms');
  }
  final duplas = decisoes.entries.where((e) => e.value.length > 1).toList();
  if (duplas.isNotEmpty) {
    anotarProblema(
      'crítica',
      'Lançamento decidido duas vezes',
      duplas.map((e) => '#${e.key} por ${e.value}').join('; '),
    );
  } else {
    anotarOk('${decisoes.length} lançamentos decididos, cada um uma vez só');
  }

  // ---------------------------------------------------------------------
  fase('3. Fila offline: celular manda tudo de novo, 3 vezes de uma vez');
  await Future.wait([
    for (final cel in celulares)
      for (final codigo in codigos[cel.nome]!)
        for (var k = 0; k < 3; k++)
          cel.pedir(
            'POST',
            '/api/lancamentos',
            acao: 'reenvia da fila',
            corpo: lancamento(c, codigo, int.parse(codigo.split('-').last)),
          ),
    // e 2 lançamentos novos que chegam 3 vezes ao mesmo tempo
    for (final (i, cel) in celulares.indexed)
      for (var n = 0; n < 2; n++)
        for (var k = 0; k < 3; k++)
          cel.pedir(
            'POST',
            '/api/lancamentos',
            acao: 'novo, chega 3x',
            corpo: lancamento(c, 'sim-${c.sufixo}-$i-novo$n', n),
          ),
  ]);
  final todos = await c.campo.listarLancamentos(limite: 1000);
  final meus = todos
      .where((l) => l.codigo.startsWith('sim-${c.sufixo}-'))
      .toList();
  final esperado = celulares.length * (porPessoa + 2);
  final porCodigo = <String, int>{};
  for (final l in meus) {
    porCodigo[l.codigo] = (porCodigo[l.codigo] ?? 0) + 1;
  }
  final repetidos = porCodigo.entries.where((e) => e.value > 1).toList();
  if (meus.length != esperado || repetidos.isNotEmpty) {
    anotarProblema(
      'crítica',
      'Lançamento duplicado ou perdido',
      'esperava $esperado, tem ${meus.length}; repetidos: $repetidos',
    );
  } else {
    anotarOk('$esperado lançamentos, nenhum duplicado nem perdido');
  }

  // ---------------------------------------------------------------------
  fase('4. Dois celulares com o mesmo código ao mesmo tempo');
  for (var k = 0; k < 5; k++) {
    final codigo = 'sim-${c.sufixo}-igual-$k';
    final rs = await Future.wait([
      celulares[0].pedir(
        'POST',
        '/api/lancamentos',
        acao: 'mesmo código',
        corpo: lancamento(c, codigo, 0),
      ),
      celulares[1].pedir(
        'POST',
        '/api/lancamentos',
        acao: 'mesmo código',
        corpo: lancamento(c, codigo, 1),
      ),
    ]);
    final oks = rs.where((r) => r.status == 200).length;
    if (oks != 1) {
      anotarProblema(
        'alta',
        'Código repetido entre celulares',
        'rodada $k: ${rs.map((r) => '${r.status} ${r.json}').join(' | ')}',
      );
    }
  }
  anotarOk('código repetido: um entra, o outro recebe aviso');

  // ---------------------------------------------------------------------
  fase('5. Duas abas: uma aprova e a outra recusa no mesmo instante');
  final pendentes = (await c.campo.listarLancamentos(
    situacao: SituacaoLancamento.pendente,
  )).where((l) => l.codigo.startsWith('sim-${c.sufixo}-')).take(10).toList();
  var conflitosRuins = 0;
  for (final l in pendentes) {
    final rs = await Future.wait([
      abas[0].pedir(
        'POST',
        '/api/admin/lancamentos/${l.id}/aprovar',
        acao: 'aprova #${l.id}',
        corpo: {'taxa': 150, 'confirmado': true},
      ),
      abas[1].pedir(
        'POST',
        '/api/admin/lancamentos/${l.id}/recusar',
        acao: 'recusa #${l.id}',
        corpo: {'motivo': 'duplicado'},
      ),
      abas[1].pedir(
        'POST',
        '/api/admin/lancamentos/${l.id}/aprovar',
        acao: 'aprova #${l.id} (duplo clique)',
        corpo: {'taxa': 150, 'confirmado': true},
      ),
    ]);
    if (rs.where((r) => r.status == 200).length != 1) {
      conflitosRuins++;
    }
  }
  if (conflitosRuins > 0) {
    anotarProblema(
      'crítica',
      'Decisão dupla',
      '$conflitosRuins de ${pendentes.length}',
    );
  } else {
    anotarOk('${pendentes.length} disputas: sempre só uma decisão vale');
  }

  // ---------------------------------------------------------------------
  fase('6. Conferência do estoque e das aplicações');
  await conferirConsistencia(c);

  // ---------------------------------------------------------------------
  fase('7. PIN errado em rajada (alguém chutando o PIN)');
  final alvo = c.trabalhadores.last;
  final chute = Cliente(
    'Celular estranho',
    'trabalhador',
    c.porta,
    ip: '10.9.9.9',
  );
  final rajada = await Future.wait([
    for (var k = 0; k < 30; k++)
      chute.pedir(
        'POST',
        '/api/entrar',
        acao: 'chuta PIN',
        corpo: {'usuarioId': alvo.id, 'segredo': '${900000 + k}'},
      ),
  ]);
  final depois = await c.campo.buscarUsuario(alvo.id!);
  final conferidos = rajada
      .where((r) => '${(r.json as Map?)?['erro']}'.contains('PIN errado'))
      .length;
  if (conferidos > Autenticacao.errosParaBloquear) {
    anotarProblema(
      'média',
      'Rajada de PIN errado passa do limite',
      '$conferidos de 30 chutes foram conferidos (limite ${Autenticacao.errosParaBloquear}); '
          'bloqueios gravados: ${depois?.bloqueios}, bloqueado até: ${depois?.bloqueadoAte}',
    );
  } else {
    anotarOk('rajada: só $conferidos chutes conferidos antes de bloquear');
  }

  // ---------------------------------------------------------------------
  fase('8. Celulares da fazenda no mesmo Wi-Fi (mesmo endereço)');
  final wifi = '177.10.20.30';
  final errados = Cliente(
    'Tião (digita errado)',
    'trabalhador',
    c.porta,
    ip: wifi,
  );
  for (var k = 0; k < 20; k++) {
    await errados.pedir(
      'POST',
      '/api/entrar',
      acao: 'erra o PIN',
      corpo: {
        'usuarioId': c.trabalhadores[k % (c.trabalhadores.length - 1)].id,
        'segredo': '999999',
      },
    );
  }
  final certo = Cliente(
    'Maria (PIN certo, mesmo Wi-Fi)',
    'trabalhador',
    c.porta,
    ip: wifi,
  );
  final rCerto = await certo.pedir(
    'POST',
    '/api/entrar',
    acao: 'entra com PIN certo',
    corpo: {'usuarioId': c.trabalhadores[2].id, 'segredo': '${100002}'},
  );
  if (rCerto.status != 200) {
    anotarProblema(
      'média',
      'Erros de um bloqueiam todos no mesmo Wi-Fi',
      'depois de 20 PINs errados (espalhados entre vários nomes) no mesmo '
          'endereço, quem digitou certo recebeu: ${(rCerto.json as Map?)?['erro']}',
    );
  } else {
    anotarOk('PIN certo entra mesmo com erros de outros no mesmo Wi-Fi');
  }

  // ---------------------------------------------------------------------
  fase('9. Admin troca o PIN enquanto o celular tenta o PIN velho');
  var pinPerdido = 0;
  for (var k = 0; k < 8; k++) {
    final pessoa = c.trabalhadores[3];
    final novo = '${700000 + k}';
    final antigo = Cliente(
      '${pessoa.nome.split(' ').first} (PIN velho)',
      'trabalhador',
      c.porta,
      ip: '10.3.0.$k',
    );
    await Future.wait([
      for (var j = 0; j < 3; j++)
        antigo.pedir(
          'POST',
          '/api/entrar',
          acao: 'tenta PIN velho',
          corpo: {'usuarioId': pessoa.id, 'segredo': '55555$j'},
        ),
      abas[0].pedir(
        'POST',
        '/api/admin/cadastros/trocar-pin',
        acao: 'troca PIN',
        corpo: {'usuarioId': pessoa.id, 'pin': novo},
      ),
    ]);
    final atual = await c.campo.buscarUsuario(pessoa.id!);
    final novoNovo = Cliente(
      '${pessoa.nome.split(' ').first} (PIN novo)',
      'trabalhador',
      c.porta,
      ip: '10.4.0.$k',
    );
    final r = await novoNovo.pedir(
      'POST',
      '/api/entrar',
      acao: 'entra com PIN novo',
      corpo: {'usuarioId': pessoa.id, 'segredo': novo},
    );
    if (r.status != 200) {
      pinPerdido++;
      stdout.writeln(
        '    rodada $k: ${r.json} (bloqueado até ${atual?.bloqueadoAte})',
      );
    }
    antigo.fechar();
    novoNovo.fechar();
  }
  if (pinPerdido > 0) {
    anotarProblema(
      'alta',
      'PIN novo some quando o celular tenta o velho na mesma hora',
      'em $pinPerdido de 8 rodadas o PIN novo não funcionou: a tentativa errada '
          'regravou o usuário inteiro com o PIN antigo por cima',
    );
  } else {
    anotarOk('PIN novo sempre vale');
  }

  // ---------------------------------------------------------------------
  fase('10. Dois administradores cadastram a mesma coisa ao mesmo tempo');
  Future<int> duplo(
    String rota,
    Map<String, Object?> corpo,
    String nome,
  ) async {
    final rs = await Future.wait([
      abas[0].pedir(
        'POST',
        '/api/admin/cadastros/$rota',
        acao: 'cadastra $nome',
        corpo: corpo,
      ),
      abas[1].pedir(
        'POST',
        '/api/admin/cadastros/$rota',
        acao: 'cadastra $nome',
        corpo: corpo,
      ),
    ]);
    return rs.where((r) => r.status == 200).length;
  }

  final s = c.sufixo;
  final resultados = {
    'área': await duplo('area', {'nome': 'Nova área $s'}, 'área'),
    'trabalho': await duplo('operacao', {'nome': 'Capina $s'}, 'trabalho'),
    'produto': await duplo('insumo', {
      'nome': 'Produto novo $s',
      'tipo': 'Herbicida',
    }, 'produto'),
    'talhão': await duplo('talhao', {
      'areaId': c.area.id,
      'nome': 'Novo talhão $s',
      'hectares': 2,
    }, 'talhão'),
    'trabalhador': await duplo('trabalhador', {
      'nome': 'Novato $s',
      'pin': '246810',
    }, 'trabalhador'),
  };
  final duplicados = resultados.entries
      .where((e) => e.value > 1)
      .map((e) => e.key)
      .toList();
  if (duplicados.isNotEmpty) {
    anotarProblema(
      'média',
      'Cadastro duplicado por dois admins',
      'ficaram 2 iguais de: ${duplicados.join(', ')}',
    );
  } else {
    anotarOk('cadastro simultâneo: só um de cada');
  }

  for (final cl in [...celulares, ...abas, chute, errados, certo]) {
    cl.fechar();
  }
}

Future<void> conferirConsistencia(Cenario c) async {
  final meus = (await c.campo.listarLancamentos(limite: 1000))
      .where((l) => l.codigo.startsWith('sim-${c.sufixo}-'))
      .toList();
  final aprovados = meus
      .where((l) => l.situacao == SituacaoLancamento.aprovado)
      .toList();
  final semAplicacao = aprovados.where((l) => l.aplicacaoId == null).toList();
  final ids = aprovados.map((l) => l.aplicacaoId).whereType<int>().toList();
  final unicos = ids.toSet();
  final aplicacoes = await c.repos.aplicacoes.listarTodos();
  final talhoesSim = c.talhoes.map((t) => t.id).toSet();
  final aplicacoesSim = aplicacoes
      .where((a) => a.talhoes.any((t) => talhoesSim.contains(t.id)))
      .toList();
  if (semAplicacao.isNotEmpty) {
    anotarProblema(
      'crítica',
      'Aprovado sem aplicação',
      '${semAplicacao.map((l) => l.id)}',
    );
  }
  if (unicos.length != ids.length) {
    anotarProblema('crítica', 'Duas aprovações na mesma aplicação', '$ids');
  }
  if (aplicacoesSim.length != aprovados.length) {
    anotarProblema(
      'crítica',
      'Estoque não bate',
      '${aprovados.length} aprovados mas ${aplicacoesSim.length} aplicações gravadas',
    );
  } else {
    anotarOk(
      '${aprovados.length} aprovados = ${aplicacoesSim.length} aplicações '
      '(estoque desconta certo); '
      '${meus.where((l) => l.situacao == SituacaoLancamento.recusado).length} recusados, '
      '${meus.where((l) => l.pendente).length} pendentes',
    );
  }
}

Future<int> pingarEmOutroIsolate(int porta) =>
    Isolate.run(() => _pingar(porta));

Future<int> _pingar(int porta) async {
  final http = HttpClient();
  final cr = Stopwatch()..start();
  final req = await http.get('127.0.0.1', porta, '/api/pessoas');
  await (await req.close()).drain<void>();
  http.close(force: true);
  return cr.elapsedMilliseconds;
}

Future<void> main(List<String> args) async {
  final mysql = args.contains('--mysql');
  String? opcao(String nome) => args
      .where((a) => a.startsWith('--$nome='))
      .map((a) => a.substring(nome.length + 3))
      .firstOrNull;
  final quantos = int.parse(opcao('trabalhadores') ?? '8');
  final porPessoa = int.parse(opcao('por-pessoa') ?? '6');
  final saida = opcao('saida');

  stdout.writeln(
    'Simulação: $quantos trabalhadores + 2 administradores, '
    '${mysql ? 'MySQL' : 'memória'}',
  );
  final c = await montar(mysql: mysql, quantos: quantos);
  _relogio.reset();
  try {
    await rodar(c, porPessoa: porPessoa);
  } catch (e, pilha) {
    stderr.writeln('Simulação parou: $e\n$pilha');
    rethrow;
  } finally {
    await c.servidor.fechar();
    try {
      await c.banco?.fechar();
    } catch (_) {}
  }
  stdout.writeln('\n${problemas.length} problema(s) encontrados.');
  if (saida != null) {
    File(saida).writeAsStringSync(
      const JsonEncoder.withIndent(' ').convert({
        'banco': mysql ? 'MySQL 8 (TLS)' : 'memória',
        'trabalhadores': [
          for (final t in c.trabalhadores) t.nome.split(' ').first,
        ],
        'eventos': eventos,
        'problemas': problemas,
      }),
    );
    stdout.writeln('Eventos gravados em $saida (${eventos.length}).');
  }
  exit(problemas.isEmpty ? 0 : 1);
}
