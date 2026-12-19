import 'dart:async';

import 'package:caderno_fazenda/despesas/consultas_despesas.dart';
import 'package:caderno_fazenda/despesas/despesas_repository.dart';
import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/despesas/planilha_despesas_csv.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/valor_fora_do_comum_exception.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart';
import 'package:caderno_fazenda/notas/texto_simples.dart';

/// Identificador estável de um cheque para dar baixa sem depender da posição
/// dele na lista (protege quando dois administradores usam ao mesmo tempo).
String assinaturaDoCheque(Pagamento p) {
  final data = p.data == null ? '' : dataIso(p.data!);
  final valorCent = (p.valor * 100).round();
  return '${p.numeroCheque.trim()}|${normalizar(p.conta)}|${p.mesDaConta.iso}'
      '|$valorCent|$data';
}

/// Resumo de uma aba lida para prévia de importação CSV.
class ResumoAbaImportacao {
  final AbaDespesas aba;
  final int atuais;
  final int naPlanilha;
  final int novos;
  final int alterados;
  final List<String> avisos;

  const ResumoAbaImportacao({
    required this.aba,
    required this.atuais,
    required this.naPlanilha,
    required this.novos,
    required this.alterados,
    required this.avisos,
  });
}

/// Prévia completa de importação CSV antes de gravar no repositório.
class PreviaImportacaoDespesas {
  final Map<AbaDespesas, LeituraDespesas> leituras;
  final List<ResumoAbaImportacao> resumos;
  final List<String> abasMantidas;

  const PreviaImportacaoDespesas({
    required this.leituras,
    required this.resumos,
    required this.abasMantidas,
  });
}

/// Resultado da importação confirmada.
class ResultadoImportacaoDespesas {
  final int contas;
  final int contasDoMes;
  final int pagamentos;
  final int problemas;

  const ResultadoImportacaoDespesas({
    required this.contas,
    required this.contasDoMes,
    required this.pagamentos,
    required this.problemas,
  });
}

/// Lê uma data (`dd/mm/aaaa`, `aaaa-mm-dd` ou `dd/mm` sem ano).
///
/// Quando vier sem ano (`dd/mm`) e [confirmarSemAno] for `false`, lança
/// [ValorForaDoComumException] pedindo confirmação para usar o ano de [hoje].
DateTime lerDataDespesa(
  String texto,
  DateTime hoje, {
  required String campo,
  bool confirmarSemAno = false,
}) {
  final limpo = texto.trim();
  if (limpo.isEmpty) {
    throw DadoInvalidoException(campo, 'preencha a data');
  }
  final semAno = RegExp(r'^(\d{1,2})/(\d{1,2})$').firstMatch(limpo);
  if (semAno != null) {
    final data = lerDataBr('$limpo/${hoje.year}');
    if (data == null) {
      throw DadoInvalidoException(
        campo,
        'data inválida (use dia/mês/ano, ex.: 05/10/${hoje.year})',
      );
    }
    if (!confirmarSemAno) {
      throw ValorForaDoComumException(
        campo,
        'Data sem ano: você quis dizer ${dataBr(data)}?',
      );
    }
    return data;
  }
  final data = lerDataBr(limpo);
  if (data == null) {
    throw DadoInvalidoException(
      campo,
      'data inválida (use dia/mês/ano, ex.: 05/10/${hoje.year})',
    );
  }
  return data;
}

/// Regras de negócio de despesas e cheques, com fila para evitar que dois
/// administradores ao mesmo tempo apaguem a mudança um do outro.
///
/// Toda operação de escrita roda uma por vez ([_umPorVez]): recarrega os dados
/// atuais do repositório, valida as regras, aplica a mudança e grava.
class DespesasService {
  final DespesasRepository _repo;
  final DateTime Function() _agora;

  Future<void> _fila = Future<void>.value();

  DespesasService(this._repo, {DateTime Function()? agora})
    : _agora = agora ?? DateTime.now;

  DateTime get _hoje {
    final a = _agora();
    return DateTime(a.year, a.month, a.day);
  }

