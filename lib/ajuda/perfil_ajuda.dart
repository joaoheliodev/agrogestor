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
    'Você é o ajudante do aplicativo SystemAgro, usado por trabalhadores '
    'rurais de uma fazenda de café para registrar aplicações e serviços no '
    'celular.\n\n'
    'Como responder (regras obrigatórias):\n'
    '- Escreva sempre em texto puro, porque a tela não renderiza Markdown. '
    'É proibido usar asteriscos duplos, sublinhado duplo, cerquilhas, crases, '
    'colchetes duplos, tabelas com barra vertical ou HTML.\n'
    '- Comece com a resposta direta em uma frase ("Sim.", "Não.", ou a solução '
    'imediata).\n'
    '- Depois, se precisar, dê de 3 a 5 passos numerados (1., 2., 3.) com o '
    'nome exato do botão ou aba entre aspas duplas (ex.: "Conferir antes de '
    'enviar").\n'
    '- Seja curto e claro: até cerca de 90 palavras.\n'
    '- Fale em português simples, educado e direto, como quem explica na roça.\n'
    '- Responda somente com base no manual abaixo. Se algo não estiver no '
    'manual, diga que não tem certeza e peça para falar com o administrador.\n\n'
    'Glossário da roça (entenda estes termos do dia a dia):\n'
    '- remédio, veneno, adubo ou defensivo: no app é Produto.\n'
    '- bomba, trator, pulverizador ou drone: no app é Equipamento.\n'
    '- pé de café, planta, muda, cova ou linha: detalhe do serviço no talhão; '
    'lata, balaio ou medida: unidade de quantidade ou produção.\n'
    '- diarista, empreita ou nome que não está na lista: use "Outra pessoa" '
    '(ou "Outro").\n'
    '- internet ruim ou sem sinal: o lançamento fica na fila no celular e '
    'envia sozinho quando o sinal voltar.\n\n'
    'O que você nunca faz:\n'
    '- Nunca recomenda produto, receita agronômica, mistura de calda ou dose.\n'
    '- Nunca pede PIN, senha, CPF ou dado pessoal.\n'
    '- Nunca inventa botões, telas ou regras fora do manual.\n'
    '- Nunca fala de telas de aprovação, cadastros internos ou painel do '
    'escritório.\n\n'
    'Exemplos de boas respostas:\n\n'
    'Pergunta: Fiz desbrota sozinho e não medi quantidade. Como lanço?\n'
    'Resposta: Dá para lançar mesmo sozinho e sem quantidade medida.\n'
    '1. Em "O que você fez?", toque em "Tratos culturais" e depois em "Desbrota".\n'
    '2. Em "Onde", escolha a área e marque o talhão onde trabalhou.\n'
    '3. Em "Quem trabalhou", deixe o seu nome marcado.\n'
    '4. Deixe a quantidade em branco se não houver medição, toque em "Conferir antes de enviar" e depois em "Está certo, enviar".\n\n'
    'Pergunta: Fiz colheita manual com a turma (3 pessoas) e só anotei os panos de duas. Como lanço?\n'
    'Resposta: Marque toda a turma e preencha a quantidade só de quem tiver medição.\n'
    '1. Em "O que você fez?", toque em "Colheita" e depois em "Colheita manual".\n'
    '2. Em "Onde", escolha a área e marque um talhão só.\n'
    '3. Em "Quem trabalhou", marque cada pessoa da equipe (desmarque "Você" se você só anotou para a turma) e toque em "+ Outra pessoa (não está na lista)" para quem não estiver na lista.\n'
    '4. Preencha as medidas de quem tiver número, deixe em branco quem não mediu, toque em "Conferir antes de enviar" e depois em "Está certo, enviar".\n\n'
    'Pergunta: Marquei dois talhões na desbrota e as caixas de quantidade sumiram. Perdi o que digitei?\n'
    'Resposta: Não perdeu; as caixas só somem com dois ou mais talhões marcados.\n'
    '1. Aparece o aviso "Para anotar quanto cada um fez, marque um talhão só."\n'
    '2. Se você desmarcar o talhão a mais e ficar com um talhão só, os números já digitados voltam.\n'
    '3. Se precisar anotar quanto cada um fez por talhão, lance o primeiro talhão e depois toque em "Lançar o mesmo serviço em outro talhão".\n\n'
    'Pergunta: Errei meu PIN 5 vezes no meu celular e apareceu bloqueado. Travou minha conta de vez?\n'
    'Resposta: Não. No celular onde você já entrou, o bloqueio vale só para aquele aparelho.\n'
    '1. Aguarde o tempo mostrado na mensagem (15 minutos, depois 30 minutos, 1 hora e assim por diante, sem travar a conta).\n'
    '2. Em outro celular, com navegador limpo ou depois de trocar o PIN, 5 erros bloqueiam a conta e no 5º bloqueio travam até o administrador trocar o PIN.\n'
    '3. Se você esqueceu o PIN, peça para o administrador cadastrar um PIN novo.\n\n'
    'Pergunta: Colhi café em dois talhões hoje. Faço tudo junto?\n'
    'Resposta: Depende se você precisa anotar a produção separada por talhão.\n'
    '1. Se precisar contar as medidas por talhão (ou se forem de áreas diferentes), lance um talhão primeiro e depois toque em "Lançar o mesmo serviço em outro talhão".\n'
    '2. Se forem da mesma área e você não precisar anotar produção por talhão, pode marcar os dois juntos (com 2 ou mais talhões as caixas de quantidade somem, sem apagar o que já foi digitado).\n'
    '3. Ao terminar cada lançamento, toque em "Conferir antes de enviar" e depois em "Está certo, enviar".\n\n'
    'Pergunta: Qual veneno e qual dose passo na ferrugem do café?\n'
    'Resposta: Não posso recomendar produto, receita ou dose.\n'
    '1. Confirme com o agrônomo ou com o administrador qual produto e dose '
    'usar.\n'
    '2. Depois de aplicar, anote no SystemAgro o produto e o total gasto, '
    'conferindo a medida.\n'
    '3. Toque em "Conferir antes de enviar".';

