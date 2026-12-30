import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/ajuda/agente_deepseek.dart';
import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/campo/fotos_campo_repository_mysql.dart';
import 'package:caderno_fazenda/campo/segredo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/exceptions/systemagro_exception.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/bomba_costal.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

/// Servidor do registro de aplicações pelo celular.
///
/// O trabalhador abre `/` no celular e anota a aplicação; o administrador
/// abre `/aprovacoes` e aprova ou recusa. Veja `docs/campo/LEIA-ME.md`.
Future<void> main(List<String> argumentos) async {
  var porta = 8090;
  var endereco = '127.0.0.1';
  for (final arg in argumentos) {
    if (arg == '--ajuda' || arg == '-h') {
      stdout.writeln(_ajuda);
      return;
    } else if (arg.startsWith('--porta=')) {
      final lida = int.tryParse(arg.substring('--porta='.length));
      if (lida == null || lida < 1 || lida > 65535) {
        stderr.writeln('Porta inválida: $arg');
        exitCode = 64;
        return;
      }
      porta = lida;
    } else if (arg.startsWith('--endereco=')) {
      endereco = arg.substring('--endereco='.length);
    } else if (!_opcoes.contains(arg)) {
      stderr.writeln('Argumento desconhecido: $arg\n\n$_ajuda');
      exitCode = 64;
      return;
    }
  }

  final tentarMysql =
      argumentos.contains('--mysql') || argumentos.contains('--exigir-mysql');
  ResultadoInicializacaoBanco? inicio;
  ServidorCampo? servidor;
  try {
    inicio = await inicializarRepositorios(
      tentarMysql: tentarMysql,
      exigirMysql: argumentos.contains('--exigir-mysql'),
    );
    stdout.writeln(inicio.mensagemStatus);
    final conexao = inicio.conexao;
    final CampoRepository campo = conexao == null
        ? CampoRepositoryMemoria()
        : CampoRepositoryMysql(conexao);
    final FotosCampoRepository fotosCampo = conexao == null
        ? FotosCampoRepositoryMemoria(campo as CampoRepositoryMemoria)
        : FotosCampoRepositoryMysql(conexao);
    final auth = Autenticacao(campo, chaveAssinatura: _chaveDaSessao());

    if (argumentos.contains('--novo-usuario')) {
      await _novoUsuario(auth);
      return;
    }
    if (argumentos.contains('--usuarios')) {
      await _gerenciarUsuarios(campo, auth);
      return;
    }

    if (argumentos.contains('--exemplo') && conexao != null) {
      // Usuários de teste têm PIN conhecido: no banco de verdade seriam uma
      // porta aberta para qualquer um.
      stderr.writeln(
        '--exemplo é só para testar sem banco. Com o MySQL, cadastre as '
        'pessoas com --novo-usuario.',
      );
      exitCode = 64;
      return;
    }
    if (argumentos.contains('--exemplo')) {
      await garantirDadosExemplo(inicio.repositorios);
      await _segundaAreaDeExemplo(inicio.repositorios);
      await _usuariosDeExemplo(auth, campo);
    }

    final aprovacao = AprovacaoService(
      campo,
      inicio.repositorios,
      parametros: () =>
          ParametrosOperacionais(toleranciaSobredosePercentual: 10),
    );
    servidor = ServidorCampo(
      inicio.repositorios,
      campo,
      auth,
      aprovacao,
      fotosCampo: fotosCampo,
      cookieSeguro: argumentos.contains('--https'),
      agenteAjuda: AgenteAjuda.doAmbiente(),
    );
    await servidor.iniciar(porta: porta, endereco: endereco);
    // Em 0.0.0.0 o celular usa o IP do computador na rede (veja com
    // `ip addr` no Linux).
    final host = endereco == '0.0.0.0' ? 'IP-DESTE-COMPUTADOR' : endereco;
    final local = 'http://$host:$porta';
    stdout
      ..writeln('\nRegistro pelo celular pronto.')
      ..writeln('  Celular do trabalhador: $local/')
      ..writeln('  Aprovações:             $local/aprovacoes')
      ..writeln('  Dados dos lançamentos:  ${campo.origem}')
      ..writeln('Pressione Ctrl+C para encerrar.\n');
    if (conexao == null) {
      stdout.writeln(
        'Atenção: sem MySQL, tudo some quando o servidor fechar.\n',
      );
    }

    await esperarPedidoDeEncerrar();
  } on SystemAgroException catch (erro) {
    if (erro is DadoInvalidoException && !erro.campo.startsWith('DB_')) {
      // Dado digitado (PIN curto, nome vazio...): não é problema do banco.
      stderr.writeln('\nNão foi gravado: ${erro.mensagem}.');
    } else {
      stderr.writeln('\nFALHOU: ${diagnosticarErroBanco(erro)}');
    }
    exitCode = 1;
  } finally {
    await servidor?.fechar();
    await inicio?.conexao?.fechar();
  }
}