  String get origem => _repo.origem;

  Future<DadosDespesas> carregar() => _repo.carregar();

  Future<T> _umPorVez<T>(Future<T> Function() acao) async {
    final anterior = _fila;
    final minhaVez = Completer<void>();
    final atual = minhaVez.future;
    _fila = atual;
    try {
      await anterior;
      return await acao();
    } finally {
      minhaVez.complete();
      if (identical(_fila, atual)) {
        _fila = Future<void>.value();
      }
    }
  }

  /// Cadastra uma nova conta no cadastro de despesas.
  Future<ContaDespesa> cadastrarConta({
    required String nome,
    required TipoConta tipo,
    String observacao = '',
  }) {
    return _umPorVez(() async {
      final limpo = nome.trim();
      if (limpo.isEmpty) {
        throw DadoInvalidoException('nome da conta', 'preencha o nome');
      }
      if (limpo.length > 80) {
        throw DadoInvalidoException('nome da conta', 'máximo de 80 letras');
      }
      final obs = observacao.trim();
      if (obs.length > 255) {
        throw DadoInvalidoException('observação', 'máximo de 255 letras');
      }
      final dados = await _repo.carregar();
      final existente = dados.conta(limpo);
      if (existente != null) {
        throw DadoInvalidoException(
          'nome da conta',
          'já existe a conta "${existente.nome}"',
        );
      }
      final nova = ContaDespesa(nome: limpo, tipo: tipo, observacao: obs);
      dados.contas.add(nova);
      await _repo.gravar(dados);
      return nova;
    });
  }

  /// Marca uma conta como em uso ou fora de uso.
  Future<ContaDespesa> alternarEmUsoConta({
    required String nome,
    required bool emUso,
  }) {
    return _umPorVez(() async {
      final dados = await _repo.carregar();
      final idx = dados.contas.indexWhere(
        (c) => normalizar(c.nome) == normalizar(nome),
      );
      if (idx == -1) {
        throw DadoInvalidoException('conta', 'não achei a conta "$nome"');
      }
      final atualizada = dados.contas[idx].copiar(emUso: emUso);
      dados.contas[idx] = atualizada;
      await _repo.gravar(dados);
      return atualizada;
    });
  }

  /// Lança uma conta do mês. Se já existir no mesmo mês e [confirmado] for
  /// `false`, pede confirmação para somar ao valor atual.
  Future<({ContaDoMes conta, bool somou})> lancarContaDoMes({
    required String conta,
    required Competencia mes,
    required double valor,
    DateTime? vencimento,
    String observacao = '',
    bool confirmado = false,
  }) {
    return _umPorVez(() async {
      final obs = observacao.trim();
      if (obs.length > 255) {
        throw DadoInvalidoException('observação', 'máximo de 255 letras');
      }
      if (!valor.isFinite || valor < 0) {
        throw DadoInvalidoException('valor da conta', 'não pode ser negativo');
      }
      final dados = await _repo.carregar();
      final cad = dados.conta(conta);
      if (cad == null) {
        throw DadoInvalidoException(
          'conta',
          'conta "$conta" não está no cadastro',
        );
      }
      final existente = dados.contaDoMes(cad.nome, mes);
      if (existente != null) {
        if (valor <= 0) {
          throw DadoInvalidoException(
            'valor a somar',
            'deve ser maior que zero',
          );
        }
        if (!confirmado) {
          throw ValorForaDoComumException(
            'conta já lançada',
            '${existente.chave} já está lançada com ${reais(existente.valor)}. '
                'Se quer somar ${reais(valor)} a ela (ficando '
                '${reais(centavos(existente.valor + valor))}), confirme abaixo',
          );
        }
        final idx = dados.contasDoMes.indexOf(existente);
        final atualizada = existente.copiar(
          valor: centavos(existente.valor + valor),
          vencimento: vencimento ?? existente.vencimento,
          observacao: obs.isEmpty ? existente.observacao : obs,
        );
        dados.contasDoMes[idx] = atualizada;
        await _repo.gravar(dados);
        return (conta: atualizada, somou: true);
      }
      final nova = ContaDoMes(
        conta: cad.nome,
        mes: mes,
        valor: centavos(valor),
        vencimento: vencimento,
        observacao: obs,
      );
      dados.contasDoMes.add(nova);
      await _repo.gravar(dados);
      return (conta: nova, somou: false);
    });
  }

