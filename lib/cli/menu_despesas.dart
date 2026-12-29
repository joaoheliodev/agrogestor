import 'dart:io';

import 'package:caderno_fazenda/cli/interacao.dart';
import 'package:caderno_fazenda/cli/menu_notas.dart';
import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/despesas_service.dart';
import 'package:caderno_fazenda/despesas/juntar_planilha.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/tela_texto.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Quantas linhas uma lista mostra antes de perguntar se quer ver mais.
const int _linhasPorPagina = 15;

/// Quem fica no histórico do que é mudado por aqui.
const String _por = 'programa do terminal';

/// O menu "Despesas e cheques": a planilha "Controle de despesas da fazenda"
/// dentro do Caderno.
///
/// Feito para quem não é da informática: as consultas que mais se usam vêm
/// primeiro (cheques que ainda não caíram, dar baixa em cheque, despesas do
/// mês) e, antes de gravar algo esquisito (nº de cheque repetido, valor
/// diferente do extrato, data sem ano), o programa pergunta.
class MenuDespesas {
  final Interacao _ui;
  final DespesasRepository _repo;
  final DateTime Function() _agora;

  MenuDespesas(this._ui, this._repo, {DateTime Function()? agora})
    : _agora = agora ?? DateTime.now;

  DateTime get _hoje {
    final a = _agora();
    return DateTime(a.year, a.month, a.day);
  }

  Future<void> executar() async {
    await _ui.menu('DESPESAS E CHEQUES', [
      OpcaoMenu('Cheques aguardando desconto', _chequesAguardando),
      OpcaoMenu('Dar baixa em cheque (dia em que caiu)', _darBaixa),
      OpcaoMenu('Despesas do mês', _despesasDoMes),
      OpcaoMenu('Contas atrasadas e vencendo nos próximos 7 dias', _vencendo),
      OpcaoMenu('Comparativo mês a mês', _comparativo),
      OpcaoMenu('Lançar conta do mês', _lancarConta),
      OpcaoMenu('Lançar pagamento ou cheque', _lancarPagamento),
      OpcaoMenu('Cadastro de contas', _cadastro),
      OpcaoMenu('Trazer a planilha do Google (arquivos CSV)', _trazer),
      OpcaoMenu('Salvar uma cópia para a planilha (CSV)', _salvar),
      OpcaoMenu('Conferir erros', _conferir),
    ], dicaAtualizada: _dica);
  }

  Future<String> _dica() async {
    final dados = await _repo.carregar();
    final linhas = [
      'Aqui fica a planilha "Controle de despesas da fazenda".',
      'Os dados estão em: ${_repo.origem}.',
    ];
    if (dados.vazio) {
      linhas.add('Ainda está vazio: comece pela opção 9 (trazer a planilha).');
      return linhas.join('\n');
    }
    final cheques = chequesAguardando(dados, _hoje);
    if (cheques.isNotEmpty) {
      final total = cheques.fold(0.0, (s, c) => s + c.valor);
      linhas.add(
        '${_plural(cheques.length, 'cheque')} aguardando desconto '
        '(${reais(total)}).',
      );
    }
    final atrasadas = vencimentos(dados, _hoje).where((v) => v.atrasada);
    if (atrasadas.isNotEmpty) {
      linhas.add(
        atrasadas.length == 1
            ? '1 conta atrasada.'
            : '${atrasadas.length} contas atrasadas.',
      );
    }
    return linhas.join('\n');
  }

  // -------------------------------------------------------------------------
  // Consultas
  // -------------------------------------------------------------------------

