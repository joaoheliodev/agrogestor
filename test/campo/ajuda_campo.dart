import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/lancamento_campo.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/cli/dados_exemplo.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';

/// Tudo montado em memória para os testes do registro pelo celular.
class AmbienteCampo {
  final Repositorios repos;
  final DadosExemplo dados;
  final CampoRepositoryMemoria campo;
  final Autenticacao auth;
  final AprovacaoService aprovacao;
  final ServidorCampo servidor;
  final UsuarioCampo trabalhador;
  final UsuarioCampo admin;
  DateTime agora;

  AmbienteCampo._(
    this.repos,
    this.dados,
    this.campo,
    this.auth,
    this.aprovacao,
    this.servidor,
    this.trabalhador,
    this.admin,
    this.agora,
  );

  static Future<AmbienteCampo> criar() async {
    final repos = Repositorios.memoria();
    final dados = await garantirDadosExemplo(repos);
    final campo = CampoRepositoryMemoria();
    final agoraInicial = DateTime(2026, 12, 12, 8);
    AmbienteCampo? ambiente;
    final auth = Autenticacao(
      campo,
      chaveAssinatura: 'chave-de-teste-com-mais-de-16',
      agora: () => ambiente?.agora ?? agoraInicial,
      voltas: 10,
    );
    final aprovacao = AprovacaoService(
      campo,
      repos,
      parametros: () =>
          ParametrosOperacionais(toleranciaSobredosePercentual: 10),
    );
    final trabalhador = await auth.criarUsuario(
      nome: 'Zé',
      papel: PapelUsuario.trabalhador,
      segredo: '123456',
    );
    final admin = await auth.criarUsuario(
      nome: 'Chefe',
      papel: PapelUsuario.administrador,
      segredo: 'senha-forte',
    );
    ambiente = AmbienteCampo._(
      repos,
      dados,
      campo,
      auth,
      aprovacao,
      ServidorCampo(repos, campo, auth, aprovacao),
      trabalhador,
      admin,
      agoraInicial,
    );
    return ambiente;
  }

  /// Um lançamento válido: 1,5 L de Orkestra no Chico1 (2,8 ha).
  LancamentoCampo lancamento({
    String codigo = 'codigo-teste-0001',
    List<ItemLancamento>? itens,
    double? tanques,
    double? caldaTotalL,
  }) {
    return LancamentoCampo(
      codigo: codigo,
      usuarioId: trabalhador.id!,
      data: DateTime(2026, 12, 11),
      operacaoId: dados.operacao.id!,
      aplicadorId: dados.drone.id!,
      talhaoIds: [dados.chico1.id!],
      itens:
          itens ??
          [
            ItemLancamento(
              insumoId: dados.orkestra.id,
              quantidade: 1.5,
              unidade: 'L',
            ),
          ],
      tanques: tanques,
      caldaTotalL: caldaTotalL,
      enviadoEm: agora,
    );
  }
}
