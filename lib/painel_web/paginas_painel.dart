import 'package:caderno_fazenda/cli/formato.dart';
import 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';
import 'package:caderno_fazenda/painel_web/moldura_painel.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';
import 'package:caderno_fazenda/painel_web/telas/colheita/tela_colheita.dart';
import 'package:caderno_fazenda/painel_web/telas/gastos/tela_gastos.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_ajuda.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_aplicar.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_aprovacoes.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_cadastros.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_consumo.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_copia.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_correcoes.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_desperdicio.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_equipe.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_estoque.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_folha.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_guardado.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_historico.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_inicio.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_parametros.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_preco.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_servicos.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';

export 'package:caderno_fazenda/painel_web/dados_tela_painel.dart';

/// O título de cada tela. Só ganha uma linha embaixo a que tem uma regra que
/// a própria tela não mostra.
const _titulos = <String, ({String titulo, String? linha})>{
  'inicio': (titulo: 'Hoje na fazenda', linha: null),
  'aprovacoes': (titulo: 'Aprovações', linha: null),
  'aplicar': (titulo: 'Nova aplicação', linha: null),
  'servicos': (titulo: 'Serviços', linha: null),
  'colheita': (titulo: 'Colheita', linha: null),
  'historico': (titulo: 'Histórico', linha: null),
  'estoque': (titulo: 'Estoque', linha: null),
  'consumo': (titulo: 'Talhão e safra', linha: null),
  'preco': (titulo: 'Preço', linha: null),
  'desperdicio': (titulo: 'Desperdício', linha: null),
  'despesas': (titulo: 'Gastos', linha: null),
  'folha': (titulo: 'Folha', linha: null),
  'cadastros': (titulo: 'Cadastros', linha: null),
  'equipe': (titulo: 'Equipe', linha: null),
  'correcoes': (
    titulo: 'Correções',
    linha:
        'Você vê o que vai mudar antes de salvar. Só dá para excluir o que '
        'não está em uso.',
  ),
  'parametros': (titulo: 'Parâmetros', linha: null),
  'copia': (titulo: 'Cópia dos dados', linha: null),
  'guardado': (titulo: 'Mandar para o sistema', linha: null),
  'ajuda': (titulo: 'Ajuda', linha: null),
};

/// As telas que existem em `/?aba=...`.
Set<String> get abasDoPainel => _titulos.keys.toSet();

/// Gera a página inteira de uma tela do painel.
String renderizarPaginaPainel(DadosTelaPainel dados) {
  final (:titulo, :linha) = _titulos[dados.abaAtiva] ?? _titulos['inicio']!;
  final buffer = StringBuffer();
  _cabeca(buffer, dados, titulo: titulo, linha: linha);
  _avisos(buffer, dados);
  if (dados.talhoes.isEmpty &&
      dados.insumos.isEmpty &&
      !dados.online &&
      !dados.statusBanco.conectadoAoBanco) {
    _primeiraVez(buffer);
  }
  _tela(buffer, dados);
  return emoldurarPagina(
    titulo: titulo,
    abaAtiva: dados.abaAtiva,
    conteudo: buffer.toString(),
    menu: dados.menu,
  );
}

void _cabeca(
  StringBuffer buffer,
  DadosTelaPainel dados, {
  required String titulo,
  String? linha,
}) {
  const podemImprimir = {
    'estoque',
    'consumo',
    'preco',
    'desperdicio',
    'historico',
    'servicos',
  };
  final servicos = dados.servicosTela;
  final planilhaDaColheita = dados.colheita?.linkDaPlanilha;
  final acoes = [
    if (dados.abaAtiva == 'inicio') '<a class="cc-btn cc-btn--secundario" href="/?aba=aplicar">Nova aplicação</a>',
    if (servicos != null && servicos.servicos.isNotEmpty)
      '<a class="cc-btn cc-btn--secundario" href="${servicos.linkDaPlanilha}">Baixar planilha</a>',
    if (planilhaDaColheita != null)
      '<a class="cc-btn cc-btn--secundario" href="$planilhaDaColheita">Baixar planilha</a>',
    if (podemImprimir.contains(dados.abaAtiva) || planilhaDaColheita != null) '<button type="button" class="cc-btn cc-btn--secundario" data-imprimir-pagina>Imprimir</button>',
  ];
  final hoje = dados.hoje;
  final texto = dados.abaAtiva == 'inicio' && hoje != null
      ? formatarDiaPorExtenso(hoje)
      : linha;
  buffer.writeln('''
<header class="cc-cabeca">
  <div>
    <h1>${esc(titulo)}</h1>
    ${texto == null ? '' : '<p>${esc(texto)}</p>'}
  </div>
  ${acoes.isEmpty ? '' : '<div class="cc-cabeca__acoes cc-no-print">${acoes.join('\n')}</div>'}
</header>''');
}

