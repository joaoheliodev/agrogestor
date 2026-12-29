// Servidor de teste para a bateria da balança (test/navegador/balanca.mjs), em
// memória. Não é para produção: cria usuários com senha conhecida.
//
//   dart run test/navegador/balanca_servidor.dart   (porta 8091)
import 'dart:io';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/colheita/gastos_da_colheita_despesas.dart';
import 'package:caderno_fazenda/colheita/medida_alqueire.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/models/area.dart';
import 'package:caderno_fazenda/models/operacao.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/talhao_service.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

Future<void> main() async {
  final porta = int.tryParse(Platform.environment['PORTA'] ?? '') ?? 8091;
  final repos = Repositorios.memoria(avisoOffline: 'teste do navegador');
  final despesas = DespesasRepositoryMemoria();
  await _fazenda(repos, despesas);
  final servidor = ServidorPainel(
    ResultadoInicializacaoBanco(
      repositorios: repos,
      modo: ModoConexaoBanco.mysqlConectado,
      mensagemStatus: 'teste do navegador',
      instrucaoReconexao: '',
    ),
    chaveSessaoCampo: 'chave-de-teste-do-navegador',
    despesas: despesas,
    campo: CampoRepositoryMemoria(),
  );
  await servidor.autenticacaoCampo.criarUsuario(
    nome: 'Administradora Teste',
    papel: PapelUsuario.administrador,
    segredo: 'senha-forte-1',
  );
  await servidor.iniciar(porta: porta);
  stdout.writeln('Painel da balança de teste em ${servidor.url}');
  await esperarPedidoDeEncerrar();
  await servidor.fechar();
}

/// A fazenda do arquivo de exemplo (`test/balanca/exemplo_balanca.csv`), com
/// nomes inventados. Duas pessoas do arquivo ainda não estão na equipe, uma
/// já tem colheita anotada à mão, e um talhão não tem o valor do alqueire.
Future<void> _fazenda(Repositorios repos, DespesasRepository despesas) async {
  final hoje = hojeEmBrasilia();
  DateTime dia(int atras) => DateTime(hoje.year, hoje.month, hoje.day - atras);
  for (final servico in ['Colheita manual', 'Colheita com derriçadeira']) {
    await repos.operacoes.salvar(
      Operacao(
        descricao: servico,
        categoria: 'Colheita',
        usaInsumo: false,
        equipamento: UsoEquipamento.nao,
        unidadeProducao: 'alqueires',
      ),
    );
  }
  final cadastro = TalhaoService(repos.areas, repos.talhoes);
  final talhoes = {
    for (final MapEntry(key: area, value: nomes) in {
      'Boa Vista': ['Jabuticaba', '7 (sete) Cima', '7 (sete) Baixo'],
      'Sede': ['Morro 12', 'Laranjeira', 'Pinheiro'],
    }.entries)
      if (await repos.areas.salvar(Area(nome: area)) case final area)
        for (final nome in nomes)
          nome: await cadastro.cadastrar(
            areaId: area.id!,
            nome: nome,
            hectares: 2,
            plantas: 6000,
          ),
  };
  final equipe = {
    for (final nome in [
      'Fulano da Silva',
      'Beltrano Souza',
      'José Teste Filho',
      'Maria Exemplo',
      'Maria das Dores',
      'Sicrano Antunes',
      'Outro Qualquer',
    ])
      nome: await repos.pessoas.salvar(
        PessoaEquipe(
          nome: nome,
          vinculo: VinculoPessoa.temporario,
          dataEntrada: dia(40),
        ),
      ),
  };
  final colheita = ColheitaService(
    repos,
    gastos: ColheitaNosGastos(DespesasService(despesas)),
  );
  await colheita.salvarMedidas([
    for (final t in talhoes.values)
      if (t.nome != 'Laranjeira')
        MedidaAlqueire(
          talhaoId: t.id!,
          valeDesde: dia(60),
          pesoKg: 30,
          valor: 30,
        ),
  ]);
  await colheita.lancar(
    NovaColheita(
      data: dia(2),
      talhaoId: talhoes['Morro 12']!.id!,
      operacaoId: (await colheita.servicosDeColheita()).first.id!,
      emQuilos: false,
      porPessoa: {
        equipe['Maria Exemplo']!.id!: 9.5,
        equipe['Fulano da Silva']!.id!: 11.5,
        equipe['Outro Qualquer']!.id!: 6,
      },
    ),
  );
}
