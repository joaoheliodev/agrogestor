/// Leitura, conferência e envio para o sistema do que ficou guardado no
/// computador (sem HTML nem HTTP).
///
/// A folha de pagamento (`folha_de_pagamento.csv`) NUNCA é aberta, lida nem
/// movida: apenas conferimos se o arquivo existe.
library;

import 'dart:io';

import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/gravador_despesas.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/guardado/comparar_gastos.dart';
import 'package:caderno_fazenda/notas/compras_repository.dart';
import 'package:caderno_fazenda/notas/conferencia_notas.dart';
import 'package:caderno_fazenda/notas/item_nota.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart';

export 'package:caderno_fazenda/guardado/comparar_gastos.dart';

/// Os arquivos de despesas reconhecidos dentro de [PastasGuardadas.pastaDespesas].
const List<String> arquivosDeDespesas = [
  'gastos.json',
  'cadastro_de_contas.csv',
  'contas_do_mes.csv',
  'pagamentos.csv',
];

/// O maior valor que o banco guarda (DECIMAL(14,2)). Negativo ele recusa.
const double _maiorValor = 999999999999.99;

/// Onde ficam os arquivos salvos localmente quando o computador trabalhou sem
/// ligação com o banco.
class PastasGuardadas {
  final String arquivoNotas;
  final String pastaDespesas;
  final String arquivoFolha;
  final String pastaEnviados;

  const PastasGuardadas({
    required this.arquivoNotas,
    required this.pastaDespesas,
    required this.arquivoFolha,
    required this.pastaEnviados,
  });

  factory PastasGuardadas.padrao() => const PastasGuardadas(
    arquivoNotas: arquivoPadraoDeCompras,
    pastaDespesas: pastaPadraoDeDespesas,
    arquivoFolha: 'dados/folha/folha_de_pagamento.csv',
    pastaEnviados: 'dados/enviados',
  );
}

/// Erro ao ler ou entender um dos arquivos locais.
class ErroArquivoGuardado {
  final String arquivo;
  final String mensagem;

  const ErroArquivoGuardado({required this.arquivo, required this.mensagem});
}

/// Comparação das notas de compra locais com as do sistema.
class ComparacaoNotas {
  final List<ItemNota> novas;
  final int jaNoSistema;
  final List<String> avisos;

  const ComparacaoNotas({
    this.novas = const [],
    this.jaNoSistema = 0,
    this.avisos = const [],
  });
}

/// Tudo o que foi encontrado guardado só neste computador.
class ResumoGuardado {
  final bool temArquivoGastos;
  final bool temArquivoNotas;
  final bool temArquivoFolha;
  final ComparacaoGastos gastos;
  final ComparacaoNotas notas;
  final List<ErroArquivoGuardado> erros;

  const ResumoGuardado({
    this.temArquivoGastos = false,
    this.temArquivoNotas = false,
    this.temArquivoFolha = false,
    this.gastos = const ComparacaoGastos(),
    this.notas = const ComparacaoNotas(),
    this.erros = const [],
  });

  int get gastosNovos => gastos.novos.length;
  int get notasNovas => notas.novas.length;
  int get totalNovos => gastosNovos + notasNovas;

  /// Gastos locais que ainda pedem ação (novos, em dúvida ou para conferir).
  int get gastosParaOlhar =>
      gastos.novos.length + gastos.duvidas.length + gastos.conflitos.length;

  /// Há algo para avisar na tela Início.
  bool get temAlgo =>
      gastosParaOlhar > 0 ||
      notasNovas > 0 ||
      notas.avisos.isNotEmpty ||
      temArquivoFolha ||
      erros.isNotEmpty;

  /// Há arquivos de gastos ou de notas neste computador, mesmo que tudo já
  /// esteja no sistema.
  bool get temParaGuardar => temArquivoGastos || temArquivoNotas;

  bool get temArquivos => temParaGuardar || temArquivoFolha;
}

/// O que aconteceu ao mandar para o sistema.
class ResultadoEnvioGuardado {
  final int gastosEnviados;
  final int notasEnviadas;
  final int gastosJaNoSistema;
  final int notasJaNoSistema;
  final int conflitosRestantes;
  final int duvidasNaoMarcadas;
  final int avisosNotas;
  final List<ErroArquivoGuardado> erros;
  final bool gastosMovidos;
  final bool notasMovidas;

