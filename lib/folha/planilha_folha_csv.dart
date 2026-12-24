/// Leitura e escrita do CSV da aba "Folha 2026" (ou "Folha 2025").
///
/// A aba tem seis tabelas empilhadas. O leitor procura os cabeçalhos pelo
/// nome das colunas e lê só três: a tabela 1 (para as guias do mês), a
/// tabela 5 (ocorrências) e a tabela 6 (lançamentos). As outras são resumos
/// e são ignoradas. Uma tabela termina na primeira linha cuja primeira
/// coluna não é um mês (`01/2026`), como a linha "Total 2026".
library;

import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/planilha_csv.dart' show lerCsv;
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Cabeçalho da tabela 6 (lançamentos), na ordem da planilha.
const List<String> cabecalhoLancamentos = [
  'Mês',
  'Cód.',
  'Funcionário',
  'Cargo',
  'Vínculo',
  'Situação',
  'Salário base',
  'Proventos (bruto)',
  'Afastamento pago pelo INSS',
  'Adiantamento salarial (já pago)',
  'Adiantamento de férias (já pago)',
  'INSS descontado',
  'Faltas descontadas (R\$)',
  'Dias de falta',
  'Total de descontos',
  'Líquido do holerite',
  'Rescisão (TRCT)',
  'A PAGAR NO FECHAMENTO',
  'Total recebido no mês',
  'FGTS',
  'Custo (bruto − afast. INSS + FGTS)',
  'Ocorrência',
  'Holerite',
];

/// As colunas da tabela 1 que o Caderno guarda (as guias do mês).
const List<String> cabecalhoGuias = [
  'Mês (competência)',
  'Guia INSS do mês (total)',
  'FGTS do mês (guia)',
  'FGTS rescisório',
  'Holerite (PDF)',
];

/// Cabeçalho da tabela 5 (ocorrências).
const List<String> cabecalhoOcorrencias = ['Mês', 'Funcionário', 'Ocorrência'];

enum _Tabela { guias, ocorrencias, lancamentos }

/// Quantas letras cabem em cada coluna de texto, igual a `banco/folha.sql`.
const _letrasQueCabem = {
  'Funcionário': 120,
  'Cód.': 20,
  'Cargo': 80,
  'Vínculo': 40,
  'Situação': 40,
  'Holerite': 500,
  'Holerite (PDF)': 500,
};
const _letrasNoLancamento = 255;
const _letrasNaOcorrencia = 500;

/// As colunas de dinheiro são DECIMAL(12,2).
const _primeiroValorQueNaoCabe = 10000000000;

/// Falta é do mês, mas quem se afastou por mais tempo pode vir somado.
const _maximoDiasDeFalta = 999;

/// O começo de [texto], para o aviso não repetir um texto enorme.
String _comeco(String texto) => texto.runes.length <= 40
    ? texto
    : '${String.fromCharCodes(texto.runes.take(40))}…';

/// O que saiu do CSV, com avisos das linhas que não deu para ler.
class LeituraFolha {
  final DadosFolha dados;
  final List<String> avisos;

  const LeituraFolha(this.dados, this.avisos);
}

_Tabela? _qualTabela(List<String> nomes) {
  bool tem(String coluna) => nomes.contains(normalizar(coluna));
  if (tem('Cód.') && tem('Funcionário') && tem('Líquido do holerite')) {
    return _Tabela.lancamentos;
  }
  if (tem('Mês (competência)') && tem('Guia INSS do mês (total)')) {
    return _Tabela.guias;
  }
  if (nomes.length >= 3 &&
      nomes[0] == normalizar('Mês') &&
      nomes[1] == normalizar('Funcionário') &&
      nomes[2] == normalizar('Ocorrência')) {
    return _Tabela.ocorrencias;
  }
  return null;
}

