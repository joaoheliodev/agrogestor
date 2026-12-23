import 'dart:io';

import 'package:caderno_fazenda/cli/interacao.dart';
import 'package:caderno_fazenda/cli/menu_notas.dart';
import 'package:caderno_fazenda/folha/consultas_folha.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/planilha_folha_csv.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/tela_texto.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Quantas linhas uma lista mostra antes de perguntar se quer ver mais.
const int _linhasPorPagina = 15;

/// O menu "Folha de pagamento": a aba da folha de cada ano ("Folha 2026") dentro
/// do Caderno, só para consulta (quem manda na folha é a contabilidade).
///
/// Tem salário dos funcionários: os dados ficam só no computador ou no banco
/// da folha, com usuário próprio (ver `folha_repository_mysql.dart`).
class MenuFolha {
  final Interacao _ui;
  final FolhaRepository _repo;
  final DateTime Function() _agora;

  /// Aviso de onde a folha está (arquivo local ou banco), mostrado no topo.
  final String? _avisoOrigem;

  MenuFolha(
    this._ui,
    this._repo, {
    DateTime Function()? agora,
    this._avisoOrigem,
  }) : _agora = agora ?? DateTime.now;

  Future<void> executar() async {
    await _ui.menu('FOLHA DE PAGAMENTO', [
      OpcaoMenu('Resumo do mês (quanto pagar e quando)', _resumoMes),
      OpcaoMenu('Quanto pagar a cada funcionário no fechamento', _aPagar),
      OpcaoMenu('Adiantamentos já pagos no mês', _adiantamentos),
      OpcaoMenu('Resumo do ano, mês a mês', _anoPorMes),
      OpcaoMenu('Resumo do ano por funcionário', _anoPorFuncionario),
      OpcaoMenu('Histórico de um funcionário', _historico),
      OpcaoMenu('Ocorrências (férias, afastamentos, demissões)', _ocorrencias),
      OpcaoMenu('Trazer a folha da planilha (arquivo CSV)', _trazer),
      OpcaoMenu('Conferir erros', _conferir),
    ], dicaAtualizada: _dica);
  }

  Future<String> _dica() async {
    final dados = await _repo.carregar();
    final linhas = [
      'Consulta da folha que vem da contabilidade (abas "Folha" da planilha).',
      'Os dados estão em: ${_repo.origem}.',
      ?_avisoOrigem,
      'Atenção: tem salário dos funcionários. Não mande estes dados a ninguém.',
    ];
    if (dados.vazio) {
      linhas.add('Ainda está vazio: comece pela opção 8 (trazer a folha).');
    } else {
      final meses = dados.meses;
      linhas.add(
        'Meses na folha: de ${meses.first.curto} até ${meses.last.curto}.',
      );
    }
    return linhas.join('\n');
  }

  Future<DadosFolha?> _dados() async {
    final dados = await _repo.carregar();
    if (dados.lancamentos.isEmpty) {
      _ui.aviso('A folha está vazia. Traga a planilha (opção 8).');
      return null;
    }
    return dados;
  }

  // -------------------------------------------------------------------------
  // Consultas
  // -------------------------------------------------------------------------

