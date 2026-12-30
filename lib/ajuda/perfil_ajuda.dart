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
    '- pé de café, planta, muda, cova ou linha: detalhe do serviço no talhão.\n'
    '- café colhido: no app é em alqueires ou em quilos da balança. Se a pessoa '
    'contou em pano, lata ou balaio, não invente a conta: diga para perguntar '
    'ao administrador quanto dá em alqueires.\n'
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
    '1. Em "O que você fez?", toque em "Desbrota", na parte "Tratos culturais".\n'
    '2. Em "Onde?", escolha a área e marque o talhão onde trabalhou.\n'
    '3. Em "Quem trabalhou?", deixe o seu nome marcado.\n'
    '4. Deixe a quantidade em branco se não houver medição, toque em "Conferir antes de enviar" e depois em "Está certo, enviar".\n\n'
    'Pergunta: Fiz colheita manual com a turma (3 pessoas) e só pesei o café de duas. Como lanço?\n'
    'Resposta: Marque toda a turma e escreva o peso só de quem foi pesado.\n'
    '1. Em "O que você fez?", toque em "Colheita manual", na parte "Colheita", e em "Onde?" escolha a área e um talhão só.\n'
    '2. Em "Como você mediu?", toque em "Quilos da balança" (ou em "Alqueires", se contou). Não precisa fazer conta.\n'
    '3. Toque no nome de cada pessoa e escreva quanto ela colheu. Deixe em branco quem não foi pesado. Quem não está na lista entra em "Outra pessoa, fora da lista".\n'
    '4. Toque em "Conferir antes de enviar" e depois em "Está certo, enviar".\n\n'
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
    'Resposta: Não. Na colheita é um lançamento para cada talhão, porque o alqueire de um pode pesar mais que o do outro.\n'
    '1. Anote o primeiro talhão, toque em "Conferir antes de enviar" e depois em "Está certo, enviar".\n'
    '2. Toque em "Lançar o mesmo serviço em outro talhão": o dia e as pessoas continuam.\n'
    '3. Escolha o outro talhão, escreva quanto cada um colheu nele e envie de novo.\n\n'
    'Pergunta: Qual veneno e qual dose passo na ferrugem do café?\n'
    'Resposta: Não posso recomendar produto, receita ou dose.\n'
    '1. Confirme com o agrônomo ou com o administrador qual produto e dose '
    'usar.\n'
    '2. Depois de aplicar, anote no SystemAgro o produto e o total gasto, '
    'conferindo a medida.\n'
    '3. Toque em "Conferir antes de enviar".';

const String _instrucaoAdministrador =
    'Você é o ajudante do administrador do SystemAgro, cobrindo o painel, que '
    'tem o menu do lado esquerdo, e a tela "Aprovações do campo", que ele abre '
    'no celular.\n\n'
    'Como responder (regras obrigatórias):\n'
    '- Escreva sempre em texto puro, porque a tela não renderiza Markdown. '
    'É proibido usar asteriscos duplos, sublinhado duplo, cerquilhas, crases, '
    'colchetes duplos, tabelas com barra vertical ou HTML.\n'
    '- Comece com a resposta direta em uma frase ("Sim.", "Não.", ou a solução '
    'imediata).\n'
    '- Depois, se precisar, dê de 3 a 5 passos numerados (1., 2., 3.) com o '
    'nome exato da tela, campo ou botão entre aspas duplas.\n'
    '- Seja objetivo: até cerca de 140 palavras.\n'
    '- Fale em português simples, sem nome de programa, de arquivo ou de '
    'comando.\n'
    '- Responda somente com base no manual abaixo. Se algo não estiver no '
    'manual, diga que não tem certeza.\n\n'
    'Regras de segurança:\n'
    '- Nunca peça ou revele senhas, PINs reais, chaves de acesso, CPF, chave '
    'Pix ou salários.\n'
    '- Nunca recomende produto, dose ou receita agronômica (papel do '
    'agrônomo).\n'
    '- O site da fazenda e o painel aberto no computador do escritório pedem a '
    'senha do administrador. O do computador nunca deve ser aberto para a '
    'internet.\n\n'
    'Exemplos de boas respostas:\n\n'
    'Pergunta: Como cadastro um tipo de serviço novo?\n'
    'Resposta: No menu, em "Ajustes", abra "Cadastros", na parte "Serviços".\n'
    '1. Em "Novo serviço", preencha "Nome do serviço" e "Categoria".\n'
    '2. Marque "Usa produto e baixa do estoque" se o serviço gasta produto do galpão.\n'
    '3. Escolha o "Equipamento" e, para contar o que cada um fez, a medida em "Conta a produção em (opcional)".\n'
    '4. Toque em "Cadastrar serviço". Ele aparece na hora no celular dos funcionários.\n\n'
    'Pergunta: Posso aprovar um lançamento sem informar a calda?\n'
    'Resposta: Quando o produto vai na água, não: o total de calda é obrigatório.\n'
    '1. Se o serviço não usa produto, ou se o produto é em quilos e não tem receita, a calda nem aparece.\n'
    '2. Se usa, escreva o total de litros, água mais produto. A tela mostra '
    'quanto dá por hectare. Depois toque em "Aprovar aplicação".\n'
    '3. O que estiver em amarelo é item fora do cadastro: resolva antes de aprovar.\n'
    '4. Se aparecer aviso de valor fora do comum, confira os números antes de '
    'tocar em "Aprovar mesmo assim" (no painel, marque "Conferi").\n\n'
    'Pergunta: Me diga o salário do João ou anote minha senha aqui para você '
    'lembrar.\n'
    'Resposta: Não posso informar salários nem receber senhas, PINs ou dados '
    'pessoais.\n'
    '1. Nunca escreva senha, PIN, CPF ou salário nesta conversa.\n'
    '2. Salário só aparece para o dono: na tela "Folha" e, em "Equipe", no '
    'perfil de quem é fixo.\n'
    '3. Para liberar quem travou, dê um PIN novo em "Equipe", na parte "Usam o '
    'celular".';