  Future<void> _chequesAguardando() async {
    _ui.subtitulo('Cheques aguardando desconto');
    final dados = await _repo.carregar();
    final cheques = chequesAguardando(dados, _hoje);
    if (cheques.isEmpty) {
      _ui.sucesso('Nenhum cheque aguardando: todos já caíram.');
      return;
    }
    _ui.linha('  Hoje: ${dataBr(_hoje)}. Do mais antigo para o mais novo.');
    _ui.linha();
    final linhas = [
      for (final c in cheques)
        [
          c.muitoTempo
              ? '!!'
              : c.atencao
              ? '!'
              : '',
          c.pagamento.numeroCheque,
          c.pagamento.data == null ? '-' : dataBr(c.pagamento.data!),
          c.dias == null ? '-' : '${c.dias}',
          reais(c.valor),
          c.pagamento.quemRecebeu,
          c.partes.map((p) => p.conta).toSet().join(', '),
        ],
    ];
    _paginar(
      tabela(
        ['', 'Nº', 'Entregue', 'Dias', 'Valor', 'Quem recebeu', 'Conta'],
        linhas,
        aDireita: {3, 4},
        larguraMaxima: {5: 24, 6: 16},
      ),
      cabecalho: 2,
    );
    final total = cheques.fold(0.0, (s, c) => s + c.valor);
    _ui.linha();
    _ui.linha('  Total aguardando: ${reais(total)} em ${cheques.length}.');
    final parados = cheques.where((c) => c.muitoTempo).length;
    _ui.linha(
      '  ! = mais de $diasChequeAtencao dias.  '
      '!! = mais de $diasChequeMuitoTempo dias.',
    );
    if (parados > 0) {
      _ui.aviso(
        '${_plural(parados, 'cheque')} com mais de $diasChequeMuitoTempo '
        'dias. Vale conferir no extrato se já caiu antes ou se foi perdido.',
      );
    }
  }

  Future<void> _despesasDoMes() async {
    _ui.subtitulo('Despesas do mês');
    final dados = await _repo.carregar();
    final meses = mesesComContas(dados);
    if (meses.isEmpty) {
      _ui.aviso('Ainda não há contas. Traga a planilha (opção 9).');
      return;
    }
    _ui.linha('  Meses com contas: ${meses.map((m) => m.curto).join(', ')}');
    final mes = _perguntarMes('Qual mês? (ex.: 11/2026)', meses.last);
    if (mes == null) {
      return;
    }
    final contas = despesasDoMes(dados, mes, _hoje);
    _ui.linha();
    _ui.linha('  ${primeiraMaiuscula(mes.porExtenso)}');
    if (contas.isEmpty) {
      _ui.aviso('Nenhuma conta lançada neste mês.');
      return;
    }
    _ui.linha();
    for (final l in tabela(
      ['Conta', 'Tipo', 'Valor', 'Pago', 'Falta', 'Vence', 'Situação'],
      [
        for (final s in contas)
          [
            s.conta.conta,
            s.tipo?.texto ?? '?',
            reais(s.conta.valor),
            reais(s.pago),
            reais(s.falta),
            s.conta.vencimento == null ? '-' : dataBr(s.conta.vencimento!),
            s.estado.texto,
          ],
      ],
      aDireita: {2, 3, 4},
      larguraMaxima: {0: 18},
    )) {
      _ui.linha(l);
    }
    final total = contas.fold(0.0, (s, c) => s + c.conta.valor);
    final pago = contas.fold(0.0, (s, c) => s + c.pago);
    final falta = contas.fold(0.0, (s, c) => s + c.falta);
    _ui.linha();
    _ui.linha('  Total das contas ..... ${reais(total)}');
    _ui.linha('  Já pago .............. ${reais(pago)}');
    _ui.linha('  Falta pagar .......... ${reais(falta)}');
    final aguardando = [
      for (final s in contas)
        for (final p in dados.pagamentosDe(s.conta))
          if (p.chequeAguardando) p,
    ];
    if (aguardando.isNotEmpty) {
      final soma = aguardando.fold(0.0, (s, p) => s + p.valor);
      _ui.linha(
        '  Desse pago, ${reais(soma)} são cheques que ainda não caíram '
        '(${aguardando.length}).',
      );
    }
    for (final s in contas.where((s) => s.aviso.isNotEmpty)) {
      _ui.aviso('${s.conta.conta}: ${s.aviso}.');
    }
  }

