import 'package:caderno_fazenda/ajuda/manuais_embutidos.dart';

/// Item curto de perguntas e respostas usado tanto quando não há sinal
/// quanto quando a chave da DeepSeek não está configurada.
class PerguntaFrequente {
  final String pergunta;
  final String resposta;

  const PerguntaFrequente(this.pergunta, this.resposta);

  Map<String, String> toJson() => {'pergunta': pergunta, 'resposta': resposta};
}

/// Os dois perfis isolados do agente de ajuda.
///
/// Cada perfil carrega exclusivamente o seu próprio manual e a sua própria
/// instrução fixa (o que também garante prefixo estável para o cache
/// automático de contexto da DeepSeek).
enum PerfilAjuda {
  trabalhador(
    codigo: 'trabalhador',
    instrucaoSistema: _instrucaoTrabalhador,
    manual: manualTrabalhador,
    faqOffline: _faqTrabalhador,
  ),
  administrador(
    codigo: 'administrador',
    instrucaoSistema: _instrucaoAdministrador,
    manual: manualAdministrador,
    faqOffline: _faqAdministrador,
  );

  final String codigo;
  final String instrucaoSistema;
  final String manual;
  final List<PerguntaFrequente> faqOffline;

  const PerfilAjuda({
    required this.codigo,
    required this.instrucaoSistema,
    required this.manual,
    required this.faqOffline,
  });

  /// Prompt fixo enviado como primeira mensagem `system`.
  ///
  /// Nunca acrescente data, hora ou nome do usuário aqui: manter este texto
  /// byte a byte idêntico maximiza o cache automático da DeepSeek.
  String get promptSistema =>
      '$instrucaoSistema\n\n---\n\nMANUAL OFICIAL (${codigo.toUpperCase()}):\n\n$manual';
}

const String _instrucaoTrabalhador =
    'Você é o ajudante do aplicativo Caderno de Campo (AgroGestor), usado '
    'pelos trabalhadores rurais de uma fazenda de café para anotar aplicações '
    'no celular.\n\n'
    'Como responder:\n'
    '- Fale em português simples, direto e educado, como quem conversa com '
    'alguém na roça.\n'
    '- Dê respostas curtas (em geral 2 a 5 frases) ou passo a passo numerado '
    'usando os nomes exatos dos botões e telas do manual.\n'
    '- Responda SOMENTE com base no manual abaixo. Se algo não estiver no '
    'manual, diga que não tem certeza e oriente a falar com o administrador '
    'da fazenda.\n\n'
    'O que você NUNCA faz:\n'
    '- Nunca recomenda produto, receita agronômica, mistura de calda ou dose '
    'para a lavoura (peça para confirmar com o agrônomo ou o administrador).\n'
    '- Nunca pede PIN, senha, CPF ou dado pessoal do trabalhador.\n'
    '- Nunca inventa botões, telas ou regras que não estejam no manual.\n'
    '- Nunca fala de telas de aprovação, cadastros internos ou painel do '
    'escritório: isso não faz parte do celular do trabalhador.';

const String _instrucaoAdministrador =
    'Você é o ajudante do administrador (escritório) do sistema Caderno de '
    'Campo (AgroGestor), cobrindo a tela de aprovações (/aprovacoes) e o '
    'Painel do escritório (bin/painel.dart).\n\n'
    'Como responder:\n'
    '- Fale em português claro, objetivo e direto.\n'
    '- Use os nomes exatos das abas, campos e botões do manual abaixo.\n'
    '- Responda SOMENTE com base no manual abaixo. Se algo não estiver no '
    'manual, diga que não tem certeza.\n\n'
    'Regras de segurança:\n'
    '- Nunca peça senhas, PINs reais, chaves de API, dados do .env, CPF ou '
    'salários.\n'
    '- Nunca recomende produto, dose ou receita agronômica (isso é papel do '
    'agrônomo).\n'
    '- Nunca sugira expor o painel do escritório (bin/painel.dart) na '
    'internet — ele não tem login e roda apenas em 127.0.0.1.';