  /// Lança um pagamento ou cheque.
  ///
  /// Avisos que exigem [confirmado] = `true`:
  /// - número de cheque já existente;
  /// - conta do mês ainda não criada (ao confirmar, cria com esse valor e
  ///   vencimento = [data]);
  /// - soma dos pagamentos maior que o valor da conta do mês (ao confirmar,
  ///   aumenta o valor da conta para o total pago).
  Future<({Pagamento pagamento, List<String> ajustes})> lancarPagamento({
    required String conta,
    required Competencia mesDaConta,
    required FormaPagamento forma,
    required double valor,
    required DateTime data,
    String numeroCheque = '',
    String quemRecebeu = '',
    String observacao = '',
    bool confirmado = false,
  }) {
    return _umPorVez(() async {
      if (!valor.isFinite || valor <= 0) {
        throw DadoInvalidoException('valor pago', 'deve ser maior que zero');
      }
      final isCheque = forma == FormaPagamento.cheque;
      final numero = isCheque ? numeroCheque.trim() : '';
      final quem = isCheque ? quemRecebeu.trim() : '';
      final obs = observacao.trim();
      if (isCheque && numero.isEmpty) {
        throw DadoInvalidoException('nº do cheque', 'cheque precisa do número');
      }
      if (numero.length > 20) {
        throw DadoInvalidoException('nº do cheque', 'máximo de 20 caracteres');
      }
      if (quem.length > 120) {
        throw DadoInvalidoException('quem recebeu', 'máximo de 120 letras');
      }
      if (obs.length > 255) {
        throw DadoInvalidoException('observação', 'máximo de 255 letras');
      }

      final dados = await _repo.carregar();
      final cad = dados.conta(conta);
      if (cad == null) {
        throw DadoInvalidoException(
          'conta',
          'conta "$conta" não está no cadastro',
        );
      }

      final avisos = <String>[];
      final ajustes = <String>[];
      if (isCheque) {
        final repetidos = dados.pagamentos
            .where(
              (p) =>
                  p.eCheque &&
                  p.numeroCheque.trim().isNotEmpty &&
                  numeroDoChequeSemZeros(p.numeroCheque) ==
                      numeroDoChequeSemZeros(numero),
            )
            .toList();
        if (repetidos.isNotEmpty) {
          avisos.add(
            'Já existe ${repetidos.length} cheque(s) com o nº $numero '
            '(${repetidos.map((p) => '${p.chave} ${reais(p.valor)}').join('; ')}).',
          );
        }
      }

      final contaDoMes = dados.contaDoMes(cad.nome, mesDaConta);
      if (contaDoMes == null) {
        avisos.add(
          'Ainda não há "${chaveDaConta(cad.nome, mesDaConta)}" em Contas do mês; '
          'ao confirmar, ela será criada com ${reais(valor)} e vencimento '
          '${dataBr(data)}.',
        );
        if (confirmado) {
          dados.contasDoMes.add(
            ContaDoMes(
              conta: cad.nome,
              mes: mesDaConta,
              valor: centavos(valor),
              vencimento: data,
            ),
          );
          ajustes.add('criou ${chaveDaConta(cad.nome, mesDaConta)}');
        }
      } else {
        final pago = centavos(
          situacaoDaConta(dados, contaDoMes, _hoje).pago + valor,
        );
        if (pago - contaDoMes.valor > 0.005) {
          avisos.add(
            'Com este pagamento, ${contaDoMes.chave} fica com ${reais(pago)} '
            'pagos, mais que o valor da conta (${reais(contaDoMes.valor)}). '
            'Ao confirmar, o valor da conta será aumentado para ${reais(pago)}.',
          );
          if (confirmado) {
            final idx = dados.contasDoMes.indexOf(contaDoMes);
            dados.contasDoMes[idx] = contaDoMes.copiar(valor: pago);
            ajustes.add('aumentou ${contaDoMes.chave} para ${reais(pago)}');
          }
        }
      }

      if (avisos.isNotEmpty && !confirmado) {
        throw ValorForaDoComumException('pagamento', avisos.join(' '));
      }

      final novo = Pagamento(
        conta: cad.nome,
        mesDaConta: mesDaConta,
        forma: forma,
        valor: centavos(valor),
        data: data,
        numeroCheque: numero,
        quemRecebeu: quem,
        observacao: obs,
      );
      dados.pagamentos.add(novo);
      await _repo.gravar(dados);
      return (pagamento: novo, ajustes: ajustes);
    });
  }

