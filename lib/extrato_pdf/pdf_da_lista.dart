/// A lista de gastos que a pessoa separou na tela Extrato, em PDF.
library;

import 'dart:typed_data';

import 'package:caderno_fazenda/despesas/extrato_de_gastos.dart';
import 'package:caderno_fazenda/extrato_pdf/extrato_da_dona.dart';
import 'package:caderno_fazenda/extrato_pdf/folha.dart';
import 'package:caderno_fazenda/extrato_pdf/graficos.dart';
import 'package:caderno_fazenda/extrato_pdf/lista_de_gastos.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:pdf/widgets.dart' as pw;

/// Monta o PDF de [extrato]. O [titulo] diz o que foi separado e [pessoas] são
/// os nomes da equipe pelo número.
Future<Uint8List> pdfDaLista(
  ExtratoDeGastos extrato, {
  required String titulo,
  required DateTime hoje,
  required LetrasDoPdf letras,
  required Map<int, String> pessoas,
}) {
  final folha = Folha(letras);
  final tipos = extrato.porTipo;
  final semExplicacao = extrato.semExplicacao;
  final pdf = pw.Document(title: titulo, creator: 'SystemAgro')
    ..addPage(
      paginasDosGastos(
        folha,
        extrato,
        rodape: titulo,
        pessoas: pessoas,
        antes: (_) => [
          folha.texto(titulo, tamanho: 20, forte: true),
          pw.SizedBox(height: 4),
          folha.texto(
            'Feito em ${dataBr(hoje)}',
            tamanho: 9.5,
            cor: Cores.tinta2,
          ),
          pw.SizedBox(height: 16),
          folha.frase(
            extrato.gastos.isEmpty
                ? 'Nenhum gasto.'
                : '${contar(extrato.gastos.length, 'gasto', 'gastos')}, '
                      '${reais(extrato.total)} no total.',
            tamanho: 16,
          ),
          pw.SizedBox(height: 14),
          // A parte de um funcionário não tem o seu próprio pagamento.
          if (extrato.filtro.idPessoa == null) ...[
            comoEstaPago(folha, extrato),
            pw.SizedBox(height: 14),
          ],
          if (semExplicacao.isNotEmpty) ...[
            pw.Row(
              children: [
                desenhoDoSinal(Sinal.resolver, tamanho: 16),
                pw.SizedBox(width: 8),
                pw.Expanded(
                  child: folha.frase(
                    'Ninguém explicou '
                    '${contar(semExplicacao.length, 'gasto', 'gastos')}: '
                    '${reais(centavos(semExplicacao.fold(0.0, (s, g) => s + g.valor)))}.',
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 14),
          ],
          if (tipos.length > 1) ...[
            ...linhasComBarra(folha, [
              for (final t in tipos)
                (
                  nome: t.conta,
                  valor: t.valor,
                  escrito: reais(t.valor),
                  depois: null,
                ),
            ]),
            pw.SizedBox(height: 14),
          ],
        ],
        depois: (pagina) => [
          if (extrato.semLancamento.isNotEmpty)
            ...folha.assunto(
              pagina,
              'Saiu do banco e ninguém lançou',
              marca: desenhoDoSinal(Sinal.resolver),
              frases: const [
                'Não está no total, porque ninguém disse o que foi.',
              ],
              corpo: linhasSemLancamento(folha, extrato),
            ),
          ...naoSaoGasto(pagina, folha, extrato),
        ],
      ),
    );
  return pdf.save();
}