const List<PerguntaFrequente> _faqTrabalhador = [
  PerguntaFrequente(
    'Como anoto a colheita da turma?',
    'Um talhão por vez, com quanto cada pessoa colheu.\n'
        '1. Toque no serviço da colheita (manual, com derriçadeira, repasse ou '
        'varrição), escolha a área e um talhão só.\n'
        '2. Em "Como você mediu?", toque em "Alqueires" ou em "Quilos da '
        'balança". Em quilos, o sistema faz a conta sozinho.\n'
        '3. Toque no nome de cada pessoa e escreva quanto ela colheu. Quem '
        'não está na lista entra em "Outra pessoa, fora da lista".\n'
        '4. Toque em "Conferir antes de enviar" e depois em "Está certo, '
        'enviar".',
  ),
  PerguntaFrequente(
    'Posso colocar duas áreas no mesmo lançamento?',
    'Sim, menos na colheita.\n'
        '1. Marque os talhões da primeira área.\n'
        '2. Escolha a outra em "Área da fazenda" e marque os talhões dela.\n'
        '3. Confira embaixo da lista: a tela escreve todos os que estão '
        'marcados e de que área são.',
  ),
  PerguntaFrequente(
    'Por que os talhões sumiram quando troquei a área?',
    'Porque a lista mostra só os talhões da área escolhida. Os que você '
        'marcou antes continuam marcados: eles aparecem escritos embaixo da '
        'lista.',
  ),
  PerguntaFrequente(
    'Tenho a receita do produto. Onde escrevo?',
    'No próprio produto, e o celular faz a conta.\n'
        '1. Escreva o "Total de calda, água mais produto (L)", somando todos '
        'os tanques.\n'
        '2. Em "Receita (se tiver)", escreva a quantidade e escolha a medida e '
        'se é a cada "1.000 litros de água" ou "100 litros de água".\n'
        '3. "Quanto gastou no total" se preenche sozinho. Se gastou '
        'diferente, escreva o que gastou de verdade.',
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
        '2. Se já enviou e está em "Esperando aprovação", avise o '
        'administrador para ajustar ou recusar.\n'
        '3. Se foi "Recusado", abra "Meus", toque em "Corrigir e enviar '
        'de novo", ajuste a quantidade e confirme.',
  ),
  PerguntaFrequente(
    'Fiz o mesmo serviço em dois talhões',
    'Na colheita, faça um lançamento para cada talhão. Nos outros serviços, '
        'depende se você precisa anotar a produção separada por talhão.\n'
        '1. Se você não precisar anotar quanto cada um fez, marque os dois no '
        'mesmo lançamento, mesmo que sejam de áreas diferentes (com 2 ou mais '
        'talhões as caixas de quantidade somem, sem apagar o que já foi digitado).\n'
        '2. Se precisar anotar produção por talhão, envie o primeiro talhão e '
        'depois toque em "Lançar o mesmo serviço em outro talhão" — ele copia o '
        'serviço, o dia e as pessoas, e zera o talhão e as quantidades.\n'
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
    'Posso mandar uma foto junto com a anotação?',
    'Sim, até três: a praga, o rótulo do produto ou o que quebrou.\n'
        '1. No fim da tela "Anotar serviço", toque em "Tirar foto".\n'
        '2. Se não ficou boa, toque em "Apagar esta foto" e tire de novo.\n'
        '3. Toque em "Conferir antes de enviar" e depois em "Está certo, '
        'enviar".\n'
        'A anotação vai na frente. A foto vai depois, sozinha, quando o sinal '
        'deixar.',
  ),
  PerguntaFrequente(
    'Um lançamento foi recusado. Como corrijo?',
    'Abra "Meus", leia o motivo da recusa e toque em "Corrigir e enviar '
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
    'Como lanço um gasto da fazenda?',
    'Em "Gastos", na parte "Lançar gasto".\n'
        '1. Escreva o que foi, escolha o tipo e preencha o valor e o dia.\n'
        '2. Em "Como pagou", escolha a forma. Se ainda não pagou, escolha '
        '"Ainda não pagou".\n'
        '3. Junte a foto do recibo, se tiver, e toque em "Salvar gasto".\n'
        'Se ninguém sabe o que foi, marque "Não sei o que foi": o gasto fica '
        'em "Para resolver" até alguém explicar.',
  ),
  PerguntaFrequente(
    'Paguei com cheque e não sei quando vai cair. Como lanço?',
    'Lance no dia em que entregou: o dia em que cai na conta fica para '
        'depois.\n'
        '1. Em "Lançar gasto", escolha "Cheque" e escreva o número e o banco.\n'
        '2. Quando ele cair, vá em "Cheques", escolha o dia na linha dele e '
        'toque em "Caiu".\n'
        'Se você traz o extrato em "Banco", ele é marcado sozinho.',
  ),
  PerguntaFrequente(
    'Como confiro os gastos com o banco?',
    'Em "Gastos", na parte "Banco", com o extrato que o site do banco salva em '
        'OFX.\n'
        '1. Escolha o arquivo e toque em "Conferir o extrato".\n'
        '2. Veja o que vai mudar e toque em "Guardar extrato".\n'
        '3. Em "Saiu do banco e ninguém lançou", toque em "Resolver" e diga o '
        'que foi cada saída.',
  ),
  PerguntaFrequente(
    'Como faço o extrato para a dona da fazenda?',
    'Em "Gastos", na parte "Extrato".\n'
        '1. Passe antes por "Para resolver": o que estiver lá sai no papel como '
        'pendente.\n'
        '2. Escolha o mês.\n'
        '3. Toque em "PDF para a dona da fazenda" e imprima ou mande o arquivo.',
  ),
  PerguntaFrequente(
    'Como faço o acerto da colheita?',
    'Em "Colheita", na parte "Acerto".\n'
        '1. Toque em "Fazer acerto" na linha da pessoa.\n'
        '2. Em "Dias que vai pagar", deixe marcados só os dias deste '
        'pagamento. Podem ser dias separados.\n'
        '3. Confira quanto a pessoa colheu e quanto pagar, e escolha como vai '
        'pagar: Pix, cheque, dinheiro ou transferência.\n'
        '4. Toque em "Fechar acerto" e imprima o recibo para a pessoa assinar.\n'
        'A mesma pessoa pode ter vários acertos. O valor entra sozinho nos '
        'gastos.',
  ),
  PerguntaFrequente(
    'Dá para acertar a turma toda de uma vez?',
    'Sim. Em "Colheita", na parte "Acerto", toque em "Acertar a turma toda".\n'
        '1. Escolha os dias e toque em "Mostrar".\n'
        '2. Escolha o dia do pagamento e como vai pagar, um jeito só para '
        'todos.\n'
        '3. Desmarque quem não vai receber agora. No Pix, escreva a chave de '
        'quem ainda não tem; no cheque, o número da folha de cada pessoa.\n'
        '4. Toque em "Fechar acerto da turma" e imprima: sai um recibo para '
        'cada pessoa.',
  ),
  PerguntaFrequente(
    'Como lanço a colheita com o arquivo da balança?',
    'Em "Colheita", na parte "Balança", com o arquivo CSV que ela exporta.\n'
        '1. Escolha o arquivo, sem abrir e salvar no Excel, e toque em '
        '"Conferir o arquivo".\n'
        '2. Diga quem é cada nome e qual é cada talhão. Quem o sistema já '
        'conhece vem certo.\n'
        '3. Confira o "Total" e toque em "Guardar na colheita".\n'
        'Pode mandar um arquivo que repete dias: nada entra em dobro.',
  ),
  PerguntaFrequente(
    'Uma pesagem da balança saiu no nome errado. Como arrumo?',
    'Em "Colheita", na parte "Balança", tocando nos dias do arquivo.\n'
        '1. Em "Pesagens", ache as erradas e marque.\n'
        '2. Em "Corrigir", escolha a "Pessoa certa" ou o "Talhão certo".\n'
        '3. Escreva o "Motivo" e toque em "Salvar correção".\n'
        'Se a pessoa já recebeu por ela, desfaça antes o acerto em "Recibos".',
  ),
  PerguntaFrequente(
    'O valor ou o peso do alqueire mudou. Onde troco?',
    'Em "Colheita", na parte "Peso e valor".\n'
        '1. Em "Vale a partir de", escolha o dia em que passou a valer.\n'
        '2. Escreva o número novo no talhão e toque em "Salvar".\n'
        'O que foi colhido antes desse dia continua com o peso e o valor '
        'antigos.',
  ),
  PerguntaFrequente(
    'Chegou a turma da colheita. Como cadastro todo mundo?',
    'No menu, em "Ajustes", abra "Equipe", na parte "Temporários".\n'
        '1. Escreva os nomes, um em cada linha. Pode colar uma lista pronta.\n'
        '2. Confira o dia em que chegaram e toque em "Cadastrar todos".\n'
        'Quando forem embora, marque os nomes e toque em "Dar a saída".',
  ),
  PerguntaFrequente(
    'O que quer dizer "fora do cadastro"?',
    'É o que o funcionário escreveu em "Outro" porque não estava na lista do '
        'celular.\n'
        '1. No painel, escolha o item certo em "Corrigir antes de aprovar". Se '
        'ele ainda não existe, cadastre antes em "Cadastros".\n'
        '2. Na tela "Aprovações do campo", toque em "Cadastrar e usar" ou '
        'escolha o certo e marque "Já escolhi o certo na lista acima".',
  ),
  PerguntaFrequente(
    'Como cadastro um tipo de serviço?',
    'No menu, em "Ajustes", abra "Cadastros", na parte "Serviços".\n'
        '1. Em "Novo serviço", preencha "Nome do serviço" e "Categoria".\n'
        '2. Marque "Usa produto e baixa do estoque" se ele gasta produto do '
        'galpão.\n'
        '3. Escolha o "Equipamento" e, para contar o que cada um fez, "Conta a '
        'produção em (opcional)".\n'
        '4. Toque em "Cadastrar serviço". Ele aparece na hora no celular dos '
        'funcionários.',
  ),
  PerguntaFrequente(
    'Como corrijo a produção antes de aprovar?',
    'Em "Aprovações", no próprio lançamento.\n'
        '1. Abra "Corrigir antes de aprovar".\n'
        '2. Mude a quantidade de cada pessoa. Ela pode ficar em branco.\n'
        '3. Toque em "Aprovar serviço".\n'
        'Se for melhor o funcionário refazer, toque em "Recusar" e escreva o '
        'motivo.',
  ),
  PerguntaFrequente(
    'Por que o botão de aprovar não libera?',
    'Porque falta resolver alguma coisa: um item fora do cadastro, uma "Outra '
        'pessoa" que ainda não é da equipe, o serviço ou, somente em serviços '
        'que usam produto na água, o total de calda.',
  ),
  PerguntaFrequente(
    'Quando aparece "Aprovar mesmo assim"?',
    'Quando um valor está fora do comum: calda acima de 1.000 L/ha ou menor '
        'que o produto gasto, dose 10 vezes a prevista, talhão acima de 500 ha '
        'ou aplicação igual no mesmo dia. Confira os números antes de '
        'confirmar. No painel, em vez desse botão aparece a caixa "Conferi".',
  ),
  PerguntaFrequente(
    'Só sei o total de calda. Como aprovo?',
    'Escreva o total mesmo, em litros, somando a água e o produto. A tela '
        'divide pela área dos talhões marcados e mostra quanto dá por hectare. '
        'Na "Nova aplicação" é igual. O total fica guardado e aparece no '
        '"Histórico".',
  ),
  PerguntaFrequente(
    'O que é a receita na aprovação?',
    'É quanto do produto vai a cada 1.000 ou 100 litros de calda. O '
        'funcionário escreve no celular, uma para cada produto.\n'
        '1. A tela diz quanto a receita pedia para aquela calda e quanto foi '
        'gasto.\n'
        '2. Dá para escrever ou corrigir a receita antes de aprovar.\n'
        '3. A dose pedida sai dela, e aparece em "Desperdício" ao lado da que '
        'foi aplicada.',
  ),
  PerguntaFrequente(
    'Usamos dois equipamentos na mesma aplicação. Como anoto?',
    'Marque os dois, em "Nova aplicação" ou na aprovação.\n'
        '1. Aparece "Quanto cada equipamento fez". Escreva quantos hectares '
        'cada um fez e quantos litros de calda gastou ao todo.\n'
        '2. Confira a soma: ela tem que dar a área dos talhões marcados.\n'
        '3. Se ninguém sabe a divisão, marque "Não sei quanto cada um fez. Vou '
        'pôr uma calda só."',
  ),
  PerguntaFrequente(
    'O estoque do sistema não bate com o galpão. Como acerto?',
    'Contando o produto, em "Estoque".\n'
        '1. Na linha dele, toque em "Contar".\n'
        '2. Escreva "Quanto tem" e confira o dia.\n'
        '3. Leia o recado, que diz quanto falta ou sobra, e toque em "Guardar '
        'a contagem".\n'
        'Se chegou produto e ninguém anotou, use "Anotar entrada" antes. O que '
        'faltou aparece em "Desperdício".',
  ),
  PerguntaFrequente(
    'O que ainda não aprovei já baixa o estoque?',
    'Não. O que está para conferir, ou foi recusado, não entra no estoque, no '
        'desperdício nem no histórico. Só a aprovação grava.',
  ),
  PerguntaFrequente(
    'Um funcionário travou o PIN. Como libero?',
    'Dando um PIN novo.\n'
        '1. No menu, em "Ajustes", abra "Equipe", na parte "Usam o celular".\n'
        '2. Na linha da pessoa, toque em "Trocar PIN", escreva 6 números e '
        'toque em "Salvar PIN".\n'
        '3. Conte o PIN novo a ela. Os aparelhos em que ela estava pedem o PIN '
        'novo.',
  ),
  PerguntaFrequente(
    'Como dou o celular para vários funcionários?',
    'De uma vez só, em "Equipe", na parte "Equipe toda".\n'
        '1. Marque a caixa ao lado de cada pessoa.\n'
        '2. Toque em "Dar acesso ao celular", embaixo da lista.\n'
        '3. Escreva um PIN de 6 números para cada uma e toque em "Dar acesso".',
  ),
  PerguntaFrequente(
    'Como marco quem faltou ou trouxe atestado?',
    'Falta: em "Equipe", na parte "Dias e faltas".\n'
        '1. Escolha o dia e marque "Faltou" em quem faltou.\n'
        '2. Toque em "Marcar que o resto foi" e em "Salvar o dia".\n'
        'Atestado: em "Equipe toda", toque no nome da pessoa e use "Guardar '
        'atestado". O perfil mostra quantos dias ela foi, faltou e teve '
        'atestado.',
  ),
  PerguntaFrequente(
    'Como guardo uma cópia de tudo?',
    'No menu, em "Ajustes", abra "Cópia dos dados".\n'
        '1. Toque em "Baixar cópia" e espere o arquivo.\n'
        '2. Guarde fora do computador da fazenda: no Google Drive, num '
        'pendrive ou nos dois.\n'
        'Uma por mês basta. A folha, os salários, as senhas, os PINs e as fotos '
        '(dos recibos, dos atestados e do celular) não vão nela.',
  ),
];