  Future<void> _resumoMes() async {
    _ui.subtitulo('Resumo do mês');
    final dados = await _dados();
    final mes = dados == null ? null : _perguntarMes(dados);
    if (dados == null || mes == null) {
      return;
    }
    final r = resumoDoMes(dados, mes);
    _ui.linha();
    _ui.linha('  ${primeiraMaiuscula(mes.porExtenso)}');
    _ui.linha();
    _ui.linha('  Funcionários na folha .......... ${r.funcionarios}');
    _ui.linha('  Proventos (bruto) .............. ${reais(r.proventos)}');
    _ui.linha('  Adiantamentos já pagos ......... ${reais(r.adiantamentos)}');
    _ui.linha('  Líquido dos holerites .......... ${reais(r.liquido)}');
    _ui.linha('  Rescisões a pagar .............. ${reais(r.rescisoes)}');
    _ui.linha(
      '  A PAGAR NO FECHAMENTO .......... ${reais(r.aPagarNoFechamento)}',
    );
    _ui.linha(
      '  Pagar salários até ............. ${dataBr(r.pagarSalariosAte)} '
      '(5º dia útil)',
    );
    _ui.linha();
    _ui.linha('  INSS descontado dos funcionários ${reais(r.inssDescontado)}');
    if (r.guias == null) {
      _ui.aviso('As guias de INSS e FGTS deste mês não vieram na planilha.');
    } else {
      _ui.linha(
        '  Guia do INSS (total) ........... ${reais(r.guias!.guiaInss)}',
      );
      _ui.linha('  INSS da empresa ................ ${reais(r.inssEmpresa!)}');
      _ui.linha('  FGTS do mês .................... ${reais(r.fgts)}');
      if (r.guias!.fgtsRescisorio > 0) {
        _ui.linha(
          '  FGTS rescisório ................ '
          '${reais(r.guias!.fgtsRescisorio)}',
        );
      }
    }
    _ui.linha(
      '  Vencimento INSS e FGTS ......... ${dataBr(r.vencimentoGuias)}',
    );
    _ui.linha();
    _ui.linha('  Custo total do mês ............. ${reais(r.custoTotal)}');
    _ui.linha(
      '  (bruto sem afastamento pago pelo INSS + FGTS + INSS da empresa)',
    );
    _ui.linha(
      '  Feriados não são descontados das datas: se cair em feriado, '
      'pague antes.',
    );
  }

  Future<void> _aPagar() async {
    _ui.subtitulo('Quanto pagar a cada funcionário no fechamento');
    final dados = await _dados();
    final mes = dados == null ? null : _perguntarMes(dados);
    if (dados == null || mes == null) {
      return;
    }
    final lista = _ordenar(dados.doMes(mes));
    _ui.linha();
    _ui.linha(
      '  ${primeiraMaiuscula(mes.porExtenso)}. Os adiantamentos já foram '
      'pagos e já estão descontados.',
    );
    _ui.linha();
    _paginar(
      tabela(
        ['Funcionário', 'Líquido', 'Rescisão', 'A pagar'],
        [
          for (final l in lista)
            if (l.aPagarNoFechamento > 0)
              [
                l.funcionario,
                reais(l.liquido),
                l.rescisao == 0 ? '-' : reais(l.rescisao),
                reais(l.aPagarNoFechamento),
              ],
        ],
        aDireita: {1, 2, 3},
        larguraMaxima: {0: 34},
      ),
      cabecalho: 2,
    );
    final total = lista.fold(0.0, (s, l) => s + l.aPagarNoFechamento);
    _ui.linha();
    _ui.linha('  Total do mês: ${reais(total)}');
    _ui.linha('  Pagar até ${dataBr(quintoDiaUtil(mes))} (5º dia útil).');
  }

  Future<void> _adiantamentos() async {
    _ui.subtitulo('Adiantamentos já pagos no mês');
    final dados = await _dados();
    final mes = dados == null ? null : _perguntarMes(dados);
    if (dados == null || mes == null) {
      return;
    }
    final lista = [
      for (final l in _ordenar(dados.doMes(mes)))
        if (l.adiantamentos > 0) l,
    ];
    if (lista.isEmpty) {
      _ui.linha('  Nenhum adiantamento em ${mes.porExtenso}.');
      return;
    }
    _ui.linha();
    _paginar(
      tabela(
        ['Funcionário', 'Vale (salário)', 'Férias', 'Total'],
        [
          for (final l in lista)
            [
              l.funcionario,
              _r(l.adiantamentoSalarial),
              _r(l.adiantamentoFerias),
              reais(l.adiantamentos),
            ],
        ],
        aDireita: {1, 2, 3},
        larguraMaxima: {0: 34},
      ),
      cabecalho: 2,
    );
    final total = lista.fold(0.0, (s, l) => s + l.adiantamentos);
    _ui.linha();
    _ui.linha('  Total: ${reais(total)}');
  }