  /// Pasta onde os arquivos enviados foram guardados, se houver algo movido.
  final String? pastaDestino;

  /// Aviso quando a movimentação falhou (sem desfazer o que já foi gravado).
  final String? avisoMovimento;

  const ResultadoEnvioGuardado({
    this.gastosEnviados = 0,
    this.notasEnviadas = 0,
    this.gastosJaNoSistema = 0,
    this.notasJaNoSistema = 0,
    this.conflitosRestantes = 0,
    this.duvidasNaoMarcadas = 0,
    this.avisosNotas = 0,
    this.erros = const [],
    this.gastosMovidos = false,
    this.notasMovidas = false,
    this.pastaDestino,
    this.avisoMovimento,
  });
}

/// Compara notas locais com as do sistema usando a mesma regra de duplicata
/// da tela Compras (`semDuplicadas` e `chaveDuplicata`).
ComparacaoNotas compararNotas({
  required List<ItemNota> locais,
  required List<ItemNota> sistema,
  List<String> avisos = const [],
}) {
  final (limpos, repetidasNoArquivo) = semDuplicadas(locais);
  final existentes = {for (final i in sistema) i.chaveDuplicata};
  final novas = <ItemNota>[];
  var jaNoSistema = repetidasNoArquivo;
  for (final item in limpos) {
    if (existentes.contains(item.chaveDuplicata)) {
      jaNoSistema++;
    } else {
      novas.add(item);
    }
  }
  return ComparacaoNotas(
    novas: novas,
    jaNoSistema: jaNoSistema,
    avisos: avisos,
  );
}

/// Coordena a conferência e o envio dos arquivos guardados localmente para os
/// repositórios do sistema.
class GuardadoNoComputador {
  final PastasGuardadas pastas;
  final GravadorDespesas gravadorDespesas;
  final ComprasRepository compras;
  final void Function()? aoGravarNotas;
  final DateTime Function() agora;

  GuardadoNoComputador({
    required this.pastas,
    required this.gravadorDespesas,
    required this.compras,
    this.aoGravarNotas,
    DateTime Function()? agora,
  }) : agora = agora ?? DateTime.now;

  /// Confere o que existe no computador em relação ao que está no sistema.
  /// Erros de leitura em uma fonte não impedem conferir a outra.
  Future<ResumoGuardado> conferir() async {
    final temFolha = File(pastas.arquivoFolha).existsSync();
    final erros = <ErroArquivoGuardado>[];

    final leituraGastos = await _lerGastosLocais();
    final leituraNotas = await _lerNotasLocais();
    if (leituraGastos.erro case final erro?) {
      erros.add(erro);
    }
    if (leituraNotas.erro case final erro?) {
      erros.add(erro);
    }

    var compGastos = const ComparacaoGastos();
    if (leituraGastos.dados case final dadosLocais?) {
      compGastos = compararGastos(
        locais: dadosLocais,
        sistema: await gravadorDespesas.carregar(),
      );
    }

    var compNotas = const ComparacaoNotas();
    if (leituraNotas.itens case final itensLocais?) {
      final sistema = await compras.listarTodos();
      compNotas = compararNotas(
        locais: itensLocais,
        sistema: sistema,
        avisos: leituraNotas.avisos,
      );
    }

    return ResumoGuardado(
      temArquivoGastos: leituraGastos.existe,
      temArquivoNotas: leituraNotas.existe,
      temArquivoFolha: temFolha,
      gastos: compGastos,
      notas: compNotas,
      erros: erros,
    );
  }