/// Só o que pede atenção: o resultado do que a pessoa acabou de fazer e, se
/// for o caso, que nada do que ela anotar vai ficar guardado.
void _avisos(StringBuffer buffer, DadosTelaPainel dados) {
  final ok = dados.mensagemOk;
  final erro = dados.mensagemErro;
  final modo = dados.statusBanco.modo;
  final semBanco = modo != ModoConexaoBanco.mysqlConectado;
  if (ok == null && erro == null && !semBanco) {
    return;
  }
  buffer.writeln('<div class="cc-avisos">');
  if (semBanco) {
    escreverAviso(
      buffer,
      tom: Tom.pendente,
      titulo: modo == ModoConexaoBanco.memoriaLocal
          ? 'Aberto para teste'
          : 'Sem ligação com o banco de dados',
      detalheHtml: 'O que você anotar aqui some quando o programa fechar.',
    );
  }
  if (ok != null) {
    escreverAviso(buffer, tom: Tom.certo, titulo: ok);
  }
  if (erro != null) {
    escreverAviso(buffer, tom: Tom.erro, titulo: erro);
  }
  buffer.writeln('</div>');
}

void _primeiraVez(StringBuffer buffer) {
  buffer.writeln('''
<section class="cc-ficha cc-antes" aria-labelledby="titulo-primeira-vez">
  <h2 id="titulo-primeira-vez" class="cc-section-title">Primeira vez aqui?</h2>
  <p class="cc-antes">Comece pelos <a href="/?aba=cadastros">Cadastros</a>: uma área, os talhões dela e os produtos do galpão. Se quiser só conhecer as telas, use os dados de exemplo.</p>
  <form method="post" action="/acao/exemplo">
    <button type="submit" class="cc-btn cc-btn--secundario">Carregar dados de exemplo</button>
  </form>
</section>''');
}

void _tela(StringBuffer buffer, DadosTelaPainel dados) {
  switch (dados.abaAtiva) {
    case 'aplicar':
      renderizarAbaAplicar(buffer, dados);
    case 'servicos':
      renderizarAbaServicos(buffer, dados.servicosTela!);
    case 'colheita':
      renderizarAbaColheita(buffer, dados.colheita!);
    case 'aprovacoes':
      renderizarAbaAprovacoes(buffer, dados);
    case 'estoque':
      renderizarAbaEstoque(buffer, dados);
    case 'consumo':
      renderizarAbaConsumo(buffer, dados);
    case 'preco':
      renderizarAbaPreco(buffer, dados);
    case 'desperdicio':
      renderizarAbaDesperdicio(buffer, dados);
    case 'historico':
      renderizarAbaHistorico(buffer, dados);
    case 'cadastros':
      renderizarAbaCadastros(buffer, dados);
    case 'despesas':
      renderizarAbaGastos(buffer, dados.gastos!);
    case 'correcoes':
      renderizarAbaCorrecoes(buffer, dados.correcoes!);
    case 'parametros':
      renderizarAbaParametros(buffer, dados.parametrosTela!);
    case 'equipe':
      renderizarAbaEquipe(buffer, dados.equipe!);
    case 'folha':
      renderizarAbaFolha(buffer, dados.folha!);
    case 'copia':
      renderizarAbaCopia(buffer, dados.copia!);
    case 'guardado':
      renderizarAbaGuardado(buffer, dados.guardado!);
    case 'ajuda':
      renderizarAbaAjuda(buffer, dados);
    default:
      renderizarAbaInicio(buffer, dados.inicio!);
  }
}