  Future<void> _anoPorMes() async {
    _ui.subtitulo('Resumo do ano, mês a mês');
    final dados = await _dados();
    final ano = dados == null ? null : _perguntarAno(dados);
    if (dados == null || ano == null) {
      return;
    }
    final meses = resumoDoAno(dados, ano);
    if (meses.isEmpty) {
      _ui.aviso('Nenhum mês de $ano na folha.');
      return;
    }
    _ui.linha();
    for (final l in tabela(
      ['Mês', 'Pessoas', 'Bruto', 'A pagar', 'Pagar até', 'Custo'],
      [
        for (final r in meses)
          [
            r.mes.curto,
            '${r.funcionarios}',
            reais(r.proventos),
            reais(r.aPagarNoFechamento),
            dataBr(r.pagarSalariosAte),
            reais(r.custoTotal),
          ],
        [
          'Total',
          '',
          reais(meses.fold(0.0, (s, r) => s + r.proventos)),
          reais(meses.fold(0.0, (s, r) => s + r.aPagarNoFechamento)),
          '',
          reais(meses.fold(0.0, (s, r) => s + r.custoTotal)),
        ],
      ],
      aDireita: {1, 2, 3, 5},
    )) {
      _ui.linha(l);
    }
    _ui.linha();
    _ui.linha('  "Pessoas" soma quem está na folha em cada mês.');
  }

  Future<void> _anoPorFuncionario() async {
    _ui.subtitulo('Resumo do ano por funcionário');
    final dados = await _dados();
    final ano = dados == null ? null : _perguntarAno(dados);
    if (dados == null || ano == null) {
      return;
    }
    final lista = resumoPorFuncionario(dados, ano);
    _ui.linha();
    _paginar(
      tabela(
        ['Funcionário', 'Meses', 'Total recebido', 'Custo', 'Faltas'],
        [
          for (final r in lista)
            [
              r.funcionario,
              '${r.meses}',
              reais(r.totalRecebido),
              reais(r.custo),
              r.diasFalta == 0 ? '-' : '${r.diasFalta} dia(s)',
            ],
        ],
        aDireita: {1, 2, 3, 4},
        larguraMaxima: {0: 34},
      ),
      cabecalho: 2,
    );
    _ui.linha();
    _ui.linha(
      '  Total recebido = adiantamentos + líquido + rescisão. Custo = bruto\n'
      '  sem o afastamento pago pelo INSS + FGTS.',
    );
  }

  Future<void> _historico() async {
    _ui.subtitulo('Histórico de um funcionário');
    final dados = await _dados();
    if (dados == null) {
      return;
    }
    final busca = _ui.perguntarTexto('Parte do nome (Enter = voltar)');
    if (busca == null) {
      return;
    }
    final achados = procurarFuncionario(dados, busca);
    if (achados.isEmpty) {
      _ui.aviso('Ninguém na folha com "$busca" no nome.');
      return;
    }
    var nome = achados.first;
    if (achados.length > 1) {
      final i = _ui.escolherOpcao('Qual deles?', achados);
      if (i == null) {
        return;
      }
      nome = achados[i];
    }
    final ano = _perguntarAno(dados);
    if (ano == null) {
      return;
    }
    final lista = historicoDoFuncionario(dados, nome, ano);
    _ui.linha();
    _ui.linha('  $nome, $ano');
    if (lista.isEmpty) {
      _ui.aviso('Sem lançamentos em $ano.');
      return;
    }
    final ultimo = lista.last;
    _ui.linha(
      '  ${[ultimo.cargo, ultimo.vinculo].where((t) => t.isNotEmpty).join(', ')}',
    );
    _ui.linha();
    for (final l in tabela(
      [
        'Mês',
        'Situação',
        'Bruto',
        'Adiant.',
        'Líquido',
        'Rescisão',
        'Recebido',
        'Faltas',
      ],
      [
        for (final l in lista)
          [
            l.mes.curto,
            l.situacao,
            reais(l.proventos),
            _r(l.adiantamentos),
            reais(l.liquido),
            _r(l.rescisao),
            reais(l.totalRecebido),
            l.diasFalta == 0 ? '-' : '${l.diasFalta}',
          ],
      ],
      aDireita: {2, 3, 4, 5, 6, 7},
      larguraMaxima: {1: 14},
    )) {
      _ui.linha(l);
    }
    final total = lista.fold(0.0, (s, l) => s + l.totalRecebido);
    _ui.linha();
    _ui.linha('  Total recebido em $ano: ${reais(total)}');
    final chave = normalizar(nome);
    final ocorrencias = [
      for (final o in dados.ocorrencias)
        if (o.mes.ano == ano && normalizar(o.funcionario) == chave) o,
    ];
    if (ocorrencias.isNotEmpty) {
      _ui.subtitulo('Ocorrências');
      for (final o in ocorrencias) {
        _ui.linha('  ${o.mes.curto}: ${o.texto}');
      }
    }
  }