  /// Dá baixa num cheque pelo dia em que caiu no banco.
  ///
  /// Avisos que exigem [confirmado] = `true`:
  /// - cheque já tem data de desconto;
  /// - [valorExtrato] informado difere em mais de meio centavo do cheque;
  /// - [diaDesconto] é anterior à data de entrega do cheque.
  Future<Pagamento> darBaixaCheque({
    required String assinaturaCheque,
    required DateTime diaDesconto,
    double? valorExtrato,
    bool confirmado = false,
  }) {
    return _umPorVez(() async {
      if (valorExtrato != null &&
          (!valorExtrato.isFinite || valorExtrato <= 0)) {
        throw DadoInvalidoException(
          'valor no extrato',
          'deve ser maior que zero',
        );
      }
      final dados = await _repo.carregar();
      final idx = dados.pagamentos.indexWhere(
        (p) => p.eCheque && assinaturaDoCheque(p) == assinaturaCheque,
      );
      if (idx == -1) {
        throw DadoInvalidoException(
          'cheque',
          'não achei esse cheque (talvez outro usuário já tenha alterado)',
        );
      }
      final cheque = dados.pagamentos[idx];
      final avisos = <String>[];
      if (cheque.dataDesconto != null) {
        avisos.add(
          'Esse cheque já tem desconto em ${dataBr(cheque.dataDesconto!)}. '
          'Ao confirmar, a data será trocada para ${dataBr(diaDesconto)}.',
        );
      }
      if (valorExtrato != null && (valorExtrato - cheque.valor).abs() > 0.005) {
        avisos.add(
          'O extrato (${reais(valorExtrato)}) não bate com o cheque '
          '(${reais(cheque.valor)}). Pode ser outro cheque.',
        );
      }
      if (cheque.data != null && diasEntre(cheque.data!, diaDesconto) < 0) {
        avisos.add(
          'O dia do desconto (${dataBr(diaDesconto)}) é antes da entrega '
          '(${dataBr(cheque.data!)}).',
        );
      }
      if (avisos.isNotEmpty && !confirmado) {
        throw ValorForaDoComumException('baixa de cheque', avisos.join(' '));
      }
      final atualizado = cheque.descontadoEm(diaDesconto);
      dados.pagamentos[idx] = atualizado;
      await _repo.gravar(dados);
      return atualizado;
    });
  }

  /// Lê os CSVs enviados e calcula o que vai mudar antes de gravar.
  Future<PreviaImportacaoDespesas> prepararImportacaoCsv(
    List<({String nome, String conteudo})> arquivos,
  ) async {
    if (arquivos.isEmpty) {
      throw DadoInvalidoException(
        'arquivo CSV',
        'escolha pelo menos um arquivo .csv',
      );
    }
    final lidas = <AbaDespesas, LeituraDespesas>{};
    for (final arq in arquivos) {
      if (arq.conteudo.trim().isEmpty) {
        throw DadoInvalidoException(
          'arquivo CSV',
          'o arquivo "${arq.nome}" está vazio',
        );
      }
      final leitura = lerAbaDespesas(arq.conteudo);
      lidas[leitura.aba] = leitura;
    }

    final atuais = await _repo.carregar();
    final resumos = <ResumoAbaImportacao>[];
    for (final l in lidas.values) {
      final dif = _contarDiferencas(atuais, l);
      resumos.add(
        ResumoAbaImportacao(
          aba: l.aba,
          atuais: dif.atuais,
          naPlanilha: l.linhas,
          novos: dif.novos,
          alterados: dif.alterados,
          avisos: l.avisos,
        ),
      );
    }
    final mantidas = [
      for (final aba in AbaDespesas.values)
        if (!lidas.containsKey(aba)) aba.titulo,
    ];
    return PreviaImportacaoDespesas(
      leituras: lidas,
      resumos: resumos,
      abasMantidas: mantidas,
    );
  }

