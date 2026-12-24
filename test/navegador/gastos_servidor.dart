// Servidor de teste com um ano de gastos inventados, em memória, para ver a
// tela Gastos cheia e para a bateria test/navegador/gastos.mjs. Não é para
// produção.
//
//   dart run test/navegador/gastos_servidor.dart   (porta 8088)
import 'dart:io';

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show agoraEmBrasilia, hojeEmBrasilia;
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/gastos_da_colheita_despesas.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

import '../ajuda/fazenda_com_gastos.dart';
import '../ajuda/recibo_exemplo.dart';

/// Nomes inventados.
const _fixos = ['Beltrano', 'Ciclana', 'Fulano', 'Sicrano', 'Deltrano'];

Future<void> main() async {
  final porta = int.tryParse(Platform.environment['PORTA'] ?? '') ?? 8088;
  final repos = Repositorios.memoria(avisoOffline: 'teste do navegador');
  final guardados = DespesasRepositoryMemoria();
  final recibos = RecibosRepositoryMemoria();
  final gastos = DespesasService(guardados, agora: agoraEmBrasilia);
  await garantirDadosExemplo(repos);
  final equipe = [
    for (final nome in _fixos)
      await repos.pessoas.salvar(PessoaEquipe(nome: '$nome de Teste')),
  ];
  await _umaSemanaDeColheita(repos, gastos);
  await lancarUmAnoDeGastos(gastos, pessoas: [for (final p in equipe) p.id!]);
  final comRecibo = (await gastos.carregar()).contasDoMes.last;
  await recibos.guardar(
    comRecibo.id!,
    [NovoRecibo('recibo.png', fotoDeTeste())],
    por: 'Secretária de teste',
    em: agoraEmBrasilia(),
  );

  final servidor = ServidorPainel(
    ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.mysqlConectado,
      mensagemStatus: 'teste do navegador',
      instrucaoReconexao: '',
    ),
    despesas: guardados,
    recibos: recibos,
  );
  await servidor.iniciar(porta: porta);
  stdout.writeln('Painel dos gastos de teste em ${servidor.url}');
  await esperarPedidoDeEncerrar();
  await servidor.fechar();
}

Future<void> _umaSemanaDeColheita(
  Repositorios repos,
  DespesasService gastos,
) async {
  final colheita = ColheitaService(repos, gastos: ColheitaNosGastos(gastos));
  final hoje = hojeEmBrasilia();
  DateTime ha(int dias) => DateTime(hoje.year, hoje.month, hoje.day - dias);
  final talhao = (await repos.talhoes.listarTodos()).first;
  await colheita.salvarMedidas([
    MedidaAlqueire(
      talhaoId: talhao.id!,
      valeDesde: ha(30),
      pesoKg: 30,
      valor: 30,
    ),
  ]);
  final servico = (await colheita.servicosDeColheita()).single;
  final turma = [
    for (final nome in const ['Ana', 'Bento', 'Célia'])
      await repos.pessoas.salvar(
        PessoaEquipe(
          nome: '$nome Temporária de Teste',
          vinculo: VinculoPessoa.temporario,
          dataEntrada: ha(12),
        ),
      ),
  ];
  for (var dias = 8; dias >= 2; dias--) {
    await colheita.lancar(
      NovaColheita(
        data: ha(dias),
        talhaoId: talhao.id!,
        operacaoId: servico.id!,
        emQuilos: false,
        porPessoa: {
          for (final (i, p) in turma.indexed) p.id!: 3.5 + (i + dias) % 4 * 0.5,
        },
      ),
    );
  }
  await colheita.fecharAcerto(
    pessoaId: turma.first.id!,
    dias: {ha(8), ha(7), ha(6)},
    data: ha(5),
    como: ComoPagou(
      forma: FormaPagamentoColheita.cheque,
      cheque: ChequeColheita(numero: '000129', banco: 'Banco do Brasil'),
    ),
    por: 'Secretária de teste',
  );
}