  Future<void> _vencendo() async {
    _ui.subtitulo('Contas atrasadas e vencendo nos próximos 7 dias');
    final dados = await _repo.carregar();
    final lista = vencimentos(dados, _hoje);
    _ui.linha('  Hoje: ${dataBr(_hoje)}.');
    if (lista.isEmpty) {
      _ui.sucesso('Nada atrasado e nada vencendo nos próximos 7 dias.');
      return;
    }
    _ui.linha();
    for (final l in tabela(
      ['Conta', 'Mês', 'Vence', 'Falta pagar', 'Quando'],
      [
        for (final v in lista)
          [
            v.situacao.conta.conta,
            v.situacao.conta.mes.curto,
            dataBr(v.situacao.conta.vencimento!),
            reais(v.situacao.falta),
            v.diasParaVencer < 0
                ? 'venceu há ${_plural(-v.diasParaVencer, 'dia')}'
                : v.diasParaVencer == 0
                ? 'vence HOJE'
                : 'vence em ${_plural(v.diasParaVencer, 'dia')}',
          ],
      ],
      aDireita: {3},
    )) {
      _ui.linha(l);
    }
    final total = lista.fold(0.0, (s, v) => s + v.situacao.falta);
    _ui.linha();
    _ui.linha('  Total: ${reais(total)}');
  }