  /// Aplica uma prévia de importação CSV previamente conferida.
  Future<ResultadoImportacaoDespesas> confirmarImportacaoCsv(
    PreviaImportacaoDespesas previa,
  ) {
    return _umPorVez(() async {
      final atuais = await _repo.carregar();
      final novo = DadosDespesas(
        contas:
            previa.leituras[AbaDespesas.cadastro]?.contas.toList() ??
            atuais.contas,
        contasDoMes:
            previa.leituras[AbaDespesas.contasDoMes]?.contasDoMes.toList() ??
            atuais.contasDoMes,
        pagamentos:
            previa.leituras[AbaDespesas.pagamentos]?.pagamentos.toList() ??
            atuais.pagamentos,
      );
      await _repo.gravar(novo);
      final problemas = conferirDespesas(novo, _hoje).length;
      return ResultadoImportacaoDespesas(
        contas: novo.contas.length,
        contasDoMes: novo.contasDoMes.length,
        pagamentos: novo.pagamentos.length,
        problemas: problemas,
      );
    });
  }

  static ({int atuais, int novos, int alterados}) _contarDiferencas(
    DadosDespesas atuais,
    LeituraDespesas leitura,
  ) {
    switch (leitura.aba) {
      case AbaDespesas.cadastro:
        final mapa = {for (final c in atuais.contas) normalizar(c.nome): c};
        var novos = 0;
        var alterados = 0;
        for (final c in leitura.contas) {
          final ant = mapa[normalizar(c.nome)];
          if (ant == null) {
            novos++;
          } else if (ant.tipo != c.tipo ||
              ant.emUso != c.emUso ||
              ant.observacao != c.observacao) {
            alterados++;
          }
        }
        return (
          atuais: atuais.contas.length,
          novos: novos,
          alterados: alterados,
        );
      case AbaDespesas.contasDoMes:
        final mapa = {
          for (final m in atuais.contasDoMes)
            '${normalizar(m.conta)}|${m.mes.iso}': m,
        };
        var novos = 0;
        var alterados = 0;
        for (final m in leitura.contasDoMes) {
          final ant = mapa['${normalizar(m.conta)}|${m.mes.iso}'];
          if (ant == null) {
            novos++;
          } else if ((ant.valor - m.valor).abs() > 0.005 ||
              ant.vencimento != m.vencimento ||
              ant.observacao != m.observacao) {
            alterados++;
          }
        }
        return (
          atuais: atuais.contasDoMes.length,
          novos: novos,
          alterados: alterados,
        );
      case AbaDespesas.pagamentos:
        String chavePag(Pagamento p) =>
            '${normalizar(p.conta)}|${p.mesDaConta.iso}|${p.forma.texto}|'
            '${(p.valor * 100).round()}|${p.data == null ? '' : dataIso(p.data!)}|'
            '${p.numeroCheque.trim()}';
        final mapa = {for (final p in atuais.pagamentos) chavePag(p): p};
        var novos = 0;
        var alterados = 0;
        for (final p in leitura.pagamentos) {
          final ant = mapa[chavePag(p)];
          if (ant == null) {
            novos++;
          } else if (ant.quemRecebeu != p.quemRecebeu ||
              ant.dataDesconto != p.dataDesconto ||
              ant.observacao != p.observacao) {
            alterados++;
          }
        }
        return (
          atuais: atuais.pagamentos.length,
          novos: novos,
          alterados: alterados,
        );
    }
  }
}
