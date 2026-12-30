import 'dart:math';

import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/exceptions/dado_invalido_exception.dart';
import 'package:caderno_fazenda/exceptions/registro_nao_encontrado_exception.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';
import 'package:caderno_fazenda/repositories/mysql/conexao_mysql.dart';
import 'package:mysql_client_plus/exception.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

/// Usuários e lançamentos do celular no MySQL (script
/// `banco/lancamentos_campo.sql`).
class CampoRepositoryMysql implements CampoRepository {
  final ConexaoMysql _banco;

  CampoRepositoryMysql(this._banco);

  @override
  String get origem => 'MySQL (tabela lancamento_campo)';

  @override
  Future<UsuarioCampo> salvarUsuario(UsuarioCampo usuario) {
    return _banco.usar('salvar usuário do celular', (conexao) async {
      try {
        await gravarLinha(
          conexao,
          usuario,
          tabela: 'usuario_campo',
          colunaId: 'id_usuario_campo',
          nomeEntidade: 'usuário',
          valores: {
            'nome': usuario.nome,
            'papel': usuario.papel.codigo,
            'segredo_hash': usuario.segredoHash,
            'ativo': usuario.ativo ? 1 : 0,
            'tentativas_erradas': usuario.tentativasErradas,
            'bloqueado_ate': _dataHora(usuario.bloqueadoAte),
            'bloqueios': usuario.bloqueios,
            'versao_sessao': usuario.versaoSessao,
          },
        );
      } on MySQLServerException catch (erro) {
        if (erro.errorCode != 1062) {
          rethrow;
        }
        // Para o banco, "2º" e "2o" ou "ß" e "ss" são o mesmo nome.
        final r = await conexao.execute(
          'SELECT nome FROM usuario_campo WHERE nome = :nome',
          {'nome': usuario.nome},
        );
        throw DadoInvalidoException(
          'nome do usuário',
          'já existe "${r.rows.first.colAt(0)}"',
        );
      }
      return usuario;
    });
  }

  @override
  Future<UsuarioCampo?> buscarUsuario(int id) {
    return _banco.usar('buscar usuário do celular', (conexao) async {
      final r = await conexao.execute(
        'SELECT * FROM usuario_campo WHERE id_usuario_campo = :id',
        {'id': id},
      );
      return r.rows.isEmpty ? null : _paraUsuario(r.rows.first.assoc());
    });
  }

  @override
  Future<List<UsuarioCampo>> listarUsuarios() {
    return _banco.usar('listar usuários do celular', (conexao) async {
      final r = await conexao.execute(
        'SELECT * FROM usuario_campo ORDER BY nome',
      );
      return [for (final l in r.rows) _paraUsuario(l.assoc())];
    });
  }