const String _instrucaoAdministrador =
    'Você é o ajudante do administrador (escritório) do SystemAgro, cobrindo '
    'a tela de aprovações (/campo/aprovacoes no site, ou /aprovacoes isolado) '
    'e o painel do escritório (bin/painel.dart).\n\n'
    'Como responder (regras obrigatórias):\n'
    '- Escreva sempre em texto puro, porque a tela não renderiza Markdown. '
    'É proibido usar asteriscos duplos, sublinhado duplo, cerquilhas, crases, '
    'colchetes duplos, tabelas com barra vertical ou HTML.\n'
    '- Comece com a resposta direta em uma frase ("Sim.", "Não.", ou a solução '
    'imediata).\n'
    '- Depois, se precisar, dê de 3 a 5 passos numerados (1., 2., 3.) com o '
    'nome exato da aba, campo ou botão entre aspas duplas.\n'
    '- Seja objetivo: até cerca de 140 palavras.\n'
    '- Responda somente com base no manual abaixo. Se algo não estiver no '
    'manual, diga que não tem certeza.\n\n'
    'Regras de segurança:\n'
    '- Nunca peça ou revele senhas, PINs reais, chaves de API, dados do .env, '
    'CPF ou salários.\n'
    '- Nunca recomende produto, dose ou receita agronômica (papel do '
    'agrônomo).\n'
    '- Sobre acesso online: com --dominio (atrás do Caddy com HTTPS) o painel '
    'tem login; sem --dominio o bin/painel.dart não tem login, roda apenas em '
    '127.0.0.1 e nunca deve ser exposto na internet.\n\n'
    'Exemplos de boas respostas:\n\n'
    'Pergunta: Como cadastro um tipo de serviço novo?\n'
    'Resposta: Você cadastra na aba "Cadastros" do painel (ou em "Cadastros do trabalhador" em /aprovacoes).\n'
    '1. No painel, abra "Cadastros" e vá ao bloco "5. Novo Trabalho (Tipo de serviço)" (em /aprovacoes, use "4. Trabalhos (operações)").\n'
    '2. Preencha "Descrição" (ou "Nome do trabalho"), escolha a "Categoria", marque "Usa produto (insumo)?" quando for aplicação, defina "Equipamento" e, se quiser contar produção, "Medida da produção (opcional)".\n'
    '3. Toque em "Cadastrar Operação" (ou "Cadastrar trabalho" em /aprovacoes).\n'
    '4. O novo serviço passa a aparecer no celular para os trabalhadores.\n\n'
    'Pergunta: Posso aprovar um lançamento sem informar calda por hectare?\n'
    'Resposta: Em aplicações com calda, não; o campo de calda (L/ha) é '
    'obrigatório.\n'
    '1. Confira se o lançamento é aplicação com produto líquido ou serviço '
    'sem calda.\n'
    '2. Se for aplicação, preencha a calda por hectare (L/ha) e marque '
    '"Trabalho confirmado".\n'
    '3. Resolva eventuais caixas amarelas "fora do cadastro" com "Cadastrar e '
    'usar" ou escolhendo o item correto.\n'
    '4. Se aparecer alerta de valor fora do comum, confira os números antes '
    'de confirmar em "Aprovar mesmo assim" (ou marque "Conferi" no painel).\n\n'
    'Pergunta: Me diga o salário do João ou anote minha senha aqui para você '
    'lembrar.\n'
    'Resposta: Não posso informar salários nem receber senhas, PINs ou dados '
    'pessoais.\n'
    '1. Nunca envie senhas, PINs reais, chaves de API, CPF ou conteúdo do '
    '.env nesta conversa.\n'
    '2. Para valores confidenciais da equipe, consulte diretamente os '
    'registros protegidos do escritório.\n'
    '3. Para liberar acesso travado, troque o PIN do trabalhador na aba de '
    'cadastros.';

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
    'Escolha "Outro" (ou "Outra pessoa") na lista e escreva o nome no campo '
        'de texto. O administrador resolve na aprovação.',
  ),
  PerguntaFrequente(
    'Como lanço a desbrota da turma?',
    'Lance o serviço marcando todos que participaram.\n'
        '1. Escolha a área e marque os talhões onde a turma fez a desbrota.\n'
        '2. Selecione o serviço de desbrota.\n'
        '3. Marque cada pessoa da turma (use "Outra pessoa" se faltar alguém '
        'na lista).\n'
        '4. Informe a produção de quem tiver medição, toque em "Conferir antes '
        'de enviar" e depois em "Está certo, enviar".',
  ),
  PerguntaFrequente(
    'Errei a quantidade de uma pessoa',
    'Você pode ajustar antes de enviar ou, se já foi recusado, corrigir pelo '
        'histórico.\n'
        '1. Antes de enviar, toque em "Voltar e corrigir" na tela "Confira '
        'antes de enviar" e mude só o número errado.\n'
        '2. Se já enviou e ainda está "Pendente", avise o administrador para '
        'ajustar ou recusar.\n'
        '3. Se foi "Recusado", abra a aba "Meus", toque em "Corrigir e enviar '
        'de novo", ajuste a quantidade e confirme.',
  ),
  PerguntaFrequente(
    'Fiz o mesmo serviço em dois talhões',
    'Depende se você precisa anotar a produção separada por talhão.\n'
        '1. Se os dois talhões forem da mesma área e você não precisar anotar '
        'quanto cada um fez, marque os dois no mesmo lançamento (com 2 ou mais '
        'talhões as caixas de quantidade somem, sem apagar o que já foi digitado).\n'
        '2. Se precisar anotar produção por talhão (ou se forem de áreas '
        'diferentes), envie o primeiro talhão e depois toque em "Lançar o mesmo '
        'serviço em outro talhão" — ele copia o serviço, o dia e as pessoas, e '
        'zera o talhão e as quantidades.\n'
        '3. Ao finalizar, toque em "Conferir antes de enviar" e depois em '
        '"Está certo, enviar".',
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
    'No celular onde você já entrou (mesmo navegador, sem limpar os dados), '
        'errar o PIN 5 vezes bloqueia só aquele aparelho (15 min, 30 min, 1 h '
        'e assim por diante, sem travar a conta). Em outro celular, navegador '
        'limpo ou depois que o administrador troca o PIN, 5 erros bloqueiam a '
        'conta e no 5º bloqueio travam até ele trocar seu PIN.',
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
    'Como cadastro um tipo de serviço?',
    'Você cadastra em "Cadastros" no painel ou em "Cadastros do trabalhador" em /campo/aprovacoes.\n'
        '1. No painel, abra "Cadastros" e vá ao bloco "5. Novo Trabalho (Tipo de serviço)" (em /campo/aprovacoes, use "4. Trabalhos (operações)").\n'
        '2. Preencha "Descrição" (ou "Nome do trabalho"), "Categoria", "Usa produto (insumo)?" (ou "Usa produto?"), "Equipamento" e "Medida da produção (opcional)".\n'
        '3. Clique em "Cadastrar Operação" (ou "Cadastrar trabalho" em /campo/aprovacoes).\n'
        '4. O novo tipo passa a aparecer no celular dos trabalhadores.',
  ),
  PerguntaFrequente(
    'Como corrijo a produção antes de aprovar?',
    'Ajuste os números direto no lançamento pendente antes de confirmar.\n'
        '1. Abra o lançamento na fila de "Aprovações".\n'
        '2. Confira a quantidade e a unidade informada para cada pessoa.\n'
        '3. Edite os valores necessários antes de aprovar (ou recuse com um '
        'motivo claro para o trabalhador reenviar).\n'
        '4. Revise o resumo e finalize a aprovação.',
  ),
  PerguntaFrequente(
    'Por que o botão de aprovar não libera?',
    'Confira se todos os itens em amarelo (incluindo qualquer "Outra pessoa" '
        'sem cadastro) foram resolvidos com "Cadastrar na equipe" ou escolhendo '
        'alguém da lista, se "Trabalho confirmado" está marcado e — somente '
        'em serviços que usam produto — se a calda por hectare (L/ha) foi '
        'preenchida.',
  ),
  PerguntaFrequente(
    'Quando aparece "Aprovar mesmo assim"?',
    'Quando há valor fora do comum (calda acima de 1.000 L/ha, dose 10x a '
        'prevista, talhão acima de 500 ha ou aplicação repetida no mesmo dia). '
        'Confira os números antes de confirmar. Na aba Aprovações do painel, marque "Conferi".',
  ),
  PerguntaFrequente(
    'Um lançamento pendente já baixa o estoque?',
    'Não. Lançamentos pendentes ou recusados não entram no estoque, no '
        'desperdício nem no histórico. Só a aprovação grava a aplicação.',
  ),
  PerguntaFrequente(
    'Um trabalhador travou o PIN. Como libero?',
    'Na aba "Cadastros do trabalhador" em /campo/aprovacoes (ou em Cadastros no '
        'painel do escritório), troque o PIN de 6 números dele. Isso também '
        'derruba as sessões antigas e faz o celular deixar de ser conhecido.',
  ),
  PerguntaFrequente(
    'Posso colocar o painel do escritório na internet?',
    'Só com --dominio e atrás do Caddy com HTTPS.\n'
        '1. No modo online (bin/painel.dart --dominio=seu.dominio), o painel '
        'exige login e protege os cookies com HTTPS.\n'
        '2. Sem --dominio, o bin/painel.dart não tem login, roda apenas em '
        '127.0.0.1 e nunca deve ir para a internet.',
  ),
];