  Future<void> _ocorrencias() async {
    _ui.subtitulo('Ocorrências (férias, afastamentos, demissões)');
    final dados = await _repo.carregar();
    if (dados.ocorrencias.isEmpty) {
      _ui.linha('  Nenhuma ocorrência na folha.');
      return;
    }
    final ano = _perguntarAno(dados);
    if (ano == null) {
      return;
    }
    final lista = [
      for (final o in dados.ocorrencias)
        if (o.mes.ano == ano) o,
    ];
    if (lista.isEmpty) {
      _ui.linha('  Nenhuma ocorrência em $ano.');
      return;
    }
    _ui.linha();
    _paginar([
      for (final o in lista) '  ${o.mes.curto}  ${o.funcionario}: ${o.texto}',
    ]);
  }

  // -------------------------------------------------------------------------
  // Trazer e conferir
  // -------------------------------------------------------------------------

  Future<void> _trazer() async {
    _ui.subtitulo('Trazer a folha da planilha');
    _ui.linha(
      '  1. Abra a aba da folha do ano (ex.: "Folha 2026") no Google Sheets.\n'
      '  2. Arquivo > Fazer download > Valores separados por vírgula (.csv).\n'
      '  3. Digite abaixo onde o arquivo foi salvo.\n'
      '  Os meses que vierem no arquivo substituem os mesmos meses daqui; os\n'
      '  outros continuam (trazer um ano não apaga os outros).\n'
      '  Depois de trazer, apague o CSV baixado: ele tem salários.',
    );
    final caminho = _perguntarCaminho('Arquivo .csv (Enter = voltar)');
    if (caminho == null) {
      return;
    }
    final arquivo = File(caminho);
    if (!await arquivo.exists()) {
      _ui.aviso('Não achei "$caminho".');
      return;
    }
    final LeituraFolha leitura;
    try {
      leitura = lerAbaFolha(MenuNotas.lerTexto(arquivo));
    } on FormatException catch (erro) {
      _ui.aviso(erro.message);
      return;
    }
    final novos = leitura.dados;
    final meses = novos.meses;
    _ui.linha();
    if (meses.isEmpty) {
      _ui.aviso('O arquivo não tem nenhum lançamento.');
      return;
    }
    _ui.linha(
      '  Meses ............... ${meses.first.curto} a ${meses.last.curto}',
    );
    _ui.linha('  Lançamentos ......... ${novos.lancamentos.length}');
    _ui.linha('  Funcionários ........ ${novos.funcionarios.length}');
    _ui.linha('  Guias do mês ........ ${novos.guias.length}');
    _ui.linha('  Ocorrências ......... ${novos.ocorrencias.length}');
    if (leitura.avisos.isNotEmpty) {
      _ui.aviso('${leitura.avisos.length} campo(s) com problema:');
      _paginar([for (final a in leitura.avisos) '    $a']);
    }
    if (!_ui.confirmar('Gravar?', padrao: true)) {
      return;
    }
    final atuais = await _repo.carregar();
    final juntos = atuais.juntar(novos);
    final repetidos = ligacoesDaFolhaQueFaltam(juntos);
    if (repetidos.isNotEmpty) {
      _ui.aviso(
        'Nada foi gravado: o arquivo tem ${repetidos.length} repetição(ões). '
        'Corrija na planilha e traga de novo:',
      );
      _paginar([for (final r in repetidos) '    $r']);
      return;
    }
    await _repo.gravar(juntos);
    _ui.sucesso(
      'Folha trazida. Agora há ${juntos.meses.length} meses na folha.',
    );
    final problemas = conferirFolha(juntos);
    if (problemas.isNotEmpty) {
      _ui.aviso(
        '${problemas.length} ponto(s) para conferir: veja em "Conferir '
        'erros" (opção 9).',
      );
    }
  }

