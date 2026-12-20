// Servidor de teste do painel ONLINE, em memória, para a bateria
// test/navegador/app_online.mjs. Não é para produção: cria usuários com
// senha conhecida.
//
//   dart run test/navegador/painel_online_servidor.dart   (porta 8085)
import 'dart:io';

import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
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
    dono: 'Administradora Teste',
    folha: FolhaRepositoryMemoria(_folhaInventada()),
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

/// Folha com nomes e valores inventados (a de verdade nunca entra no git).
DadosFolha _folhaInventada() {
  LancamentoFolha l(Competencia mes, String nome, double bruto, double liq) =>
      LancamentoFolha(
        mes: mes,
        funcionario: nome,
        salarioBase: bruto,
        proventos: bruto,
        totalDescontos: bruto - liq,
        liquido: liq,
        fgts: bruto * 0.08,
      );
  const out = Competencia(2026, 10);
  const nov = Competencia(2026, 11);
  return DadosFolha(
    lancamentos: [
      for (final mes in [out, nov]) ...[
        l(mes, 'Funcionária Navegador Um', 2800, 2345.67),
        l(mes, 'Funcionário Navegador Dois', 2100, 1876.54),
        l(mes, 'Funcionário Navegador Três com Nome Bem Comprido', 1900, 1700),
      ],
    ],
    guias: [
      const GuiasDoMes(mes: out, guiaInss: 1500, fgtsMes: 544),
      const GuiasDoMes(mes: nov, guiaInss: 1500, fgtsMes: 544),
    ],
    ocorrencias: [
      const OcorrenciaFolha(
        mes: nov,
        funcionario: 'Funcionário Navegador Dois',
        texto: 'Férias de 10 a 29/11',
      ),
    ],
  );
}
