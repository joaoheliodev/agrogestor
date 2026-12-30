// Servidor de teste do painel aberto no computador da fazenda, com senha e com
// arquivos que ficaram guardados quando o banco caiu. Serve à bateria
// test/navegador/computador.mjs, em memória. Não é para produção: cria
// usuários com senha conhecida.
//
//   dart run test/navegador/computador_servidor.dart   (porta 8092)
import 'dart:io';

import 'package:caderno_fazenda/campo/lancamento_campo.dart'
    show hojeEmBrasilia;
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/guardado/guardado_no_computador.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/util/encerramento.dart';

Future<void> main() async {
  final porta = int.tryParse(Platform.environment['PORTA'] ?? '') ?? 8092;
  final pasta = Directory.systemTemp.createTempSync('computador_da_fazenda_');
  final pastas = PastasGuardadas(
    arquivoNotas: '${pasta.path}/notas_fiscais.csv',
    pastaDespesas: '${pasta.path}/despesas',
    arquivoFolha: '${pasta.path}/folha_de_pagamento.csv',
    pastaEnviados: '${pasta.path}/enviados',
  );
  await DespesasRepositoryArquivo(pastas.pastaDespesas).gravar(_daqui());
  File(pastas.arquivoNotas).writeAsStringSync(_notas());

  final servidor = ServidorPainel(
    ResultadoInicializacaoBanco(
      repositorios: Repositorios.memoria(avisoOffline: 'teste do navegador'),
      modo: ModoConexaoBanco.mysqlConectado,
      mensagemStatus: 'teste do navegador',
      instrucaoReconexao: '',
    ),
    chaveSessaoCampo: 'chave-de-teste-do-navegador',
    despesas: DespesasRepositoryMemoria(_noSistema()),
    pastasGuardadas: pastas,
  );
  await servidor.autenticacaoCampo.criarUsuario(
    nome: 'Secretária de teste',
    papel: PapelUsuario.administrador,
    segredo: 'senha-forte-1',
  );
  await servidor.autenticacaoCampo.criarUsuario(
    nome: 'Trabalhador de teste',
    papel: PapelUsuario.trabalhador,
    segredo: '123456',
  );
  await servidor.iniciar(porta: porta);
  stdout.writeln('Painel do computador de teste em ${servidor.url}');
  await esperarPedidoDeEncerrar();
  await servidor.fechar();
  pasta.deleteSync(recursive: true);
}

final _hoje = hojeEmBrasilia();
final _mes = Competencia(_hoje.year, _hoje.month);
DateTime _dia(int dia) => DateTime(_hoje.year, _hoje.month, dia);

ContaDoMes _gasto(
  int numero,
  String conta,
  String descricao,
  double valor,
  int dia,
) => ContaDoMes(
  conta: conta,
  mes: _mes,
  numero: numero,
  descricao: descricao,
  valor: valor,
  data: _dia(dia),
);

Pagamento _pago(
  int numero,
  String conta,
  FormaPagamento forma,
  double valor,
  int dia, {
  String cheque = '',
}) => Pagamento(
  conta: conta,
  mesDaConta: _mes,
  numeroDaConta: numero,
  forma: forma,
  valor: valor,
  data: _dia(dia),
  numeroCheque: cheque,
  quemRecebeu: 'Posto Inventado',
);

/// Dois novos, um que parece repetido, um com outro pagamento e um que já foi.
DadosDespesas _daqui() => DadosDespesas(
  contas: const [
    ContaDespesa(nome: 'Combustível'),
    ContaDespesa(nome: 'Peças e consertos'),
  ],
  contasDoMes: [
    _gasto(1, 'Combustível', '200 litros de diesel', 1240, 2),
    _gasto(1, 'Peças e consertos', 'Correia da derriçadeira', 86.5, 3),
    _gasto(2, 'Combustível', 'Gasolina da moto', 90, 4),
    _gasto(3, 'Combustível', 'Diesel do trator', 610, 1),
    _gasto(4, 'Combustível', 'Óleo do motor', 135, 1),
  ],
  pagamentos: [
    _pago(1, 'Combustível', FormaPagamento.cheque, 1240, 2, cheque: '850123'),
    _pago(3, 'Combustível', FormaPagamento.dinheiro, 610, 1),
    _pago(4, 'Combustível', FormaPagamento.pix, 135, 1),
  ],
);

DadosDespesas _noSistema() => DadosDespesas(
  contas: const [ContaDespesa(nome: 'Combustível')],
  contasDoMes: [
    _gasto(1, 'Combustível', 'Gasolina', 90, 5),
    _gasto(2, 'Combustível', 'Diesel do trator', 610, 1),
    _gasto(3, 'Combustível', 'Óleo do motor', 135, 1),
  ],
  pagamentos: [
    _pago(2, 'Combustível', FormaPagamento.pix, 610, 1),
    _pago(3, 'Combustível', FormaPagamento.pix, 135, 1),
  ],
);

/// Uma nota boa e uma linha com a data errada.
String _notas() => [
  cabecalhoDaPlanilha.join(','),
  'Adubo 20-05-20,10/11/2026,10,Saco,Insumos,Adubo,Loja Inventada,1001,150,1500,Nota fiscal,',
  'Filtro de óleo,99/99/2026,1,Unidade,Peças,Filtro,Loja Inventada,1002,45,45,Nota fiscal,',
].join('\n');