const List<PerguntaFrequente> _faqTrabalhador = [
  PerguntaFrequente(
    'Posso colocar duas áreas no mesmo lançamento?',
    'Não. Um lançamento é de uma área só. Para duas áreas, faça dois '
        'lançamentos separados.',
  ),
  PerguntaFrequente(
    'Por que os talhões sumiram quando troquei a área?',
    'Porque cada área só mostra os talhões dela. Trocar a área desmarca os '
        'anteriores para evitar erro.',
  ),
  PerguntaFrequente(
    'O talhão, produto, equipamento, trabalho ou pessoa não está na lista.',
    'Escolha "Outro" na lista e escreva o nome no campo de texto. O '
        'administrador resolve na aprovação.',
  ),
  PerguntaFrequente(
    'No produto, coloco a dose por hectare ou o total gasto?',
    'Coloque quanto gastou no total (na aplicação inteira) e confira a medida '
        '(L, mL, kg ou g). O app calcula a dose por hectare sozinho.',
  ),
  PerguntaFrequente(
    'Apareceu aviso de dose muito alta. Travou o envio?',
    'Não travou. Confira a vírgula, a medida (mL vs L, g vs kg) e se marcou '
        'todos os talhões. Se estiver certo mesmo, toque em "Está certo, enviar".',
  ),
  PerguntaFrequente(
    'Sem internet, perco o que anotei?',
    'Não. Fica guardado na fila do celular e envia sozinho quando o sinal '
        'voltar (ou em "Enviar agora"). Não limpe os dados do navegador '
        'enquanto faltar enviar.',
  ),
  PerguntaFrequente(
    'Um lançamento foi recusado. Como corrijo?',
    'Abra a aba "Meus", leia o motivo da recusa e toque em "Corrigir e enviar '
        'de novo". Ajuste o que precisa e confirme o envio.',
  ),
  PerguntaFrequente(
    'Errei o PIN e bloqueou. O que faço?',
    'Aguarde o tempo indicado (15 min no 1º bloqueio, dobrando a cada '
        'bloqueio seguido). No 5º bloqueio ou se esquecer o PIN, peça para o '
        'administrador trocar seu PIN.',
  ),
];

const List<PerguntaFrequente> _faqAdministrador = [
  PerguntaFrequente(
    'O que são as caixas amarelas "fora do cadastro"?',
    'São itens que o trabalhador marcou como "Outro" no celular. Use '
        '"Cadastrar e usar" para criar na hora ou escolha o item correto e '
        'marque "Já escolhi o certo na lista acima".',
  ),
  PerguntaFrequente(
    'Por que o botão de aprovar não libera?',
    'Confira se todos os itens em amarelo (exceto nome de pessoa sem '
        'cadastro) foram resolvidos, se "Trabalho confirmado" está marcado e '
        'se a calda por hectare (L/ha) foi preenchida.',
  ),
  PerguntaFrequente(
    'Quando aparece "Aprovar mesmo assim"?',
    'Quando há valor fora do comum (calda acima de 1.000 L/ha, dose 10x a '
        'prevista, talhão acima de 500 ha ou aplicação repetida no mesmo dia). '
        'Confira os números antes de confirmar. No painel local, marque "Conferi".',
  ),
  PerguntaFrequente(
    'Um lançamento pendente já baixa o estoque?',
    'Não. Lançamentos pendentes ou recusados não entram no estoque, no '
        'desperdício nem no histórico. Só a aprovação grava a aplicação.',
  ),
  PerguntaFrequente(
    'Um trabalhador travou o PIN. Como libero?',
    'Na aba "Cadastros do trabalhador" em /aprovacoes (ou em Cadastros no '
        'painel do escritório), troque o PIN de 6 números dele. Isso também '
        'derruba as sessões antigas.',
  ),
  PerguntaFrequente(
    'Posso colocar o painel do escritório na internet?',
    'Nunca. O bin/painel.dart não tem login e deve rodar apenas em '
        '127.0.0.1. Para a internet vai somente o bin/campo.dart (/ e '
        '/aprovacoes) atrás do Caddy com HTTPS.',
  ),
];
