import 'dart:io';

import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/cli/leitura.dart';
import 'package:caderno_fazenda/despesas/recibos.dart' show NovoRecibo;
import 'package:caderno_fazenda/equipe/atestado.dart';
import 'package:caderno_fazenda/equipe/pessoa_equipe.dart';
import 'package:caderno_fazenda/equipe/presenca.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart' show Competencia;
import 'package:caderno_fazenda/folha/salarios.dart';
import 'package:caderno_fazenda/logs/registro_seguranca.dart';
import 'package:caderno_fazenda/notas/numeros_br.dart' show dataIso;
import 'package:caderno_fazenda/painel_web/acoes/acoes_folha.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_pessoas.dart';
import 'package:caderno_fazenda/painel_web/acoes/acoes_servicos.dart'
    show lerDataIsoOpcional;
import 'package:caderno_fazenda/painel_web/acoes/campos_do_formulario.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_multipart.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';

/// O que o perfil de uma pessoa grava: os dias que ela foi e os que faltou, os
/// atestados e o salário.
///
/// Falta, atestado e salário são dados da pessoa: o recado da tela não diz de
/// quem são nem quanto é, porque vai no endereço da página.
class AcoesPerfil {
  final Repositorios _repos;
  final AcoesFolha _folha;
  final DateTime Function() _agora;

  const AcoesPerfil(this._repos, this._folha, {required this._agora});

  DateTime get _hoje {
    final agora = _agora();
    return DateTime(agora.year, agora.month, agora.day);
  }

  static String _por(QuemMandou quem) =>
      quem.admin?.nome ?? 'painel do escritório';

  /// O perfil de onde o formulário saiu.
  static Map<String, String> lugarDe(
    Map<String, List<String>> form, {
    String? parte,
  }) => {
    'ver': 'perfil',
    'pessoa_id': ?form.texto('pessoa_id'),
    'mes': ?form.texto('mes'),
    'parte': ?parte,
  };

  // ------------------------------------------------------ quem foi e faltou

  /// Guarda o dia inteiro da equipe. Só mexe em quem mudou em relação ao que a
  /// tela mostrava (`antes`): outra pessoa pode estar marcando ao mesmo tempo.
  Future<DepoisDaPessoa> marcarODia(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final dia = form.data('dia', 'o dia');
    _conferirDia(dia);
    final antes = {
      for (final marca in (form.texto('antes') ?? '').split(','))
        if (marca.split(':') case [final id, final situacao]) id: situacao,
    };
    final conhecidas = {
      for (final p in await _repos.pessoas.listar()) '${p.id}',
    };
    final marcas = <DiaDeAlguem, Presenca?>{};
    for (final MapEntry(key: campo, :value) in form.entries) {
      final id = campo.startsWith('p_') ? campo.substring(2) : '';
      final marca = value.first.trim();
      if (conhecidas.contains(id) && marca != (antes[id] ?? '')) {
        marcas[(pessoaId: int.parse(id), dia: dia)] = marca.isEmpty
            ? null
            : Presenca.deCodigo(marca);
      }
    }
    await _repos.presencas.marcar(marcas, por: _por(quem), em: _agora());
    return (
      ok: marcas.isEmpty
          ? 'Nada mudou em ${formatarData(dia)}.'
          : 'Dia ${formatarData(dia)} salvo.',
      lugar: {'ver': 'dias', 'dia': dataIso(dia)},
    );
  }

