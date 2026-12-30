// Servidor de teste da tela EQUIPE, para a bateria
// test/navegador/equipe.mjs: o painel online, em memória, com pessoas, dias,
// atestados e salários inventados. Não é para produção: a senha é conhecida.
//
//   dart run test/navegador/equipe_servidor.dart   (porta 8089)
//   VAZIO=1 dart run test/navegador/equipe_servidor.dart   (sem ninguém)
import 'dart:io';

import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/equipe/atestado.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/presenca.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/salarios.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/models/talhao.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/servicos/servico.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

Future<void> main() async {
  final porta = int.tryParse(Platform.environment['PORTA'] ?? '') ?? 8089;
  final repos = Repositorios.memoria(avisoOffline: 'teste do navegador');
  final folha = FolhaRepositoryMemoria(
    DadosFolha(lancamentos: [], guias: [], ocorrencias: []),
  );
  final servidor = ServidorPainel(
    ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.mysqlConectado,
      mensagemStatus: 'teste do navegador',
      instrucaoReconexao: '',
    ),
    chaveSessaoCampo: 'chave-de-teste-do-navegador',
    dominios: {'fazenda.example.com'},
    dono: 'Dona Teste',
    folha: folha,
  );
  for (final nome in ['Dona Teste', 'Gerente Teste']) {
    await servidor.autenticacaoCampo.criarUsuario(
      nome: nome,
      papel: PapelUsuario.administrador,
      segredo: 'senha-forte-1',
    );
  }
  if (Platform.environment['VAZIO'] != '1') {
    await _encher(repos, folha, servidor);
  }
  await servidor.iniciar(porta: porta);
  stdout.writeln('Tela Equipe de teste em ${servidor.url}');
  await esperarPedidoDeEncerrar();
  await servidor.fechar();
}

/// Ninguém aqui existe: nomes, dias e valores são inventados.
Future<void> _encher(
  Repositorios repos,
  FolhaRepositoryMemoria folha,
  ServidorPainel servidor,
) async {
  final agora = DateTime.now().toUtc().subtract(const Duration(hours: 3));
  final hoje = DateTime(agora.year, agora.month, agora.day);
  DateTime ha(int dias) => DateTime(hoje.year, hoje.month, hoje.day - dias);

  final sede = await repos.areas.salvar(Area(nome: 'Sede'));
  final baixada = await repos.talhoes.salvar(
    Talhao(nome: 'Baixada', hectares: 4.5, plantas: 15000, area: sede),
  );
  final colheita = await repos.operacoes.salvar(
    Operacao(
      descricao: 'Colheita',
      categoria: 'Colheita',
      usaInsumo: false,
      equipamento: UsoEquipamento.nao,
      unidadeProducao: unidadeColheita,
    ),
  );
  final desbrota = await repos.operacoes.salvar(
    Operacao(
      descricao: 'Desbrota',
      categoria: 'Tratos culturais',
      usaInsumo: false,
      equipamento: UsoEquipamento.nao,
    ),
  );
  await repos.colheita.salvarMedidas([
    MedidaAlqueire(
      talhaoId: baixada.id!,
      valeDesde: ha(60),
      pesoKg: 34,
      valor: 30,
    ),
  ]);

  Future<PessoaEquipe> pessoa(PessoaEquipe p) => repos.pessoas.salvar(p);
  final fulano = await pessoa(
    PessoaEquipe(
      nome: 'Fulano de Tal',
      observacao: 'Dirige o trator.\nNão pode mexer com veneno.',
    ),
  );
  final beltrana = await pessoa(
    PessoaEquipe(
      nome: 'Beltrana Souza',
      vinculo: VinculoPessoa.diarista,
      valorDiaria: 120,
    ),
  );
  final escritorio = await pessoa(
    PessoaEquipe(nome: 'Ciclana do Escritório', doCampo: false),
  );
  await pessoa(PessoaEquipe(nome: 'Zeca', vinculo: VinculoPessoa.diarista));
  await pessoa(PessoaEquipe(nome: 'José', semSobrenome: false));
  await pessoa(PessoaEquipe(nome: 'José da Silva'));
  final soClt = await pessoa(
    PessoaEquipe(nome: 'Sicrano Pereira', soClt: true),
  );
  final temporario = await pessoa(
    PessoaEquipe(
      nome: 'Turma Um Teste',
      vinculo: VinculoPessoa.temporario,
      dataEntrada: ha(20),
    ),
  );
  await pessoa(PessoaEquipe(nome: 'Antigo Ajudante', ativo: false));

  final login = await servidor.autenticacaoCampo.criarUsuario(
    nome: 'Fulano de Tal',
    papel: PapelUsuario.trabalhador,
    segredo: '123456',
  );
  await repos.pessoas.salvar(fulano..usuarioCampoId = login.id);

  for (final dias in [2, 3]) {
    await repos.servicos.salvar(
      Servico(
        data: ha(dias),
        operacao: desbrota,
        talhaoIds: [baixada.id!],
        pessoas: [
          for (final p in [fulano, beltrana]) ProducaoPessoa(pessoaId: p.id!),
        ],
        criadoEm: agora,
      ),
    );
  }
  await repos.servicos.salvar(
    Servico(
      data: ha(4),
      operacao: colheita,
      unidadeProducao: unidadeColheita,
      talhaoIds: [baixada.id!],
      pessoas: [
        for (final p in [fulano, beltrana, soClt, temporario])
          ProducaoPessoa(pessoaId: p.id!, quantidade: 3.5),
      ],
      criadoEm: agora,
    ),
  );
  await repos.presencas.marcar(
    {
      (pessoaId: fulano.id!, dia: ha(1)): Presenca.faltou,
      (pessoaId: fulano.id!, dia: ha(5)): Presenca.foi,
      (pessoaId: beltrana.id!, dia: ha(1)): Presenca.foi,
      (pessoaId: escritorio.id!, dia: ha(1)): Presenca.foi,
    },
    por: 'Dona Teste',
    em: agora,
  );
  await repos.atestados.guardar(
    Atestado(
      pessoaId: fulano.id!,
      de: ha(8),
      ate: ha(7),
      observacao: 'Entregou o papel',
      por: 'Dona Teste',
      em: agora,
    ),
  );
  await folha.salarios.salvar(
    Salario(
      pessoaId: fulano.id!,
      nome: fulano.nome,
      desde: Competencia.de(ha(90)),
      bruto: 2000,
      liquido: 1800,
      ganhoPorDia: 50,
      por: 'Dona Teste',
      em: agora,
    ),
  );
}
