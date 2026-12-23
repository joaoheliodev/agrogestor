// Servidor de teste no meio de uma colheita, em memória, para a bateria
// test/navegador/colheita.mjs. Não é para produção: cria usuários com senha
// conhecida.
//
//   dart run test/navegador/colheita_servidor.dart   (porta 8087)
import 'dart:io';

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/gastos_da_colheita_despesas.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/colheita/pagamento_colheita.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/talhao_service.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

/// Nomes inventados.
const _temporarios = [
  'Ana', 'Bento', 'Célia', 'Davi', 'Elza', 'Fábio', 'Gilda', 'Hugo', //
  'Ivone', 'João', 'Karina', 'Lauro', 'Marta', 'Nilo', 'Olga', 'Paulo',
];

Future<void> main() async {
  final porta = int.tryParse(Platform.environment['PORTA'] ?? '') ?? 8087;
  final repos = Repositorios.memoria(avisoOffline: 'teste do navegador');
  final despesas = DespesasRepositoryMemoria();
  await garantirDadosExemplo(repos);
  await _colheitaNoMeio(repos, despesas);
  final servidor = ServidorPainel(
    ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.mysqlConectado,
      mensagemStatus: 'teste do navegador',
      instrucaoReconexao: '',
    ),
    chaveSessaoCampo: 'chave-de-teste-do-navegador',
    despesas: despesas,
  );
  await servidor.autenticacaoCampo.criarUsuario(
    nome: 'Administradora Teste',
    papel: PapelUsuario.administrador,
    segredo: 'senha-forte-1',
  );
  final fulano = await servidor.autenticacaoCampo.criarUsuario(
    nome: 'Fulano Teste',
    papel: PapelUsuario.trabalhador,
    segredo: '123456',
  );
  await garantirPessoaDoLogin(
    repos.pessoas,
    usuarioCampoId: fulano.id!,
    nome: fulano.nome,
  );
  await servidor.iniciar(porta: porta);
  stdout.writeln('Painel da colheita de teste em ${servidor.url}');
  await esperarPedidoDeEncerrar();
  await servidor.fechar();
}

/// Doze dias de colheita: um talhão contado em alqueires, um pesado na
/// balança e um que ainda não tem o peso nem o valor do alqueire.
Future<void> _colheitaNoMeio(
  Repositorios repos,
  DespesasRepository despesas,
) async {
  final colheita = ColheitaService(
    repos,
    gastos: ColheitaNosGastos(DespesasService(despesas)),
  );
  final hoje = hojeEmBrasilia();
  DateTime dia(int atras) => DateTime(hoje.year, hoje.month, hoje.day - atras);
  final chico = await repos.talhoes.listarTodos();
  final baixada = await TalhaoService(repos.areas, repos.talhoes).cadastrar(
    areaId: chico.first.area.id!,
    nome: 'Baixada',
    hectares: 4.2,
    plantas: 12600,
  );
  await colheita.salvarMedidas([
    MedidaAlqueire(
      talhaoId: chico[0].id!,
      valeDesde: dia(30),
      pesoKg: 30,
      valor: 30,
    ),
    MedidaAlqueire(
      talhaoId: chico[1].id!,
      valeDesde: dia(30),
      pesoKg: 34,
      valor: 32,
    ),
  ]);
  final servico = (await colheita.servicosDeColheita()).single;
  final pessoas = [
    for (final nome in _temporarios)
      await repos.pessoas.salvar(
        PessoaEquipe(
          nome: '$nome Teste',
          vinculo: VinculoPessoa.temporario,
          dataEntrada: dia(15),
        ),
      ),
  ];
  for (var atras = 12; atras >= 1; atras--) {
    final emQuilos = atras.isEven;
    await colheita.lancar(
      NovaColheita(
        data: dia(atras),
        talhaoId: (atras == 1 ? baixada : chico[emQuilos ? 1 : 0]).id!,
        operacaoId: servico.id!,
        emQuilos: emQuilos,
        porPessoa: {
          for (final (i, p) in pessoas.indexed)
            if ((i + atras) % 5 != 0)
              p.id!: emQuilos ? 90.0 + 7 * i + atras : 2.5 + (i % 4) * 0.75,
        },
      ),
    );
  }
  final [ana, bento, celia, ...] = pessoas;
  await colheita.fecharAcerto(
    pessoaId: ana.id!,
    dias: {dia(12), dia(11)},
    data: dia(7),
    como: const ComoPagou(
      forma: FormaPagamentoColheita.pix,
      chavePix: 'ana@example.com',
    ),
    por: 'Administradora Teste',
  );
  await colheita.adiantar(
    pessoaId: bento.id!,
    data: dia(5),
    valor: 200,
    como: const ComoPagou(forma: FormaPagamentoColheita.dinheiro),
    por: 'Administradora Teste',
  );
  await colheita.adiantar(
    pessoaId: celia.id!,
    data: dia(4),
    valor: 150,
    como: ComoPagou(
      forma: FormaPagamentoColheita.cheque,
      cheque: ChequeColheita(numero: '000123', banco: 'Banco Teste'),
    ),
    por: 'Administradora Teste',
  );
}