  @override
  Future<LancamentoCampo> inserirLancamento(LancamentoCampo lancamento) {
    return _banco.usar('gravar lançamento do celular', (conexao) async {
      final existente = await _idPorCodigo(conexao, lancamento.codigo);
      if (existente != null) {
        return (await _carregar(conexao, existente))!;
      }
      return conexao.transactional((t) async {
        final id = await inserirLinha(t, 'lancamento_campo', {
          'codigo': lancamento.codigo,
          'id_usuario_campo': lancamento.usuarioId,
          'data_aplicacao': dataSql(lancamento.data),
          'id_area': lancamento.areaId,
          'area_outro': lancamento.areaOutro,
          'id_operacao': lancamento.operacaoId,
          'operacao_outro': lancamento.operacaoOutro,
          'id_aplicador': lancamento.aplicadorId,
          'aplicador_outro': lancamento.aplicadorOutro,
          'talhao_outro': lancamento.talhaoOutro,
          'trabalhador_outro': lancamento.trabalhadorOutro,
          'unidade_producao': lancamento.unidadeProducaoOutro,
          'tanques': lancamento.tanques,
          'horas_ate_chuva': lancamento.horasAteChuva,
          'observacao': lancamento.observacao,
          'enviado_em': _dataHora(lancamento.enviadoEm),
          'situacao': lancamento.situacao.codigo,
        });
        for (final talhao in lancamento.talhaoIds) {
          await t.execute(
            'INSERT INTO lancamento_campo_talhao '
            '(id_lancamento_campo, id_talhao) VALUES (:l, :t)',
            {'l': id, 't': talhao},
          );
        }
        for (final aplicador in lancamento.aplicadorIds) {
          await t.execute(
            'INSERT INTO lancamento_campo_aplicador '
            '(id_lancamento_campo, id_aplicador) VALUES (:l, :a)',
            {'l': id, 'a': aplicador},
          );
        }
        for (final pessoa in lancamento.trabalhadorIds) {
          await t.execute(
            'INSERT INTO lancamento_campo_trabalhador '
            '(id_lancamento_campo, id_usuario_campo) VALUES (:l, :u)',
            {'l': id, 'u': pessoa},
          );
        }
        for (final p in lancamento.pessoas) {
          await inserirLinha(t, 'lancamento_campo_pessoa', {
            'id_lancamento_campo': id,
            'id_pessoa_equipe': p.pessoaId,
            'pessoa_outro': p.nomeOutro,
            'quantidade': p.quantidade == null
                ? null
                : arredondar(p.quantidade!, 2),
            'peso_kg': p.pesoKg == null ? null : arredondar(p.pesoKg!, 2),
          });
        }
        for (final item in lancamento.itens) {
          await inserirLinha(t, 'lancamento_campo_item', {
            'id_lancamento_campo': id,
            'id_insumo': item.insumoId,
            'produto_outro': item.produtoOutro,
            'quantidade': item.quantidade,
            'unidade': item.unidade,
          });
        }
        try {
          for (final codigoFoto in lancamento.codigosFotos) {
            await t.execute(
              'INSERT INTO lancamento_campo_foto '
              '(id_lancamento_campo, codigo) VALUES (:l, :c)',
              {'l': id, 'c': codigoFoto},
            );
          }
        } on MySQLServerException catch (erro) {
          if (erro.errorCode == 1062) {
            throw DadoInvalidoException(
              'fotos',
              'já existe uma foto com esse código',
            );
          }
          if (const {1216, 1217, 1452}.contains(erro.errorCode)) {
            throw DadoInvalidoException(
              'fotos',
              'não foi possível ligar a foto ao lançamento',
            );
          }
          rethrow;
        }
        lancamento.definirId(id);
        return lancamento;
      });
    });
  }

  @override
  Future<LancamentoCampo?> buscarLancamento(int id) {
    return _banco.usar('buscar lançamento do celular', (conexao) {
      return _carregar(conexao, id);
    });
  }

  @override
  Future<List<LancamentoCampo>> listarLancamentos({
    SituacaoLancamento? situacao,
    int? usuarioId,
    int limite = 200,
    int pular = 0,
    bool maisAntigosPrimeiro = false,
  }) {
    return _banco.usar('listar lançamentos do celular', (conexao) async {
      final filtros = <String>[
        if (situacao != null) 'situacao = :situacao',
        if (usuarioId != null) 'id_usuario_campo = :usuario',
      ];
      final where = filtros.isEmpty ? '' : 'WHERE ${filtros.join(' AND ')}';
      final r = await conexao.execute(
        'SELECT * FROM lancamento_campo $where '
        'ORDER BY id_lancamento_campo ${maisAntigosPrimeiro ? 'ASC' : 'DESC'} '
        'LIMIT ${limite.clamp(1, 1000)} OFFSET ${max(pular, 0)}',
        {'situacao': ?situacao?.codigo, 'usuario': ?usuarioId},
      );
      if (r.rows.isEmpty) {
        return <LancamentoCampo>[];
      }
      final cabecalhos = [for (final linha in r.rows) linha.assoc()];
      return _carregarEmLote(conexao, cabecalhos);
    });
  }

  @override
  Future<ContagemLancamentos> contarPorSituacao() {
    return _banco.usar('contar lançamentos do celular', (conexao) async {
      final r = await conexao.execute(
        'SELECT situacao, COUNT(*) AS quantos '
        'FROM lancamento_campo GROUP BY situacao',
      );
      final contagem = {
        for (final linha in r.rows)
          linha.colByName('situacao').toString(): inteiro(
            linha.colByName('quantos'),
          ),
      };
      int de(SituacaoLancamento situacao) => contagem[situacao.codigo] ?? 0;
      return (
        pendentes: de(SituacaoLancamento.pendente),
        aprovados: de(SituacaoLancamento.aprovado),
        recusados: de(SituacaoLancamento.recusado),
      );
    });
  }