const _opcoes = {
  '--mysql',
  '--exigir-mysql',
  '--https',
  '--exemplo',
  '--novo-usuario',
  '--usuarios',
};

const _ajuda = '''
Registro de aplicações pelo celular (com aprovação do administrador).

Uso:
  dart run bin/campo.dart                 servidor em memória, porta 8090
  dart run bin/campo.dart --exemplo       com cadastro e usuários de teste
  dart run bin/campo.dart --mysql         grava no MySQL (precisa do .env)
  dart run bin/campo.dart --endereco=0.0.0.0
                                          aceita o celular no mesmo Wi-Fi
  dart run bin/campo.dart --porta=9000    outra porta
  dart run bin/campo.dart --https         cookie só por HTTPS (atrás do Caddy)
  dart run bin/campo.dart --mysql --novo-usuario
                                          cadastra trabalhador ou administrador
  dart run bin/campo.dart --mysql --usuarios
                                          lista, desativa ou troca PIN/senha

A chave das sessões vem de CAMPO_CHAVE_SESSAO (no .env). Sem ela, uma chave
nova é sorteada a cada início e todo mundo precisa entrar de novo.''';

String _chaveDaSessao() {
  final daMaquina = Platform.environment['CAMPO_CHAVE_SESSAO'];
  if (daMaquina != null && daMaquina.isNotEmpty) {
    return daMaquina;
  }
  final arquivo = File('.env');
  if (arquivo.existsSync()) {
    final chave = lerArquivoEnv(
      arquivo.readAsStringSync(),
    )['CAMPO_CHAVE_SESSAO'];
    if (chave != null && chave.isNotEmpty) {
      return chave;
    }
  }
  stdout.writeln(
    'Aviso: CAMPO_CHAVE_SESSAO não está no .env. Usando uma chave '
    'provisória (ao reiniciar, todos entram de novo).',
  );
  return textoAleatorio();
}

String? _perguntar(String texto, {bool esconder = false}) {
  stdout.write('$texto: ');
  if (esconder && stdin.hasTerminal) {
    stdin.echoMode = false;
  }
  try {
    final linha = stdin.readLineSync(encoding: utf8)?.trim();
    return (linha == null || linha.isEmpty) ? null : linha;
  } finally {
    if (esconder && stdin.hasTerminal) {
      stdin.echoMode = true;
      stdout.writeln();
    }
  }
}

Future<void> _novoUsuario(Autenticacao auth) async {
  stdout.writeln('\nNOVO USUÁRIO DO CELULAR (Enter em branco cancela)');
  final nome = _perguntar('Nome (como vai aparecer na lista)');
  if (nome == null) {
    return;
  }
  final tipo = _perguntar('1 = trabalhador (PIN), 2 = administrador (senha)');
  final papel = tipo == '2'
      ? PapelUsuario.administrador
      : PapelUsuario.trabalhador;
  final rotulo = papel == PapelUsuario.trabalhador
      ? 'PIN (6 números)'
      : 'Senha (pelo menos 8 letras)';
  final segredo = _perguntar(rotulo, esconder: true);
  if (segredo == null) {
    return;
  }
  if (_perguntar('Repita', esconder: true) != segredo) {
    stderr.writeln('Não confere. Nada foi gravado.');
    return;
  }
  final u = await auth.criarUsuario(
    nome: nome,
    papel: papel,
    segredo: segredo,
    por: 'terminal',
  );
  stdout.writeln('Pronto: ${u.nome} (${u.papel.codigo}), número ${u.id}.');
}

