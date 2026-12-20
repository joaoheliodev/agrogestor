// Servidor de teste do painel ONLINE, em memória, para a bateria
// test/navegador/app_online.mjs. Não é para produção: cria usuários com
// senha conhecida.
//
//   dart run test/navegador/painel_online_servidor.dart   (porta 8085)
import 'dart:io';

import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

Future<void> main(List<String> argumentos) async {
  final porta = int.tryParse(Platform.environment['PORTA'] ?? '') ?? 8085;
  final repos = Repositorios.memoria(avisoOffline: 'teste do navegador');
  await garantirDadosExemplo(repos);
  final servidor = ServidorPainel(
    ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.mysqlOfflineFallback,
      mensagemStatus: 'teste do navegador',
      instrucaoReconexao: '',
    ),
    chaveSessaoCampo: 'chave-de-teste-do-navegador',
    dominios: {'fazenda.example.com'},
  );
  await servidor.autenticacaoCampo.criarUsuario(
    nome: 'Administradora Teste',
    papel: PapelUsuario.administrador,
    segredo: 'senha-forte-1',
  );
  await servidor.autenticacaoCampo.criarUsuario(
    nome: 'Fulano Teste',
    papel: PapelUsuario.trabalhador,
    segredo: '123456',
  );
  await servidor.iniciar(porta: porta);
  stdout.writeln('Painel online de teste em ${servidor.url}');
  await esperarPedidoDeEncerrar();
  await servidor.fechar();
}