  /// Relê os arquivos locais, recalcula a comparação contra os dados frescos
  /// do sistema e envia o que é novo (mais as [duvidasEscolhidas]).
  Future<ResultadoEnvioGuardado> mandar({
    required String por,
    Set<String> duvidasEscolhidas = const {},
  }) async {
    final erros = <ErroArquivoGuardado>[];
    final leituraGastos = await _lerGastosLocais();
    final leituraNotas = await _lerNotasLocais();
    if (leituraGastos.erro case final erro?) {
      erros.add(erro);
    }
    if (leituraNotas.erro case final erro?) {
      erros.add(erro);
    }

    var gastosEnviados = 0;
    var gastosJaNoSistema = 0;
    var conflitosRestantes = 0;
    var duvidasNaoMarcadas = 0;
    var podeMoverGastos = false;

    if (leituraGastos.dados case final dadosLocais?) {
      await gravadorDespesas.mudar(por, (dadosSistema) {
        final comp = compararGastos(locais: dadosLocais, sistema: dadosSistema);
        final selecionados = [
          ...comp.novos,
          for (final d in comp.duvidas)
            if (duvidasEscolhidas.contains(d.chave)) d.local,
        ];
        gastosJaNoSistema = comp.jaNoSistema;
        conflitosRestantes = comp.conflitos.length;
        duvidasNaoMarcadas = comp.duvidas
            .where((d) => !duvidasEscolhidas.contains(d.chave))
            .length;
        if (selecionados.isNotEmpty) {
          porGastosNoSistema(
            destino: dadosSistema,
            locais: dadosLocais,
            escolhidos: selecionados,
            por: por,
            quando: gravadorDespesas.agora(),
          );
          gastosEnviados = selecionados.length;
        }
      });
      // Só arquiva despesas quando nada ficou pendente para conferir ou marcar;
      // os já enviados continuam idempotentes se o arquivo ficar na pasta.
      podeMoverGastos =
          conflitosRestantes == 0 &&
          duvidasNaoMarcadas == 0 &&
          (gastosEnviados > 0 || gastosJaNoSistema > 0);
    }

    var notasEnviadas = 0;
    var notasJaNoSistema = 0;
    var podeMoverNotas = false;
    final avisosNotas = leituraNotas.avisos.length;

    if (leituraNotas.itens case final itensLocais?) {
      final sistema = await compras.listarTodos();
      final comp = compararNotas(
        locais: itensLocais,
        sistema: sistema,
        avisos: leituraNotas.avisos,
      );
      notasJaNoSistema = comp.jaNoSistema;
      if (comp.novas.isNotEmpty) {
        final semIds = [
          for (final item in comp.novas) item.copiar(semId: true),
        ];
        await compras.adicionar(semIds);
        aoGravarNotas?.call();
        notasEnviadas = semIds.length;
      }
      // Com avisos de linha malformada, mantém o CSV no lugar para não perder
      // o que ainda precisa ser corrigido.
      podeMoverNotas =
          avisosNotas == 0 && (notasEnviadas > 0 || notasJaNoSistema > 0);
    }

    String? pastaDestino;
    String? avisoMovimento;
    var gastosMovidos = false;
    var notasMovidas = false;
    final moverGastos = podeMoverGastos && leituraGastos.arquivos.isNotEmpty;
    final moverNotas = podeMoverNotas && leituraNotas.existe;
    if (moverGastos || moverNotas) {
      final resultadoMovimento = await _moverArquivos(
        arquivosDespesas: moverGastos ? leituraGastos.arquivos : const [],
        moverNotas: moverNotas,
      );
      pastaDestino = resultadoMovimento.pasta;
      avisoMovimento = resultadoMovimento.aviso;
      if (resultadoMovimento.aviso == null) {
        gastosMovidos = moverGastos;
        notasMovidas = moverNotas;
      }
    }

    return ResultadoEnvioGuardado(
      gastosEnviados: gastosEnviados,
      notasEnviadas: notasEnviadas,
      gastosJaNoSistema: gastosJaNoSistema,
      notasJaNoSistema: notasJaNoSistema,
      conflitosRestantes: conflitosRestantes,
      duvidasNaoMarcadas: duvidasNaoMarcadas,
      avisosNotas: avisosNotas,
      erros: erros,
      gastosMovidos: gastosMovidos,
      notasMovidas: notasMovidas,
      pastaDestino: pastaDestino,
      avisoMovimento: avisoMovimento,
    );
  }