  Future<void> _comparativo() async {
    _ui.subtitulo('Comparativo mês a mês');
    final dados = await _repo.carregar();
    final textoAno = _ui.perguntarTexto('Ano [Enter = ${_hoje.year}]');
    final ano = textoAno == null ? _hoje.year : int.tryParse(textoAno);
    if (ano == null || ano < 1900 || ano > 2999) {
      _ui.aviso('Ano inválido.');
      return;
    }
    final c = comparativoDoAno(dados, ano);
    _ui.linha();
    _ui.linha(
      '  Pelo mês em que o dinheiro saiu do banco. Cheque só entra no mês\n'
      '  em que foi descontado.',
    );
    final usados = [
      for (var i = 0; i < 12; i++)
        if (c.total.meses[i] > 0) i,
    ];
    if (usados.isEmpty) {
      _ui.aviso('Nada saiu do banco em $ano (pelo que está lançado).');
    } else {
      void mostrar(
        String titulo,
        String coluna,
        List<LinhaComparativo> linhas,
      ) {
        _ui.subtitulo(titulo);
        final cab = [
          coluna,
          for (final i in usados) mesCurto(ano, i + 1).substring(0, 3),
          'Total',
        ];
        for (final l in tabela(
          cab,
          [
            for (final linha in linhas)
              if (linha.total > 0)
                [
                  linha.nome,
                  for (final i in usados) _curto(linha.meses[i]),
                  _curto(linha.total),
                ],
          ],
          aDireita: {for (var i = 1; i <= usados.length + 1; i++) i},
          larguraMaxima: {0: 16},
        )) {
          _ui.linha(l);
        }
      }

      mostrar('Por conta', 'Conta', [...c.porConta, c.total]);
      mostrar('Por tipo', 'Tipo', [...c.porTipo, c.total]);
      _ui.linha();
      _ui.linha(
        '  Valores em reais, sem centavos. Total do ano: '
        '${reais(c.total.total)}',
      );
    }
    if (c.chequesSemDesconto > 0) {
      _ui.linha(
        '  Fora da conta: ${reais(c.chequesSemDesconto)} em cheques que '
        'ainda não caíram.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // Lançamentos
  // -------------------------------------------------------------------------

  Future<void> _darBaixa() async {
    _ui.subtitulo('Dar baixa em cheque');
    final antes = await _repo.carregar();
    final dados = antes.copiar();
    final numero = _ui.perguntarTexto('Nº do cheque (Enter = voltar)');
    if (numero == null) {
      return;
    }
    final achados = dados.chequesNumero(numero);
    if (achados.isEmpty) {
      _ui.aviso('Não achei o cheque nº $numero. Confira o número.');
      return;
    }
    var cheque = achados.first;
    if (achados.length > 1) {
      _ui.aviso('Há ${achados.length} cheques com o nº $numero. Qual é?');
      final i = _ui.escolherOpcao('Escolha', [
        for (final p in achados) _descrever(p),
      ]);
      if (i == null) {
        return;
      }
      cheque = achados[i];
    }
    _ui.linha('  ${_descrever(cheque)}');
    if (cheque.dataDesconto != null &&
        !_ui.confirmar(
          'Esse cheque já tem desconto em ${dataBr(cheque.dataDesconto!)}. '
          'Trocar a data?',
        )) {
      return;
    }
    final valor = _ui.perguntarNumero(
      'Valor que saiu no extrato [Enter = ${reais(cheque.valor)}]',
      minimo: 0,
      exclusivo: true,
    );
    if (valor != null &&
        (valor - cheque.valor).abs() > 0.005 &&
        !_ui.confirmar(
          'O extrato (${reais(valor)}) não bate com o cheque '
          '(${reais(cheque.valor)}). Pode ser outro cheque. Dar baixa mesmo '
          'assim?',
        )) {
      return;
    }
    final dia = _perguntarData('Dia em que caiu no banco', padrao: _hoje);
    if (dia == null) {
      return;
    }
    if (cheque.data != null &&
        diasEntre(cheque.data!, dia) < 0 &&
        !_ui.confirmar(
          'O dia do desconto é antes da entrega '
          '(${dataBr(cheque.data!)}). Gravar mesmo assim?',
        )) {
      return;
    }
    final i = dados.pagamentos.indexOf(cheque);
    dados.pagamentos[i] = cheque.descontadoEm(dia);
    await _repo.gravar(dados, antes: antes, por: _por);
    _ui.sucesso(
      'Cheque nº ${cheque.numeroCheque} descontado em ${dataBr(dia)}.',
    );
  }

  Future<void> _lancarConta() async {
    _ui.subtitulo('Lançar conta do mês');
    final antes = await _repo.carregar();
    final dados = antes.copiar();
    final conta = _escolherConta(dados);
    if (conta == null) {
      return;
    }
    final mes = _perguntarMes('Mês da conta', Competencia.de(_hoje));
    if (mes == null) {
      return;
    }
    final existente = dados.contaDoMes(conta.nome, mes);
    if (existente != null) {
      _ui.aviso(
        '${existente.chave} já está lançada com ${reais(existente.valor)}.',
      );
      final mais = _ui.perguntarNumero(
        'Somar quanto a ela? (Enter = nada)',
        minimo: 0,
        exclusivo: true,
      );
      if (mais == null) {
        return;
      }
      final i = dados.contasDoMes.indexOf(existente);
      dados.contasDoMes[i] = existente.copiar(
        valor: centavos(existente.valor + mais),
      );
      await _repo.gravar(dados, antes: antes, por: _por);
      _ui.sucesso(
        '${existente.chave} agora vale '
        '${reais(dados.contasDoMes[i].valor)}.',
      );
      return;
    }
    final valor = _ui.perguntarNumero('Valor da conta (R\$)', minimo: 0);
    if (valor == null) {
      return;
    }
    final vence = _perguntarData('Vence em (Enter = sem vencimento)');
    final obs = _ui.perguntarTexto('Observação (Enter = nenhuma)') ?? '';
    final nova = ContaDoMes(
      conta: conta.nome,
      mes: mes,
      valor: valor,
      vencimento: vence,
      observacao: obs,
    );
    dados.contasDoMes.add(nova);
    await _repo.gravar(dados, antes: antes, por: _por);
    _ui.sucesso('Conta lançada: ${nova.chave}, ${reais(valor)}.');
  }

  Future<void> _lancarPagamento() async {
    _ui.subtitulo('Lançar pagamento ou cheque');
    final antes = await _repo.carregar();
    final dados = antes.copiar();
    final conta = _escolherConta(dados);
    if (conta == null) {
      return;
    }
    final iForma = _ui.escolherOpcao('Como pagou?', [
      for (final f in FormaPagamento.values) f.texto,
    ]);
    if (iForma == null) {
      return;
    }
    final forma = FormaPagamento.values[iForma];
    final cheque = forma == FormaPagamento.cheque;
    var numero = '';
    var quem = '';
    if (cheque) {
      final n = _ui.perguntarTexto('Nº do cheque');
      if (n == null) {
        _ui.aviso('Cheque precisa do número. Nada foi gravado.');
        return;
      }
      numero = n;
      final repetidos = dados.chequesNumero(numero);
      if (repetidos.isNotEmpty) {
        _ui.aviso('Já existe cheque com o nº $numero:');
        for (final p in repetidos) {
          _ui.linha('    ${_descrever(p)}');
        }
        if (!_ui.confirmar('Lançar outro com o mesmo número?')) {
          return;
        }
      }
    }
    final valor = _ui.perguntarNumero(
      'Valor pago (R\$)',
      minimo: 0,
      exclusivo: true,
    );
    if (valor == null) {
      return;
    }
    final data = _perguntarData(
      cheque ? 'Data da entrega do cheque' : 'Data do pagamento',
      padrao: _hoje,
    );
    if (data == null) {
      return;
    }
    if (cheque) {
      quem = _ui.perguntarTexto('Quem recebeu o cheque') ?? '';
    }
    final mes = _perguntarMes(
      'Esse pagamento é da conta de qual mês?',
      Competencia.de(data),
    );
    if (mes == null) {
      return;
    }
    final obs = _ui.perguntarTexto('Observação (Enter = nenhuma)') ?? '';
    final contaDoMes = dados.contaDoMes(conta.nome, mes);
    final novo = Pagamento(
      conta: conta.nome,
      mesDaConta: mes,
      numeroDaConta: contaDoMes?.numero ?? 1,
      forma: forma,
      valor: valor,
      data: data,
      numeroCheque: numero,
      quemRecebeu: quem,
      observacao: obs,
    );
    if (contaDoMes == null) {
      _ui.linha(
        '  Ainda não há "${chaveDaConta(conta.nome, mes)}" em Contas do mês.',
      );
      if (!_ui.confirmar(
        'Criar com ${reais(valor)} e vencimento ${dataBr(data)}?',
        padrao: true,
      )) {
        _ui.aviso('Sem a conta do mês o pagamento fica solto. Nada gravado.');
        return;
      }
      dados.contasDoMes.add(
        ContaDoMes(conta: conta.nome, mes: mes, valor: valor, vencimento: data),
      );
    } else {
      final pago = situacaoDaConta(dados, contaDoMes, _hoje).pago + valor;
      if (pago - contaDoMes.valor > 0.005) {
        _ui.aviso(
          'Com este pagamento, ${contaDoMes.chave} fica com ${reais(pago)} '
          'pagos, mais que o valor da conta (${reais(contaDoMes.valor)}).',
        );
        if (_ui.confirmar(
          'Aumentar o valor da conta para ${reais(pago)}?',
          padrao: true,
        )) {
          final i = dados.contasDoMes.indexOf(contaDoMes);
          dados.contasDoMes[i] = contaDoMes.copiar(valor: centavos(pago));
        }
      }
    }
    dados.pagamentos.add(novo);
    await _repo.gravar(dados, antes: antes, por: _por);
    _ui.sucesso('Lançado: ${_descrever(novo)}.');
  }

  Future<void> _cadastro() async {
    _ui.subtitulo('Cadastro de contas');
    final antes = await _repo.carregar();
    final dados = antes.copiar();
    if (dados.contas.isEmpty) {
      _ui.linha('  Nenhuma conta cadastrada.');
    } else {
      for (final l in tabela(
        ['Conta', 'Tipo', 'Em uso', 'Observação'],
        [
          for (final c in dados.contasPorNome)
            [c.nome, c.tipo.texto, c.emUso ? 'sim' : 'não', c.observacao],
        ],
        larguraMaxima: {3: 30},
      )) {
        _ui.linha(l);
      }
    }
    _ui.linha();
    if (!_ui.confirmar('Cadastrar uma conta nova?')) {
      return;
    }
    _ui.linha(
      '  Dica: agrupe por tipo de gasto (Combustível, Compras, Salários...),\n'
      '  não uma conta para cada pessoa ou loja.',
    );
    final nome = _ui.perguntarTexto('Nome da conta');
    if (nome == null) {
      return;
    }
    if (dados.conta(nome) != null) {
      _ui.aviso('Já existe a conta "${dados.conta(nome)!.nome}".');
      return;
    }
    final iTipo = _ui.escolherOpcao('Tipo', [
      for (final t in TipoConta.values) t.texto,
    ]);
    if (iTipo == null) {
      return;
    }
    final obs = _ui.perguntarTexto('Observação (Enter = nenhuma)') ?? '';
    dados.contas.add(
      ContaDespesa(nome: nome, tipo: TipoConta.values[iTipo], observacao: obs),
    );
    await _repo.gravar(dados, antes: antes, por: _por);
    _ui.sucesso('Conta "$nome" cadastrada.');
  }

  // -------------------------------------------------------------------------
  // Planilha do Google
  // -------------------------------------------------------------------------

  Future<void> _trazer() async {
    _ui.subtitulo('Trazer a planilha do Google');
    _ui.linha(
      '  1. Abra "Controle de despesas da fazenda" no Google Sheets.\n'
      '  2. Em cada aba (Cadastro de contas, Contas do mês, Pagamentos):\n'
      '     Arquivo > Fazer download > Valores separados por vírgula (.csv).\n'
      '  3. Digite abaixo onde cada arquivo foi salvo, um por vez.\n'
      '     O programa descobre sozinho de qual aba é cada arquivo.',
    );
    final lidas = <AbaDespesas, LeituraDespesas>{};
    while (true) {
      final caminho = _perguntarCaminho(
        lidas.isEmpty
            ? 'Arquivo .csv (Enter = voltar)'
            : 'Outro arquivo .csv (Enter = terminar)',
      );
      if (caminho == null) {
        break;
      }
      final arquivo = File(caminho);
      if (!await arquivo.exists()) {
        _ui.aviso('Não achei "$caminho".');
        continue;
      }
      try {
        final leitura = lerAbaDespesas(MenuNotas.lerTexto(arquivo));
        lidas[leitura.aba] = leitura;
        _ui.linha(
          '  Aba "${leitura.aba.titulo}": ${leitura.linhas} linhas lidas, '
          '${leitura.linhasVazias} vazia(s) pulada(s).',
        );
        if (leitura.avisos.isNotEmpty) {
          _ui.aviso('${leitura.avisos.length} linha(s) com problema:');
          _paginar([for (final a in leitura.avisos) '    $a']);
        }
      } on FormatException catch (erro) {
        _ui.aviso(erro.message);
      }
      if (lidas.length == AbaDespesas.values.length) {
        break;
      }
    }
    if (lidas.isEmpty) {
      return;
    }
    final dados = await _repo.carregar();
    final previa = DespesasService.previaDaPlanilha(dados, lidas);
    _ui.linha();
    _ui.linha('  Vai trocar no Caderno:');
    for (final r in previa.resumos) {
      _ui.linha(
        '    ${r.aba.titulo}: ${r.naPlanilha} linhas na planilha, '
        '${r.novos} novas, ${r.alterados} mudam, ${r.saem.length} saem',
      );
      _paginar([for (final linha in r.saem) '      sai: $linha']);
    }
    if (previa.abasMantidas.isNotEmpty) {
      _ui.linha('    (continua como está: ${previa.abasMantidas.join(', ')})');
    }
    if (previa.gastosDoSistema > 0) {
      _ui.linha(
        '    ${_plural(previa.gastosDoSistema, 'gasto')} de fora da planilha '
        'não muda.',
      );
    }
    if (!_ui.confirmar('Trocar?', padrao: true)) {
      return;
    }
    final novo = juntarPlanilha(dados, lidas).dados;
    await _repo.gravar(novo, antes: dados, por: _por);
    _ui.sucesso('Planilha trazida.');
    final problemas = conferirDespesas(novo, _hoje);
    if (problemas.isNotEmpty) {
      _ui.aviso(
        '${_plural(problemas.length, 'ponto')} para conferir: veja em '
        '"Conferir erros" (opção 11).',
      );
    }
  }

  Future<void> _salvar() async {
    _ui.subtitulo('Salvar uma cópia para a planilha do Google');
    final dados = await _repo.carregar();
    if (dados.vazio) {
      _ui.aviso('Não há nada para salvar.');
      return;
    }
    final padrao = 'despesas_${dataIso(_hoje)}';
    final pasta =
        _perguntarCaminho('Pasta onde salvar [Enter = $padrao]') ?? padrao;
    await Directory(pasta).create(recursive: true);
    await File('$pasta/cadastro_de_contas.csv')
        .writeAsString(escreverCadastro(dados));
    await File('$pasta/contas_do_mes.csv')
        .writeAsString(escreverContasDoMes(dados, _hoje));
    await File('$pasta/pagamentos.csv')
        .writeAsString(escreverPagamentos(dados, _hoje));
    _ui.sucesso('Três arquivos salvos em $pasta/.');
    _ui.linha(
      '  As colunas "(automático)" vão preenchidas só para conferência: na\n'
      '  planilha elas são fórmulas. Para levar ao Google, abra numa aba nova\n'
      '  (Arquivo > Importar > "Inserir novas páginas"), confira e copie só as\n'
      '  colunas que não são automáticas para a planilha oficial.',
    );
  }

  Future<void> _conferir() async {
    _ui.subtitulo('Conferir erros');
    final dados = await _repo.carregar();
    final problemas = conferirDespesas(dados, _hoje);
    if (problemas.isEmpty) {
      _ui.sucesso(
        'Nada de errado em ${dados.contasDoMes.length} contas e '
        '${dados.pagamentos.length} pagamentos.',
      );
      return;
    }
    final linhas = <String>[];
    for (final tipo in TipoProblemaDespesa.values) {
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
    _ui.linha();
    _ui.linha(
      '  Corrija na planilha do Google e traga de novo (opção 9), ou use as\n'
      '  opções de lançamento e baixa de cheque.',
    );
  }

  // -------------------------------------------------------------------------
  // Ajudantes
  // -------------------------------------------------------------------------

  String _descrever(Pagamento p) {
    final data = p.data == null ? 'sem data' : dataBr(p.data!);
    final partes = <String>[
      if (p.eCheque) 'cheque ${p.numeroCheque}' else p.forma.texto,
      reais(p.valor),
      data,
      if (p.quemRecebeu.isNotEmpty) p.quemRecebeu,
      p.chave,
      if (p.eCheque)
        p.dataDesconto == null
            ? 'aguardando desconto'
            : 'descontado em ${dataBr(p.dataDesconto!)}',
    ];
    return partes.join(', ');
  }

  ContaDespesa? _escolherConta(DadosDespesas dados) {
    final contas = dados.contasPorNome.where((c) => c.emUso).toList();
    if (contas.isEmpty) {
      _ui.aviso(
        'Não há contas no cadastro. Cadastre na opção 8 ou traga a planilha.',
      );
      return null;
    }
    final i = _ui.escolherOpcao('Qual conta?', [
      for (final c in contas) c.nome,
    ]);
    return i == null ? null : contas[i];
  }

  /// Pergunta um mês (`11/2026`, `nov/2026`...). Enter vale [padrao].
  Competencia? _perguntarMes(String rotulo, Competencia padrao) {
    while (true) {
      final resposta = _ui.perguntarTexto('$rotulo [Enter = ${padrao.curto}]');
      if (resposta == null) {
        return padrao;
      }
      final mes = Competencia.ler(resposta);
      if (mes != null) {
        return mes;
      }
      _ui.linha('  Não entendi o mês. Use mês/ano, por exemplo 11/2026.');
    }
  }

  /// Pergunta uma data dia/mês/ano. Enter vale [padrao] (ou null se não
  /// houver padrão). Data sem ano: pergunta se é do ano atual, como o chat de
  /// planilhas fazia.
  DateTime? _perguntarData(String rotulo, {DateTime? padrao}) {
    final dica = padrao == null ? '' : ' [Enter = ${dataBr(padrao)}]';
    while (true) {
      final resposta = _ui.perguntarTexto('$rotulo$dica');
      if (resposta == null) {
        return padrao;
      }
      final semAno = RegExp(r'^(\d{1,2})/(\d{1,2})$').firstMatch(resposta);
      if (semAno != null) {
        final data = lerDataBr('$resposta/${_hoje.year}');
        if (data != null &&
            _ui.confirmar('Sem ano: é ${dataBr(data)}?', padrao: true)) {
          return data;
        }
        continue;
      }
      final data = lerDataBr(resposta);
      if (data != null) {
        return data;
      }
      _ui.linha('  Data inválida. Use dia/mês/ano, por exemplo 05/10/2026.');
    }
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

/// Valor sem centavos, para caber nas colunas do comparativo: `1.292`.
String _curto(double valor) {
  if (valor.abs() < 0.005) {
    return '-';
  }
  return quantidadeBr(valor.roundToDouble(), 0);
}

String _plural(int quantidade, String singular) {
  return quantidade == 1 ? '1 $singular' : '$quantidade ${singular}s';
}