  /// Marca, no calendário de uma pessoa, os dias escolhidos.
  Future<DepoisDaPessoa> marcarDias(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final pessoa = await _pessoa(form);
    final dias = {
      for (final dia in form['dias'] ?? const <String>[])
        ?lerDataIsoOpcional(dia),
    };
    if (dias.isEmpty) {
      throw const FormatException('Toque nos dias do calendário primeiro.');
    }
    dias.forEach(_conferirDia);
    final presenca = switch (form.texto('fazer')) {
      'tirar' => null,
      final codigo => Presenca.deCodigo(codigo ?? ''),
    };
    await _repos.presencas.marcar(
      {for (final dia in dias) (pessoaId: pessoa.id!, dia: dia): presenca},
      por: _por(quem),
      em: _agora(),
    );
    return (
      ok: '${dias.length} ${plural(dias.length, 'dia salvo', 'dias salvos')}.',
      lugar: lugarDe(form),
    );
  }

  void _conferirDia(DateTime dia) {
    if (dia.isAfter(_hoje)) {
      throw FormatException(
        'O dia ${formatarData(dia)} ainda não chegou. Marque só até hoje.',
      );
    }
    _conferirAno(dia);
  }

  void _conferirAno(DateTime dia) {
    final longe = dia.difference(_hoje).inDays;
    if (longe > 60 || longe < -3660) {
      throw FormatException('Confira o ano: ${formatarData(dia)}.');
    }
  }

  // ------------------------------------------------------------- atestados

  /// Lê o formulário do atestado, com a foto ou o PDF do papel.
  Future<FormularioEnviado> lerAtestado(HttpRequest req) => lerMultipart(
    req,
    limite: 12 * 1024 * 1024,
    grandeDemais:
        'Nada foi salvo: o papel do atestado é grande demais (o máximo são '
        '10 MB).',
  );

  Future<DepoisDaPessoa> guardarAtestado(
    FormularioEnviado envio,
    QuemMandou quem,
  ) async {
    final form = envio.campos;
    final pessoa = await _pessoa(form);
    final de = form.data('de', 'o primeiro dia do atestado');
    _conferirAno(de);
    final ate = form.dataSeTiver('ate', 'o último dia do atestado') ?? de;
    final papel = _papel(envio.arquivos);
    final atestado = Atestado(
      pessoaId: pessoa.id!,
      de: de,
      ate: ate,
      observacao: form.texto('observacao'),
      papel: papel?.formato,
      por: _por(quem),
      em: _agora(),
    );
    final iguais = await _repos.atestados.listar(
      pessoaId: pessoa.id,
      de: de,
      ate: ate,
    );
    if (iguais.any((a) => a.de == de && a.ate == ate)) {
      throw const FormatException(
        'Já há um atestado com esses mesmos dias. Para trocar, tire o que está '
        'na lista e guarde o novo.',
      );
    }
    await _repos.atestados.guardar(atestado, conteudo: papel?.conteudo);
    return (
      ok: 'Atestado guardado.',
      lugar: {...lugarDe(form), 'mes': Competencia.de(de).iso},
    );
  }

  /// O nome do arquivo não é guardado nem repetido no recado: costuma ter o
  /// nome da pessoa ou a doença.
  static NovoRecibo? _papel(List<ArquivoEnviado> arquivos) {
    final enviado = arquivos.where((a) => a.campo == 'papel').firstOrNull;
    if (enviado == null) {
      return null;
    }
    final extensao = RegExp(r'\.\w{1,5}$').firstMatch(enviado.nome)?[0] ?? '';
    return NovoRecibo(
      'atestado$extensao',
      enviado.bytes,
      campo: 'papel do atestado',
    );
  }

  Future<DepoisDaPessoa> tirarAtestado(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final id = form.id('atestado_id', 'o atestado');
    final atestado = await _repos.atestados.buscarPorId(id);
    if (atestado == null) {
      throw const FormatException('Este atestado já foi tirado.');
    }
    await _repos.atestados.remover(atestado, por: _por(quem));
    return (ok: 'Atestado tirado.', lugar: lugarDe(form));
  }

  // --------------------------------------------------------------- salário