  Future<
    ({
      bool existe,
      DadosDespesas? dados,
      List<File> arquivos,
      ErroArquivoGuardado? erro,
    })
  >
  _lerGastosLocais() async {
    final presentes = [
      for (final nome in arquivosDeDespesas)
        if (File('${pastas.pastaDespesas}/$nome').existsSync())
          File('${pastas.pastaDespesas}/$nome'),
    ];
    if (presentes.isEmpty) {
      return (existe: false, dados: null, arquivos: <File>[], erro: null);
    }
    try {
      final dados = await DespesasRepositoryArquivo(pastas.pastaDespesas)
          .carregar();
      if ([
        for (final g in dados.contasDoMes) g.valor,
        for (final p in dados.pagamentos) p.valor,
      ].any((valor) => valor < 0 || valor > _maiorValor)) {
        throw const FormatException('valor que o banco não guarda');
      }
      return (existe: true, dados: dados, arquivos: presentes, erro: null);
    } on Exception catch (erro) {
      return (
        existe: true,
        dados: null,
        arquivos: presentes,
        erro: ErroArquivoGuardado(
          arquivo: _nomeBase(
            erro is PersistenciaException
                ? erro.operacao.replaceFirst('ler ', '')
                : presentes.first.path,
          ),
          mensagem:
              'O arquivo está cortado, foi alterado ou não abre neste '
              'computador.',
        ),
      );
    }
  }

  Future<
    ({
      bool existe,
      List<ItemNota>? itens,
      List<String> avisos,
      ErroArquivoGuardado? erro,
    })
  >
  _lerNotasLocais() async {
    final arquivo = File(pastas.arquivoNotas);
    if (!arquivo.existsSync()) {
      return (existe: false, itens: null, avisos: const <String>[], erro: null);
    }
    try {
      final texto = await arquivo.readAsString();
      if (texto.trim().isEmpty) {
        return (
          existe: true,
          itens: const <ItemNota>[],
          avisos: const <String>[],
          erro: null,
        );
      }
      final leitura = lerPlanilha(texto);
      return (
        existe: true,
        itens: leitura.itens,
        avisos: leitura.avisos,
        erro: null,
      );
    } on Exception catch (erro) {
      return (
        existe: true,
        itens: null,
        avisos: const <String>[],
        erro: ErroArquivoGuardado(
          arquivo: _nomeBase(arquivo.path),
          mensagem: erro is FileSystemException
              ? 'O arquivo não abre neste computador.'
              : 'O arquivo não tem o cabeçalho das notas de compra.',
        ),
      );
    }
  }

  /// Tira os arquivos do caminho sem mandar mais nada, quando a pessoa já
  /// conferiu o que sobrou. Eles vão para a pasta de enviados, onde ficam.
  Future<({String? pasta, String? aviso})> guardarArquivos() async {
    if ((await conferir()).totalNovos > 0) {
      return (
        pasta: null,
        aviso: 'Ainda há o que mandar. Mande antes de guardar os arquivos.',
      );
    }
    return _moverArquivos(
      arquivosDespesas: (await _lerGastosLocais()).arquivos,
      moverNotas: true,
    );
  }

  Future<({String? pasta, String? aviso})> _moverArquivos({
    required List<File> arquivosDespesas,
    required bool moverNotas,
  }) async {
    final base = _nomePastaData(agora());
    try {
      var destino = Directory('${pastas.pastaEnviados}/$base');
      for (var n = 2; destino.existsSync(); n++) {
        destino = Directory('${pastas.pastaEnviados}/$base-$n');
      }
      await destino.create(recursive: true);

      if (moverNotas) {
        final origem = File(pastas.arquivoNotas);
        if (origem.existsSync()) {
          await origem.rename('${destino.path}/${_nomeBase(origem.path)}');
        }
      }
      if (arquivosDespesas.isNotEmpty) {
        final subDespesas = Directory('${destino.path}/despesas');
        await subDespesas.create(recursive: true);
        for (final origem in arquivosDespesas) {
          if (origem.existsSync()) {
            await origem.rename(
              '${subDespesas.path}/${_nomeBase(origem.path)}',
            );
          }
        }
      }
      return (pasta: destino.path, aviso: null);
    } on FileSystemException {
      return (
        pasta: null,
        aviso:
            'Não deu para levar os arquivos para a pasta de enviados. Eles '
            'continuam neste computador, e nada foi apagado.',
      );
    }
  }

  static String _nomePastaData(DateTime d) {
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${dois(d.month)}-${dois(d.day)}-${dois(d.hour)}${dois(d.minute)}';
  }

  static String _nomeBase(String caminho) {
    final idx = caminho.lastIndexOf('/');
    final idxWin = caminho.lastIndexOf('\\');
    final corte = idx > idxWin ? idx : idxWin;
    return corte < 0 ? caminho : caminho.substring(corte + 1);
  }
}