/// Lê o CSV da aba da folha. Lança [FormatException] se não achar a tabela
/// de lançamentos.
LeituraFolha lerAbaFolha(String texto) {
  final linhas = lerCsv(texto);
  final dados = DadosFolha();
  final avisos = <String>[];
  _Tabela? atual;
  var pos = <String, int>{};
  var achouLancamentos = false;

  for (var i = 0; i < linhas.length; i++) {
    final linha = linhas[i];
    final numero = i + 1;
    final nomes = [for (final c in linha) normalizar(c)];
    final tabela = _qualTabela(nomes);
    if (tabela != null) {
      atual = tabela;
      pos = {
        for (var j = nomes.length - 1; j >= 0; j--)
          if (nomes[j].isNotEmpty) nomes[j]: j,
      };
      achouLancamentos |= tabela == _Tabela.lancamentos;
      continue;
    }
    if (atual == null) {
      continue;
    }
    final mes = linha.isEmpty ? null : Competencia.ler(linha.first);
    if (mes == null) {
      atual = null; // fim da tabela ("Total 2026", linha vazia, nota...)
      continue;
    }
    String campo(String coluna) {
      final j = pos[normalizar(coluna)];
      return j == null || j >= linha.length ? '' : linha[j].trim();
    }

    // O que não cabe na coluna é avisado aqui, antes de gravar. No banco o
    // arquivo inteiro seria recusado sem dizer em qual linha está o erro.
    String textoQueCabe(String coluna, {int? cabem}) {
      final bruto = campo(coluna);
      final letras = bruto.runes;
      final maximo = cabem ?? _letrasQueCabem[coluna]!;
      if (letras.length <= maximo) {
        return bruto;
      }
      avisos.add(
        'Linha $numero: $coluna "${_comeco(bruto)}" tem ${letras.length} '
        'letras e só cabem $maximo (cortei o fim).',
      );
      return String.fromCharCodes(letras.take(maximo)).trim();
    }

    double valor(String coluna) {
      final bruto = campo(coluna);
      if (bruto.isEmpty || bruto == '–' || bruto == '-' || bruto == '—') {
        return 0;
      }
      final v = lerValorBr(bruto);
      if (v == null) {
        avisos.add(
          'Linha $numero: $coluna "${_comeco(bruto)}" não é número (usei 0).',
        );
        return 0;
      }
      if (v.abs() >= _primeiroValorQueNaoCabe) {
        avisos.add(
          'Linha $numero: $coluna "${_comeco(bruto)}" é grande demais '
          '(usei 0).',
        );
        return 0;
      }
      return v;
    }

    int dias(String coluna) {
      final v = valor(coluna).round();
      if (v < 0 || v > _maximoDiasDeFalta) {
        avisos.add(
          'Linha $numero: $coluna "${_comeco(campo(coluna))}" precisa ficar '
          'entre 0 e $_maximoDiasDeFalta (usei 0).',
        );
        return 0;
      }
      return v;
    }

    switch (atual) {
      case _Tabela.guias:
        dados.guias.add(
          GuiasDoMes(
            mes: mes,
            guiaInss: valor('Guia INSS do mês (total)'),
            fgtsMes: valor('FGTS do mês (guia)'),
            fgtsRescisorio: valor('FGTS rescisório'),
            holerite: textoQueCabe('Holerite (PDF)'),
          ),
        );
      case _Tabela.ocorrencias:
        final nome = campo('Funcionário');
        final ocorrencia = campo('Ocorrência');
        if (nome.isEmpty && ocorrencia.isEmpty) {
          continue;
        }
        dados.ocorrencias.add(
          OcorrenciaFolha(
            mes: mes,
            funcionario: textoQueCabe('Funcionário'),
            texto: textoQueCabe('Ocorrência', cabem: _letrasNaOcorrencia),
          ),
        );
      case _Tabela.lancamentos:
        final nome = textoQueCabe('Funcionário');
        if (nome.isEmpty) {
          avisos.add('Linha $numero: lançamento sem funcionário, pulado.');
          continue;
        }
        dados.lancamentos.add(
          LancamentoFolha(
            mes: mes,
            codigo: textoQueCabe('Cód.'),
            funcionario: nome,
            cargo: textoQueCabe('Cargo'),
            vinculo: textoQueCabe('Vínculo'),
            situacao: textoQueCabe('Situação'),
            salarioBase: valor('Salário base'),
            proventos: valor('Proventos (bruto)'),
            afastamentoInss: valor('Afastamento pago pelo INSS'),
            adiantamentoSalarial: valor('Adiantamento salarial (já pago)'),
            adiantamentoFerias: valor('Adiantamento de férias (já pago)'),
            inssDescontado: valor('INSS descontado'),
            faltasValor: valor('Faltas descontadas (R\$)'),
            diasFalta: dias('Dias de falta'),
            totalDescontos: valor('Total de descontos'),
            liquido: valor('Líquido do holerite'),
            rescisao: valor('Rescisão (TRCT)'),
            fgts: valor('FGTS'),
            ocorrencia: textoQueCabe('Ocorrência', cabem: _letrasNoLancamento),
            holerite: textoQueCabe('Holerite'),
          ),
        );
    }
  }
  if (!achouLancamentos) {
    throw const FormatException(
      'Não achei a tabela "6. Lançamentos por funcionário e mês" (colunas '
      '"Mês", "Cód.", "Funcionário"...). O CSV precisa ser da aba "Folha".',
    );
  }
  return LeituraFolha(dados, avisos);
}