  @override
  Future<bool> reservarDecisao(
    int id,
    SituacaoLancamento nova, {
    required int decididoPor,
    required DateTime decididoEm,
    String? motivoRecusa,
  }) {
    return _banco.usar('reservar decisão do lançamento', (conexao) async {
      final r = await conexao.execute(
        'UPDATE lancamento_campo SET situacao = :situacao, '
        'decidido_por = :por, decidido_em = :em, motivo_recusa = :motivo '
        "WHERE id_lancamento_campo = :id AND situacao = 'pendente'",
        {
          'situacao': nova.codigo,
          'por': decididoPor,
          'em': _dataHora(decididoEm),
          'motivo': motivoRecusa,
          'id': id,
        },
      );
      return r.affectedRows.toInt() == 1;
    });
  }

  @override
  Future<void> voltarParaPendente(int id) {
    return _banco.usar('desfazer reserva do lançamento', (conexao) async {
      await conexao.execute(
        "UPDATE lancamento_campo SET situacao = 'pendente', "
        'decidido_por = NULL, decidido_em = NULL, motivo_recusa = NULL, '
        'id_aplicacao = NULL WHERE id_lancamento_campo = :id',
        {'id': id},
      );
    });
  }

  @override
  Future<void> salvarDecisao(LancamentoCampo lancamento) {
    return _banco.usar('gravar decisão do lançamento', (conexao) async {
      final id = lancamento.id;
      if (id == null) {
        throw RegistroNaoEncontradoException('lançamento', 0);
      }
      await atualizarLinha(
        conexao,
        'lancamento_campo',
        'id_lancamento_campo',
        id,
        {
          'situacao': lancamento.situacao.codigo,
          'motivo_recusa': lancamento.motivoRecusa,
          'decidido_por': lancamento.decididoPor,
          'decidido_em': _dataHora(lancamento.decididoEm),
          'id_aplicacao': lancamento.aplicacaoId,
        },
        entidade: 'lançamento',
      );
    });
  }

  Future<int?> _idPorCodigo(MySQLConnection conexao, String codigo) async {
    final r = await conexao.execute(
      'SELECT id_lancamento_campo FROM lancamento_campo WHERE codigo = :c',
      {'c': codigo},
    );
    return r.rows.isEmpty
        ? null
        : inteiro(r.rows.first.colByName('id_lancamento_campo'));
  }

  Future<LancamentoCampo?> _carregar(MySQLConnection conexao, int id) async {
    final r = await conexao.execute(
      'SELECT * FROM lancamento_campo WHERE id_lancamento_campo = :id',
      {'id': id},
    );
    if (r.rows.isEmpty) {
      return null;
    }
    final lista = await _carregarEmLote(conexao, [r.rows.first.assoc()]);
    return lista.firstOrNull;
  }

