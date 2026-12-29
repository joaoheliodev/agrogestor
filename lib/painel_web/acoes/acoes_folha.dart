import 'dart:convert';
import 'dart:math';

import 'package:caderno_fazenda/cli/formato.dart' show plural;
import 'package:caderno_fazenda/folha/consultas_folha.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/planilha_folha_csv.dart';
import 'package:caderno_fazenda/painel_web/acoes/leitor_upload_csv.dart';
import 'package:caderno_fazenda/util/um_por_vez.dart';
import 'package:crypto/crypto.dart';

/// O que veio no CSV da folha, esperando o dono conferir e confirmar.
class PreviaFolha {
  final DadosFolha novos;
  final List<String> avisos;

  /// Meses do arquivo que já estão na folha (vão ser trocados).
  final List<Competencia> mesesTrocados;
  final String nomeArquivo;
  final DateTime criada;
  final String _dono;

  PreviaFolha._(
    this.novos,
    this.avisos,
    this.mesesTrocados,
    this.nomeArquivo,
    this.criada,
    this._dono,
  );
}

/// A folha de pagamento no painel online: só o dono, com a senha pedida de
/// novo para abrir.
///
/// A folha "aberta" fica guardada só na memória do servidor, presa à sessão
/// do dono, e fecha sozinha [tempoAberta] depois do último uso (ou ao sair,
/// ou ao reiniciar o servidor). Nada da folha vai para o log: nem valor, nem
/// nome de funcionário.
class AcoesFolha {
  /// Onde a folha está, ou null quando o servidor não tem o banco da folha.
  final FolhaRepository? repo;

  /// Por que a folha não está ligada (mostrado ao dono), quando [repo] é null.
  final String? motivoDesligada;

  final DateTime Function() _agora;

  static const tempoAberta = Duration(minutes: 10);
  static const tempoPrevia = Duration(minutes: 10);

  final _abertas = <String, DateTime>{};
  final _previas = <String, PreviaFolha>{};
  final _aleatorio = Random.secure();
  final _fila = UmPorVez();

  AcoesFolha(this.repo, {this.motivoDesligada, DateTime Function()? agora})
    : _agora = agora ?? DateTime.now;

  bool get ligada => repo != null;

  String get origem => repo?.origem ?? '';

  static String _chave(String sessao) =>
      sha256.convert(utf8.encode(sessao)).toString();

  /// `true` se o dono desta [sessao] abriu a folha há menos de
  /// [tempoAberta]. Cada consulta conta como uso e empurra o prazo.
  bool aberta(String? sessao) {
    if (sessao == null || !ligada) {
      return false;
    }
    final agora = _agora();
    _abertas.removeWhere((_, vence) => !vence.isAfter(agora));
    final chave = _chave(sessao);
    if (!_abertas.containsKey(chave)) {
      return false;
    }
    _abertas[chave] = agora.add(tempoAberta);
    return true;
  }

  /// Abre a folha para esta [sessao] (a senha já foi conferida).
  void abrir(String sessao) {
    _abertas[_chave(sessao)] = _agora().add(tempoAberta);
  }

  /// Fecha a folha desta [sessao] e joga fora a prévia de importação dela.
  void fechar(String? sessao) {
    if (sessao == null) {
      return;
    }
    final chave = _chave(sessao);
    _abertas.remove(chave);
    _previas.removeWhere((_, p) => p._dono == chave);
  }

  Future<DadosFolha> carregar() => repo!.carregar();

  /// Lê o CSV enviado e guarda a prévia. Devolve a chave da prévia.
  Future<String> prepararImportacao(
    List<ArquivoCsvEnviado> arquivos, {
    required String sessao,
  }) async {
    if (arquivos.isEmpty) {
      throw const FormatException('Escolha o arquivo .csv da aba da folha.');
    }
    if (arquivos.length > 1) {
      throw const FormatException(
        'Mande um arquivo por vez: a aba da folha de um ano só.',
      );
    }
    final arquivo = arquivos.single;
    final leitura = lerAbaFolha(arquivo.conteudo);
    final novos = leitura.dados;
    if (novos.meses.isEmpty) {
      throw const FormatException(
        'O arquivo não tem nenhum lançamento da folha. Confira se baixou a '
        'aba certa (Arquivo > Fazer download > .csv).',
      );
    }
    final atuais = await repo!.carregar();
    final jaTem = atuais.meses.toSet();
    final agora = _agora();
    _previas.removeWhere((_, p) => agora.difference(p.criada) > tempoPrevia);
    final token = _token();
    _previas[token] = PreviaFolha._(
      novos,
      [
        for (final r in ligacoesDaFolhaQueFaltam(novos))
          'Repetido: $r. Corrija na planilha, senão nada é gravado.',
        ...leitura.avisos,
      ],
      [
        for (final m in novos.meses)
          if (jaTem.contains(m)) m,
      ],
      arquivo.nome,
      agora,
      _chave(sessao),
    );
    return token;
  }

  /// A prévia [token] desta [sessao], ou null se venceu ou é de outra.
  PreviaFolha? previa(String? token, String? sessao) {
    if (token == null || sessao == null) {
      return null;
    }
    final p = _previas[token];
    if (p == null ||
        p._dono != _chave(sessao) ||
        _agora().difference(p.criada) > tempoPrevia) {
      return null;
    }
    return p;
  }

  /// Grava a prévia [token]: os meses do arquivo trocam os mesmos meses da
  /// folha; os outros ficam. Se [aoImportar] for informado, ele é chamado
  /// depois da gravação com o total de linhas (`lancamentos`) importadas.
  Future<String> confirmarImportacao(
    String? token, {
    required String sessao,
    void Function(int linhas)? aoImportar,
  }) {
    final p = previa(token, sessao);
    if (p == null) {
      throw const FormatException(
        'A conferência venceu (10 minutos). Mande o arquivo de novo.',
      );
    }
    return _fila.fazer(() async {
      final juntos = (await repo!.carregar()).juntar(p.novos);
      final repetidos = ligacoesDaFolhaQueFaltam(juntos);
      if (repetidos.isNotEmpty) {
        // Sem dizer o nome: este recado vai no endereço, que fica no log do
        // servidor. Quem repetiu aparece na conferência, dentro da página.
        throw FormatException(
          'Nada foi gravado: o arquivo tem ${repetidos.length} '
          '${plural(repetidos.length, 'repetição', 'repetições')}. '
          'Corrija na planilha e mande de novo.',
        );
      }
      await repo!.gravar(juntos);
      _previas.remove(token);
      aoImportar?.call(p.novos.lancamentos.length);
      final problemas = conferirFolha(juntos).length;
      final meses = juntos.meses.length;
      return 'Folha atualizada: ${plural(meses, 'agora é 1 mês', 'agora são $meses meses')}. '
          '${problemas == 0 ? 'Nada de errado na conferência.' : '$problemas ${plural(problemas, 'ponto', 'pontos')} para conferir (veja "Conferir erros").'} '
          'Apague o CSV baixado: ele tem salários.';
    });
  }

  String _token() {
    final bytes = List<int>.generate(18, (_) => _aleatorio.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}