String _campoCsv(String valor) {
  if (valor.contains(',') ||
      valor.contains('"') ||
      valor.contains('\n') ||
      valor.contains(';')) {
    return '"${valor.replaceAll('"', '""')}"';
  }
  return valor;
}

String _mes(Competencia m) => '${m.mes.toString().padLeft(2, '0')}/${m.ano}';

String _r(double v) => v == 0 ? '–' : reais(v);

/// Escreve a folha num CSV com o mesmo jeito da aba (tabelas 1, 5 e 6), que
/// [lerAbaFolha] lê de volta. É o formato do arquivo local `dados/folha/`.
String escreverFolha(DadosFolha dados) {
  final saida = StringBuffer();
  void linha(List<String> campos) =>
      saida.writeln(campos.map(_campoCsv).join(','));

  linha(['Folha de pagamento (cópia do Caderno de Campo)']);
  linha([]);
  linha(['1. Guias do mês']);
  linha(cabecalhoGuias);
  for (final g in dados.guias) {
    linha([
      _mes(g.mes),
      _r(g.guiaInss),
      _r(g.fgtsMes),
      _r(g.fgtsRescisorio),
      g.holerite,
    ]);
  }
  linha([]);
  linha(['5. Ocorrências']);
  linha(cabecalhoOcorrencias);
  for (final o in dados.ocorrencias) {
    linha([_mes(o.mes), o.funcionario, o.texto]);
  }
  linha([]);
  linha(['6. Lançamentos por funcionário e mês']);
  linha(cabecalhoLancamentos);
  for (final l in dados.lancamentos) {
    linha([
      _mes(l.mes),
      l.codigo,
      l.funcionario,
      l.cargo,
      l.vinculo,
      l.situacao,
      _r(l.salarioBase),
      _r(l.proventos),
      _r(l.afastamentoInss),
      _r(l.adiantamentoSalarial),
      _r(l.adiantamentoFerias),
      _r(l.inssDescontado),
      _r(l.faltasValor),
      l.diasFalta == 0 ? '–' : '${l.diasFalta}',
      _r(l.totalDescontos),
      _r(l.liquido),
      _r(l.rescisao),
      _r(l.aPagarNoFechamento),
      _r(l.totalRecebido),
      _r(l.fgts),
      _r(l.custo),
      l.ocorrencia,
      l.holerite,
    ]);
  }
  return saida.toString();
}