  Future<void> _conferir() async {
    _ui.subtitulo('Conferir erros');
    final dados = await _repo.carregar();
    final problemas = conferirFolha(dados);
    if (problemas.isEmpty) {
      _ui.sucesso('Nada de errado em ${dados.lancamentos.length} lançamentos.');
      return;
    }
    final linhas = <String>[];
    for (final tipo in TipoProblemaFolha.values) {
      final lista = problemas.where((p) => p.tipo == tipo).toList();
      if (lista.isEmpty) {
        continue;
      }
      linhas.add('  ${tipo.titulo} (${lista.length}):');
      for (final p in lista) {
        linhas.add('    - ${p.texto}');
      }
    }
    _paginar(linhas);
  }

  // -------------------------------------------------------------------------
  // Ajudantes
  // -------------------------------------------------------------------------

  List<LancamentoFolha> _ordenar(List<LancamentoFolha> lista) => lista
    ..sort(
      (a, b) => normalizar(a.funcionario).compareTo(normalizar(b.funcionario)),
    );

  Competencia? _perguntarMes(DadosFolha dados) {
    final meses = dados.meses;
    final padrao = meses.last;
    while (true) {
      final resposta = _ui.perguntarTexto(
        'Qual mês? (ex.: 11/2026) [Enter = ${padrao.curto}]',
      );
      if (resposta == null) {
        return padrao;
      }
      final mes = Competencia.ler(resposta);
      if (mes == null) {
        _ui.linha('  Não entendi o mês. Use mês/ano, por exemplo 11/2026.');
        continue;
      }
      if (!meses.contains(mes)) {
        _ui.linha(
          '  ${mes.curto} não está na folha. Há de ${meses.first.curto} '
          'até ${meses.last.curto}.',
        );
        continue;
      }
      return mes;
    }
  }

  int? _perguntarAno(DadosFolha dados) {
    final anos = {
      for (final l in dados.lancamentos) l.mes.ano,
      for (final o in dados.ocorrencias) o.mes.ano,
    };
    final padrao = anos.isEmpty
        ? _agora().year
        : anos.reduce((a, b) => a > b ? a : b);
    final resposta = _ui.perguntarTexto('Ano [Enter = $padrao]');
    if (resposta == null) {
      return padrao;
    }
    final ano = int.tryParse(resposta);
    if (ano == null || ano < 1900 || ano > 2999) {
      _ui.aviso('Ano inválido.');
      return null;
    }
    return ano;
  }

  void _paginar(List<String> linhas, {int cabecalho = 0}) {
    for (final l in linhas.take(cabecalho)) {
      _ui.linha(l);
    }
    final corpo = linhas.skip(cabecalho).toList();
    for (var i = 0; i < corpo.length; i++) {
      if (i > 0 && i % _linhasPorPagina == 0) {
        final resta = corpo.length - i;
        if (!_ui.confirmar('  Ver mais $resta linhas?', padrao: true)) {
          return;
        }
      }
      _ui.linha(corpo[i]);
    }
  }

  String? _perguntarCaminho(String rotulo) {
    var caminho = _ui.perguntarTexto(rotulo);
    if (caminho == null) {
      return null;
    }
    caminho = caminho.replaceAll('"', '').replaceAll("'", '').trim();
    final casa =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (caminho.startsWith('~') && casa != null) {
      caminho = casa + caminho.substring(1);
    }
    return caminho;
  }
}

String _r(double v) => v == 0 ? '-' : reais(v);