Future<void> _gerenciarUsuarios(
  CampoRepository campo,
  Autenticacao auth,
) async {
  final usuarios = await campo.listarUsuarios();
  stdout.writeln('\nUSUÁRIOS DO CELULAR');
  for (final u in usuarios) {
    final situacao = !u.ativo
        ? 'desativado'
        : Autenticacao.travado(u)
        ? 'TRAVADO: troque o PIN para liberar'
        : 'ativo';
    stdout.writeln('  ${u.id}. ${u.nome} (${u.papel.codigo}, $situacao)');
  }
  final id = int.tryParse(_perguntar('Número do usuário (Enter sai)') ?? '');
  final escolhido = usuarios.where((u) => u.id == id).firstOrNull;
  if (escolhido == null) {
    return;
  }
  final acao = _perguntar(
    '1 = ${escolhido.ativo ? 'desativar' : 'reativar'}, 2 = trocar PIN/senha',
  );
  if (acao == '1') {
    escolhido.ativo = !escolhido.ativo;
    if (!escolhido.ativo) {
      // Se for reativado depois, as sessões antigas continuam sem valer.
      escolhido.versaoSessao += 1;
    }
    await campo.salvarUsuario(escolhido);
    stdout.writeln(
      '${escolhido.nome}: ${escolhido.ativo ? 'ativo' : 'desativado'}.',
    );
  } else if (acao == '2') {
    final novo = _perguntar('Novo PIN ou senha', esconder: true);
    if (novo == null) {
      return;
    }
    if (_perguntar('Repita', esconder: true) != novo) {
      stderr.writeln('Não confere. Nada foi trocado.');
      return;
    }
    await auth.trocarSegredo(escolhido, novo, por: 'terminal');
    stdout.writeln('Trocado.');
  }
}

/// Segunda área com talhões e uma bomba costal, para testar Área -> Talhão
/// e mais de um equipamento. Não repete se já existir.
Future<void> _segundaAreaDeExemplo(Repositorios repos) async {
  final area =
      await repos.areas.buscarPorNome('Bela Vista') ??
      await repos.areas.salvar(Area(nome: 'Bela Vista'));
  for (final (nome, ha) in [('Encosta 1', 4.2), ('Baixada', 3.0)]) {
    if (await repos.talhoes.buscarPorAreaENome(area.id!, nome) == null) {
      await repos.talhoes.salvar(Talhao(nome: nome, hectares: ha, area: area));
    }
  }
  final bombas = await repos.aplicadores.listarPorTipo('bomba costal');
  if (bombas.isEmpty) {
    await repos.aplicadores.salvar(
      BombaCostal(modelo: 'Jacto PJH', capacidadeMaximaL: 20),
    );
  }
}

Future<void> _usuariosDeExemplo(
  Autenticacao auth,
  CampoRepository campo,
) async {
  final existentes = {for (final u in await campo.listarUsuarios()) u.nome};
  for (final (nome, papel, segredo) in [
    ('Trabalhador de teste', PapelUsuario.trabalhador, '123456'),
    ('Segundo trabalhador', PapelUsuario.trabalhador, '654321'),
    ('Administrador de teste', PapelUsuario.administrador, 'admin1234'),
  ]) {
    if (!existentes.contains(nome)) {
      await auth.criarUsuario(nome: nome, papel: papel, segredo: segredo);
    }
  }
  stdout.writeln(
    'Usuários de teste: "Trabalhador de teste" (PIN 123456), "Segundo '
    'trabalhador" (PIN 654321) e "Administrador de teste" (senha '
    'admin1234).',
  );
}
