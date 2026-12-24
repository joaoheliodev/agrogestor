import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:caderno_fazenda/colheita/colheita_service.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/extrato_pdf/extrato_da_dona.dart';
import 'package:caderno_fazenda/extrato_pdf/folha.dart';
import 'package:caderno_fazenda/extrato_pdf/pdf_da_dona.dart';
import 'package:caderno_fazenda/extrato_pdf/pdf_da_lista.dart';
import 'package:caderno_fazenda/painel_web/ativos_painel.dart';
import 'package:caderno_fazenda/painel_web/planilha_do_extrato.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/filtro_gastos.dart';
import 'package:caderno_fazenda/util/um_por_vez.dart';

/// Um arquivo pronto para baixar.
typedef ArquivoPronto = ({String nome, ContentType tipo, List<int> bytes});

/// Monta as planilhas e os PDFs que a tela **Gastos** deixa baixar.
class ArquivosDosGastos {
  final DespesasService _despesas;
  final RecibosRepository _recibos;
  final PessoaEquipeRepository _pessoas;
  final ColheitaService _colheita;

  /// Um PDF de cada vez: cada um ocupa a memória do extrato inteiro.
  final _pdfs = UmPorVez();

  ArquivosDosGastos(
    this._despesas,
    this._recibos,
    this._pessoas,
    this._colheita,
  );

  /// O arquivo de `/exportar/...`, com o filtro do endereço ([q]). Null se não
  /// é um dos daqui.
  Future<ArquivoPronto?> montar(String caminho, Map<String, String> q) async =>
      switch (caminho) {
        '/exportar/extrato-da-fazenda.pdf' => await _extratoDaDona(q),
        '/exportar/gastos.pdf' => await _extratoEmPdf(q),
        '/exportar/gastos.csv' => await _extratoEmPlanilha(q),
        '/exportar/despesas/cadastro_de_contas.csv' => _planilha(
          'cadastro_de_contas',
          escreverCadastro(await _despesas.carregar()),
        ),
        '/exportar/despesas/contas_do_mes.csv' => _planilha(
          'contas_do_mes',
          escreverContasDoMes(await _despesas.carregar(), _hoje),
        ),
        '/exportar/despesas/pagamentos.csv' => _planilha(
          'pagamentos',
          escreverPagamentos(await _despesas.carregar(), _hoje),
        ),
        _ => null,
      };

  DateTime get _hoje => _despesas.gravador.hoje;

  static ArquivoPronto _planilha(String nome, String csv) => (
    nome: '$nome.csv',
    tipo: ContentType('text', 'csv', charset: 'utf-8'),
    bytes: utf8.encode(csv),
  );

  static ArquivoPronto _pdf(String nome, FiltroGastos f, Uint8List bytes) => (
    nome: '$nome-${_meses(f)}.pdf',
    tipo: ContentType('application', 'pdf'),
    bytes: bytes,
  );

  /// `2026-12`, ou `2026-01-a-2026-12`.
  static String _meses(FiltroGastos f) =>
      '${f.de.iso}${f.umMesSo ? '' : '-a-${f.ate.iso}'}';

  static LetrasDoPdf get _letras => (
    normal: lerAtivo('fonts/atkinson-hyperlegible-next-400.ttf'),
    forte: lerAtivo('fonts/atkinson-hyperlegible-next-700.ttf'),
  );

  Future<Map<int, String>> _nomes() async => {
    for (final p in await _pessoas.listar()) p.id!: p.nome,
  };

  Future<ExtratoDeGastos> _extrato(FiltroGastos filtro) async => montarExtrato(
    await _despesas.carregar(),
    filtro,
    hoje: _hoje,
    comRecibo: await _recibos.gastosComRecibo(),
  );

  Future<ArquivoPronto> _extratoDaDona(Map<String, String> q) async {
    final (:de, :ate) = mesesDoFiltro(lerFiltroGastos(q, hoje: _hoje));
    final extrato = montarExtratoDaDona(
      await _despesas.carregar(),
      de: de,
      ate: ate,
      hoje: _hoje,
      equipe: await _pessoas.listar(),
      colheita: await _colheita.resumo(
        de: DateTime(de.ano, de.mes),
        ate: DateTime(ate.ano, ate.mes + 1, 0),
      ),
    );
    final nomes = await _nomes();
    return _pdf(
      'extrato-da-fazenda',
      extrato.filtro,
      await _pdfs.fazer(() => _desenharDaDona(extrato, _letras, nomes)),
    );
  }

  Future<ArquivoPronto> _extratoEmPdf(Map<String, String> q) async {
    final filtro = lerFiltroGastos(q, hoje: _hoje);
    final extrato = await _extrato(filtro);
    final nomes = await _nomes();
    return _pdf(
      'gastos',
      filtro,
      await _pdfs.fazer(
        () => _desenharLista(
          extrato,
          tituloDoExtrato(filtro, nomes),
          _hoje,
          _letras,
          nomes,
        ),
      ),
    );
  }

  // Um PDF de muitas páginas leva alguns segundos: fora daqui, as telas e os
  // celulares continuam respondendo. São `static` para levar só o que usam.

  static Future<Uint8List> _desenharDaDona(
    ExtratoDaDona extrato,
    LetrasDoPdf letras,
    Map<int, String> nomes,
  ) => Isolate.run(() => pdfDaDona(extrato, letras: letras, pessoas: nomes));

  static Future<Uint8List> _desenharLista(
    ExtratoDeGastos extrato,
    String titulo,
    DateTime hoje,
    LetrasDoPdf letras,
    Map<int, String> nomes,
  ) => Isolate.run(
    () => pdfDaLista(
      extrato,
      titulo: titulo,
      hoje: hoje,
      letras: letras,
      pessoas: nomes,
    ),
  );

  Future<ArquivoPronto> _extratoEmPlanilha(Map<String, String> q) async {
    final filtro = lerFiltroGastos(q, hoje: _hoje);
    return _planilha(
      'gastos-${_meses(filtro)}',
      escreverExtratoEmPlanilha(
        await _extrato(filtro),
        pessoas: await _nomes(),
        comRecibo: await _recibos.gastosComRecibo(),
      ),
    );
  }
}
