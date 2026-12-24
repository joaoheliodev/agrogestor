import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/despesas/recibos.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/painel_web/planilha_do_extrato.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/filtro_gastos.dart';

/// Um arquivo pronto para baixar.
typedef ArquivoPronto = ({String nome, ContentType tipo, List<int> bytes});

/// Monta as planilhas e os PDFs que a tela **Gastos** deixa baixar.
class ArquivosDosGastos {
  final DespesasService _despesas;
  final RecibosRepository _recibos;
  final PessoaEquipeRepository _pessoas;

  const ArquivosDosGastos(this._despesas, this._recibos, this._pessoas);

  /// O arquivo de `/exportar/...`, com o filtro do endereço ([q]). Null se não
  /// é um dos daqui.
  Future<ArquivoPronto?> montar(String caminho, Map<String, String> q) async =>
      switch (caminho) {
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

  Future<ArquivoPronto> _extratoEmPlanilha(Map<String, String> q) async {
    final comRecibo = await _recibos.gastosComRecibo();
    final filtro = lerFiltroGastos(q, hoje: _hoje);
    return _planilha(
      'gastos-${filtro.de.iso}${filtro.umMesSo ? '' : '-a-${filtro.ate.iso}'}',
      escreverExtratoEmPlanilha(
        montarExtrato(
          await _despesas.carregar(),
          filtro,
          hoje: _hoje,
          comRecibo: comRecibo,
        ),
        pessoas: {for (final p in await _pessoas.listar()) p.id!: p.nome},
        comRecibo: comRecibo,
      ),
    );
  }
}