  /// Grava o salário de um fixo. Quem chama já conferiu que é o dono, com a
  /// folha aberta.
  Future<DepoisDaPessoa> salvarSalario(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final pessoa = await _pessoa(form);
    if (pessoa.vinculo != VinculoPessoa.fixo) {
      throw const FormatException('O salário por mês é só de quem é fixo.');
    }
    final salario = Salario(
      pessoaId: pessoa.id!,
      nome: pessoa.nome,
      desde: _desde(form),
      bruto: _dinheiro(form, 'bruto', 'salário bruto'),
      liquido: _dinheiro(form, 'liquido', 'salário líquido'),
      ganhoPorDia: pessoa.soClt
          ? null
          : _dinheiro(form, 'por_dia', 'ganho por dia'),
      por: _por(quem),
      em: _agora(),
    );
    final (bruto, liquido) = (salario.bruto, salario.liquido);
    if (bruto == null && liquido == null && salario.ganhoPorDia == null) {
      throw const FormatException('Preencha pelo menos um dos valores.');
    }
    if (bruto != null && liquido != null && liquido > bruto) {
      throw DadoInvalidoException(
        'salário líquido',
        'não pode ser maior que o bruto',
      );
    }
    await _naFolha((salarios) => salarios.salvar(salario));
    _registrarNoLog('salario_salvo', pessoa, quem);
    return (ok: 'Salário salvo.', lugar: lugarDe(form, parte: 'salario'));
  }

  Future<DepoisDaPessoa> tirarSalario(
    Map<String, List<String>> form,
    QuemMandou quem,
  ) async {
    final pessoa = await _pessoa(form);
    await _naFolha((salarios) => salarios.remover(pessoa.id!, _desde(form)));
    _registrarNoLog('salario_tirado', pessoa, quem);
    return (ok: 'Salário tirado.', lugar: lugarDe(form, parte: 'salario'));
  }

  Competencia _desde(Map<String, List<String>> form) {
    final desde = Competencia.ler(form.texto('desde') ?? '');
    if (desde == null) {
      throw const FormatException(
        'Escolha a partir de que mês o salário vale.',
      );
    }
    _conferirAno(DateTime(desde.ano, desde.mes));
    return desde;
  }

  /// O erro não repete o que foi escrito: ele vai no endereço da página.
  static double? _dinheiro(
    Map<String, List<String>> form,
    String campo,
    String nome,
  ) {
    final escrito = form.texto(campo);
    return escrito == null
        ? null
        : lerNumero(escrito.replaceFirst(RegExp(r'^R\$\s*'), '')) ??
              (throw DadoInvalidoException(
                nome,
                'escreva só o número, como 1.850,00',
              ));
  }

  Future<void> _naFolha(
    Future<void> Function(SalariosRepository salarios) gravar,
  ) async {
    try {
      await gravar(_folha.repo!.salarios);
    } on PersistenciaException catch (erro) {
      if (!faltaATabelaDosSalarios(erro)) {
        rethrow;
      }
      throw const FormatException(faltaAtualizarAFolha);
    }
  }

  /// Só o número da pessoa vai para o log de segurança.
  void _registrarNoLog(String evento, PessoaEquipe pessoa, QuemMandou quem) =>
      RegistroSeguranca.registrar(
        evento,
        quando: _agora(),
        motivo: 'pessoa:${pessoa.id}',
        usuarioId: quem.admin?.id,
        usuario: quem.admin?.nome,
        papel: PapelUsuario.administrador.codigo,
        ip: quem.origem,
      );

  Future<PessoaEquipe> _pessoa(Map<String, List<String>> form) async =>
      await _repos.pessoas.buscarPorId(form.id('pessoa_id', 'uma pessoa')) ??
      (throw const FormatException('Escolha uma pessoa da lista.'));
}

/// O banco da folha ainda está sem o lugar dos salários.
const faltaAtualizarAFolha =
    'O banco da folha ainda não tem o lugar dos salários. Quem cuida do '
    'sistema precisa rodar o arquivo banco/folha.sql de novo.';