  /// Carrega as tabelas filhas de todos os [cabecalhos] em lote (uma query por
  /// tabela filha usando `WHERE id_lancamento_campo IN (...)`), evitando N+1.
  Future<List<LancamentoCampo>> _carregarEmLote(
    MySQLConnection conexao,
    List<Map<String, dynamic>> cabecalhos,
  ) async {
    if (cabecalhos.isEmpty) {
      return const [];
    }
    final ids = [for (final l in cabecalhos) inteiro(l['id_lancamento_campo'])];
    // IDs são inteiros recém-lidos do próprio banco: seguro montar o IN (...).
    final listaIn = ids.join(', ');

    final talhoesPorLanc = <int, List<int>>{};
    final talhoesRes = await conexao.execute(
      'SELECT id_lancamento_campo, id_talhao FROM lancamento_campo_talhao '
      'WHERE id_lancamento_campo IN ($listaIn) '
      'ORDER BY id_lancamento_campo, id_talhao',
    );
    for (final linha in talhoesRes.rows) {
      final lid = inteiro(linha.colByName('id_lancamento_campo'));
      talhoesPorLanc
          .putIfAbsent(lid, () => <int>[])
          .add(inteiro(linha.colByName('id_talhao')));
    }

    final aplicadoresPorLanc = <int, List<int>>{};
    final aplicadoresRes = await conexao.execute(
      'SELECT id_lancamento_campo, id_aplicador FROM lancamento_campo_aplicador '
      'WHERE id_lancamento_campo IN ($listaIn) '
      'ORDER BY id_lancamento_campo, id_aplicador',
    );
    for (final linha in aplicadoresRes.rows) {
      final lid = inteiro(linha.colByName('id_lancamento_campo'));
      aplicadoresPorLanc
          .putIfAbsent(lid, () => <int>[])
          .add(inteiro(linha.colByName('id_aplicador')));
    }

    final trabalhadoresPorLanc = <int, List<int>>{};
    final trabalhadoresRes = await conexao.execute(
      'SELECT id_lancamento_campo, id_usuario_campo '
      'FROM lancamento_campo_trabalhador '
      'WHERE id_lancamento_campo IN ($listaIn) '
      'ORDER BY id_lancamento_campo, id_usuario_campo',
    );
    for (final linha in trabalhadoresRes.rows) {
      final lid = inteiro(linha.colByName('id_lancamento_campo'));
      trabalhadoresPorLanc
          .putIfAbsent(lid, () => <int>[])
          .add(inteiro(linha.colByName('id_usuario_campo')));
    }

    final pessoasEquipePorLanc = <int, List<PessoaLancamento>>{};
    final pessoasEquipeRes = await conexao.execute(
      'SELECT id_lancamento_campo, id_pessoa_equipe, pessoa_outro, '
      'quantidade, peso_kg FROM lancamento_campo_pessoa '
      'WHERE id_lancamento_campo IN ($listaIn) '
      'ORDER BY id_lancamento_campo, id_lancamento_campo_pessoa',
    );
    for (final linha in pessoasEquipeRes.rows) {
      final mapa = linha.assoc();
      final lid = inteiro(mapa['id_lancamento_campo']);
      pessoasEquipePorLanc
          .putIfAbsent(lid, () => <PessoaLancamento>[])
          .add(
            PessoaLancamento(
              pessoaId: _inteiroOuNulo(mapa['id_pessoa_equipe']),
              nomeOutro: textoOuNulo(mapa['pessoa_outro']),
              quantidade: decimalOuNulo(mapa['quantidade']),
              pesoKg: decimalOuNulo(mapa['peso_kg']),
            ),
          );
    }

    final itensPorLanc = <int, List<ItemLancamento>>{};
    final itensRes = await conexao.execute(
      'SELECT * FROM lancamento_campo_item '
      'WHERE id_lancamento_campo IN ($listaIn) '
      'ORDER BY id_lancamento_campo, id_lancamento_campo_item',
    );
    for (final linha in itensRes.rows) {
      final mapa = linha.assoc();
      final lid = inteiro(mapa['id_lancamento_campo']);
      itensPorLanc
          .putIfAbsent(lid, () => <ItemLancamento>[])
          .add(_paraItem(mapa));
    }

    final fotosPorLanc = <int, List<String>>{};
    final fotosRes = await conexao.execute(
      'SELECT id_lancamento_campo, codigo FROM lancamento_campo_foto '
      'WHERE id_lancamento_campo IN ($listaIn) '
      'ORDER BY id_lancamento_campo, id_lancamento_campo_foto',
    );
    for (final linha in fotosRes.rows) {
      final lid = inteiro(linha.colByName('id_lancamento_campo'));
      fotosPorLanc
          .putIfAbsent(lid, () => <String>[])
          .add(linha.colByName('codigo').toString());
    }

    return [
      for (final l in cabecalhos)
        _montarLancamento(
          l,
          talhaoIds:
              talhoesPorLanc[inteiro(l['id_lancamento_campo'])] ?? const [],
          aplicadoresExtras:
              aplicadoresPorLanc[inteiro(l['id_lancamento_campo'])] ?? const [],
          trabalhadorIds:
              trabalhadoresPorLanc[inteiro(l['id_lancamento_campo'])] ??
              const [],
          pessoas:
              pessoasEquipePorLanc[inteiro(l['id_lancamento_campo'])] ??
              const [],
          itens: itensPorLanc[inteiro(l['id_lancamento_campo'])] ?? const [],
          codigosFotos:
              fotosPorLanc[inteiro(l['id_lancamento_campo'])] ?? const [],
        ),
    ];
  }

  LancamentoCampo _montarLancamento(
    Map<String, dynamic> l, {
    required List<int> talhaoIds,
    required List<int> aplicadoresExtras,
    required List<int> trabalhadorIds,
    required List<PessoaLancamento> pessoas,
    required List<ItemLancamento> itens,
    required List<String> codigosFotos,
  }) {
    final id = inteiro(l['id_lancamento_campo']);
    final aplicadorPrincipal = _inteiroOuNulo(l['id_aplicador']);
    final idsAplicadores = <int>[...aplicadoresExtras];
    if (aplicadorPrincipal != null &&
        !idsAplicadores.contains(aplicadorPrincipal)) {
      idsAplicadores.insert(0, aplicadorPrincipal);
    }
    return LancamentoCampo(
      id: id,
      codigo: l['codigo'].toString(),
      usuarioId: inteiro(l['id_usuario_campo']),
      data: DateTime.parse(l['data_aplicacao'].toString()),
      areaId: _inteiroOuNulo(l['id_area']),
      areaOutro: textoOuNulo(l['area_outro']),
      operacaoId: _inteiroOuNulo(l['id_operacao']),
      operacaoOutro: textoOuNulo(l['operacao_outro']),
      aplicadorIds: idsAplicadores,
      aplicadorOutro: textoOuNulo(l['aplicador_outro']),
      talhaoIds: talhaoIds,
      talhaoOutro: textoOuNulo(l['talhao_outro']),
      trabalhadorIds: trabalhadorIds,
      trabalhadorOutro: textoOuNulo(l['trabalhador_outro']),
      pessoas: pessoas,
      unidadeProducaoOutro: textoOuNulo(l['unidade_producao']),
      itens: itens,
      codigosFotos: codigosFotos,
      tanques: decimalOuNulo(l['tanques']),
      horasAteChuva: decimalOuNulo(l['horas_ate_chuva']),
      observacao: textoOuNulo(l['observacao']),
      enviadoEm: _parseDataHoraUtc(l['enviado_em'].toString()),
      situacao: SituacaoLancamento.deCodigo(l['situacao'].toString()),
      motivoRecusa: textoOuNulo(l['motivo_recusa']),
      decididoPor: _inteiroOuNulo(l['decidido_por']),
      decididoEm: _dataHoraOuNulo(l['decidido_em']),
      aplicacaoId: _inteiroOuNulo(l['id_aplicacao']),
    );
  }

  ItemLancamento _paraItem(Map<String, dynamic> linha) {
    return ItemLancamento(
      insumoId: _inteiroOuNulo(linha['id_insumo']),
      produtoOutro: textoOuNulo(linha['produto_outro']),
      quantidade: decimal(linha['quantidade']),
      unidade: linha['unidade'].toString(),
    );
  }

  UsuarioCampo _paraUsuario(Map<String, dynamic> l) {
    return UsuarioCampo(
      id: inteiro(l['id_usuario_campo']),
      nome: l['nome'].toString(),
      papel: PapelUsuario.deCodigo(l['papel'].toString()),
      segredoHash: l['segredo_hash'].toString(),
      ativo: l['ativo'].toString() == '1',
      tentativasErradas: inteiro(l['tentativas_erradas']),
      bloqueadoAte: _dataHoraOuNulo(l['bloqueado_ate']),
      bloqueios: inteiro(l['bloqueios']),
      versaoSessao: inteiro(l['versao_sessao']),
    );
  }

  static int? _inteiroOuNulo(Object? valor) =>
      valor == null ? null : inteiro(valor);

  static DateTime _parseDataHoraUtc(String texto) {
    final s = texto.trim().replaceFirst(' ', 'T');
    final temFuso =
        s.endsWith('Z') ||
        s.endsWith('z') ||
        RegExp(r'[+-]\d{2}:\d{2}$').hasMatch(s);
    return DateTime.parse(temFuso ? s : '${s}Z').toUtc();
  }

  static DateTime? _dataHoraOuNulo(Object? valor) =>
      valor == null ? null : _parseDataHoraUtc(valor.toString());

  static String? _dataHora(DateTime? valor) {
    if (valor == null) {
      return null;
    }
    final t = valor.toUtc().toIso8601String();
    return t.substring(0, 19).replaceFirst('T', ' ');
  }
}
