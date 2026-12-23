import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:caderno_fazenda/ajuda/agente_deepseek.dart';
import 'package:caderno_fazenda/ajuda/perfil_ajuda.dart';
import 'package:caderno_fazenda/campo/aprovacao_service.dart';
import 'package:caderno_fazenda/campo/autenticacao.dart';
import 'package:caderno_fazenda/campo/campo_repository.dart';
import 'package:caderno_fazenda/campo/servidor_campo.dart';
import 'package:caderno_fazenda/campo/usuario_campo.dart';
import 'package:caderno_fazenda/logs/registro_erros.dart';
import 'package:caderno_fazenda/painel_web/servidor_painel.dart';
import 'package:caderno_fazenda/repositories/inicializador_banco.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:caderno_fazenda/services/parametros_operacionais.dart';
import 'package:test/test.dart';

import '../../tool/exportar_ajuda.dart' as exportar_ajuda;

void main() {
  group('PerfilAjuda (separação e cache)', () {
    test('trabalhador e administrador têm manuais separados', () {
      final pTrab = PerfilAjuda.trabalhador.promptSistema;
      final pAdmin = PerfilAjuda.administrador.promptSistema;

      expect(pTrab, contains('MANUAL OFICIAL (TRABALHADOR)'));
      expect(pTrab, contains('Ajuda - Entrar e PIN'));
      expect(pTrab, contains('Corrigir e enviar de novo'));
      expect(pTrab, isNot(contains('Cadastrar e usar')));
      expect(pTrab, isNot(contains('Aprovações do campo')));
      expect(pTrab, isNot(contains('Aprovar mesmo assim')));

      expect(pAdmin, contains('MANUAL OFICIAL (ADMINISTRADOR)'));
      expect(pAdmin, contains('Cadastrar e usar'));
      expect(pAdmin, contains('Aprovações do campo'));
      expect(pAdmin, contains('Aprovar mesmo assim'));
      expect(pAdmin, isNot(contains('MANUAL OFICIAL (TRABALHADOR)')));
    });

    test('promptSistema é idêntico entre chamadas (cache hit estável)', () {
      expect(
        PerfilAjuda.trabalhador.promptSistema,
        equals(PerfilAjuda.trabalhador.promptSistema),
      );
      expect(
        PerfilAjuda.administrador.promptSistema,
        equals(PerfilAjuda.administrador.promptSistema),
      );
    });

    test('instruções e FAQs têm texto puro, few-shot, novas perguntas e isolamento', () {
      final instTrab = PerfilAjuda.trabalhador.instrucaoSistema;
      final instAdmin = PerfilAjuda.administrador.instrucaoSistema;

      // Isolamento rigoroso no texto do trabalhador.
      for (final proibido in [
        'Cadastrar e usar',
        'Aprovações do campo',
        'Aprovar mesmo assim',
        'Folha',
        'Despesas',
      ]) {
        expect(instTrab, isNot(contains(proibido)));
        for (final faq in PerfilAjuda.trabalhador.faqOffline) {
          expect(faq.pergunta, isNot(contains(proibido)));
          expect(faq.resposta, isNot(contains(proibido)));
        }
      }

      // Sem Markdown nas instruções e FAQs (exibidos via textContent).
      for (final trecho in [
        instTrab,
        instAdmin,
        for (final f in PerfilAjuda.trabalhador.faqOffline) ...[
          f.pergunta,
          f.resposta,
        ],
        for (final f in PerfilAjuda.administrador.faqOffline) ...[
          f.pergunta,
          f.resposta,
        ],
      ]) {
        expect(trecho, isNot(contains('**')));
        expect(trecho, isNot(contains('__')));
        expect(trecho, isNot(contains('##')));
        expect(trecho, isNot(contains('`')));
        expect(trecho, isNot(contains('[[')));
        expect(trecho, isNot(contains(']]')));
      }

      // Glossário rural e exemplos few-shot presentes e alinhados às telas reais.
      expect(instTrab, contains('Glossário da roça'));
      expect(instTrab, contains('Outra pessoa'));
      expect(instTrab, contains('desbrota'));
      expect(
        instTrab,
        contains(
          'Em "O que você fez?", toque em "Desbrota", na parte "Tratos '
          'culturais"',
        ),
      );
      expect(instTrab, contains('dois talhões'));
      expect(instTrab, contains('Lançar o mesmo serviço em outro talhão'));
      expect(instTrab, contains('Não posso recomendar produto'));

      expect(instAdmin, contains('Novo serviço'));
      expect(instAdmin, contains('Cadastrar serviço'));
      expect(instAdmin, contains('Conta a produção em (opcional)'));
      expect(instAdmin, contains('calda'));
      expect(instAdmin, contains('nunca deve ser aberto para a internet'));
      expect(instAdmin, contains('Não posso informar salários'));

      // Novas FAQs pedidas no B5.
      final perguntasTrab = PerfilAjuda.trabalhador.faqOffline
          .map((f) => f.pergunta)
          .toList();
      expect(perguntasTrab, contains('Como lanço a desbrota da turma?'));
      expect(perguntasTrab, contains('Errei a quantidade de uma pessoa'));
      expect(perguntasTrab, contains('Fiz o mesmo serviço em dois talhões'));

      final perguntasAdmin = PerfilAjuda.administrador.faqOffline
          .map((f) => f.pergunta)
          .toList();
      expect(perguntasAdmin, contains('Como cadastro um tipo de serviço?'));
      expect(
        perguntasAdmin,
        contains('Como corrijo a produção antes de aprovar?'),
      );

      final faqCopia = PerfilAjuda.administrador.faqOffline.firstWhere(
        (f) => f.pergunta.contains('cópia'),
      );
      expect(faqCopia.resposta, contains('Baixar cópia'));
      expect(faqCopia.resposta, contains('Uma por mês'));

      // As perguntas aparecem na tela: nada de nome de programa, de arquivo
      // nem de comando.
      for (final faq in [
        ...PerfilAjuda.trabalhador.faqOffline,
        ...PerfilAjuda.administrador.faqOffline,
      ]) {
        expect(
          '${faq.pergunta} ${faq.resposta}',
          isNot(
            matches(
              RegExp(
                r'--dominio|127\.0|bin/|\.dart|\.env|/campo|Caddy|HTTPS|API',
              ),
            ),
          ),
          reason: faq.pergunta,
        );
      }

      final faqDoisTalhoes = PerfilAjuda.trabalhador.faqOffline.firstWhere(
        (f) => f.pergunta == 'Fiz o mesmo serviço em dois talhões',
      );
      expect(faqDoisTalhoes.resposta, contains('somem'));
      expect(
        faqDoisTalhoes.resposta,
        contains('Lançar o mesmo serviço em outro talhão'),
      );

      final faqAprovar = PerfilAjuda.administrador.faqOffline.firstWhere(
        (f) => f.pergunta == 'Por que o botão de aprovar não libera?',
      );
      expect(faqAprovar.resposta, isNot(contains('exceto nome de pessoa')));
      expect(faqAprovar.resposta, contains('Outra pessoa'));
      expect(
        faqAprovar.resposta,
        contains('somente em serviços que usam produto'),
      );

      final faqCadastroServico = PerfilAjuda.administrador.faqOffline
          .firstWhere((f) => f.pergunta == 'Como cadastro um tipo de serviço?');
      expect(
        faqCadastroServico.resposta,
        contains('Conta a produção em (opcional)'),
      );
      expect(faqCadastroServico.resposta, contains('Cadastrar serviço'));

      final faqMesmoAssim = PerfilAjuda.administrador.faqOffline.firstWhere(
        (f) => f.pergunta == 'Quando aparece "Aprovar mesmo assim"?',
      );
      expect(faqMesmoAssim.resposta, contains('"Conferi"'));
    });

    test('manuais exportados não têm prompts duplicados, termos obsoletos nem vazamento', () {
      final mTrab = PerfilAjuda.trabalhador.manual;
      final mAdmin = PerfilAjuda.administrador.manual;

      for (final manual in [mTrab, mAdmin]) {
        expect(manual, isNot(contains('## Instrução do sistema')));
        expect(manual, isNot(contains('## O que fica FORA desta base')));
        expect(manual, isNot(contains('## Atualização SystemAgro')));
        expect(manual, isNot(contains('---\n\n---')));
        expect(manual, isNot(contains('\n\n\n')));
        expect(manual, isNot(contains('[[')));
        expect(manual, isNot(contains(']]')));

        for (final obsoleto in [
          'Caderno de Campo',
          'Nova · Meus · Sair',
          '4. Quem aplicou',
          '1. Onde aplicou',
          'nunca deve ser colocado na internet',
          'observação da aplicação',
          'Veja Ajuda - ',
          'Veja Admin Ajuda - ',
          'em Ajuda - ',
          'em Admin Ajuda - ',
          'do Admin Ajuda - ',
          'Resposta pronta:',
          'Esta pasta guarda',
          'Esta nota também serve',
          'Quem vai usar?',
          'placa verde',
          'Menu "Mais"',
          'Salvar cópia (CSV)',
          'Com sinal:',
        ]) {
          expect(
            manual,
            isNot(contains(obsoleto)),
            reason: 'Termo obsoleto encontrado: $obsoleto',
          );
        }
      }

      for (final proibidoTrab in [
        '/aprovacoes',
        'Folha de pagamento',
        'Despesas',
        'AWS',
        'aws',
        'folha',
        'despesas',
      ]) {
        expect(
          mTrab,
          isNot(contains(proibidoTrab)),
          reason: 'Termo interno vazou no manual do trabalhador: $proibidoTrab',
        );
      }

      expect(mAdmin, contains('Bem-vindo ao sistema AgroGestor'));
      expect(mAdmin, contains('lado esquerdo'));
      expect(mAdmin, contains('Cópia dos dados'));
      expect(mAdmin, contains('nunca** deve ser aberto para a internet'));
      expect(mAdmin, contains('somente em serviços que usam produto'));
      expect(mAdmin, contains('Cadastrar na equipe'));
      expect(mAdmin, contains('Cadastrar "<nome>" na equipe'));
      expect(mAdmin, isNot(contains('AWS')));
      expect(mAdmin, isNot(contains('bin/painel.dart')));
      expect(mAdmin, isNot(contains('--dominio')));
    });
  });

  group('limparRespostaAjuda e limparNotaObsidian', () {
    test('limparRespostaAjuda remove think, wikilinks e Markdown preservando números', () {
      const bruto = '''
<think>
Vou pensar antes de responder.
</think>
### Como lançar
Use **Produto** e confira a __medida__ (`1,5 L`).
Veja [[Ajuda - Conferir e enviar|Conferir e enviar]] ou [[Ajuda - Sem sinal e fila]].

- Primeiro passo: confira 2 * 3 tanques
* Segundo passo: 1,5 L no total
1. Toque em "Conferir antes de enviar"


2. Toque em "Está certo, enviar"
''';

      final limpo = limparRespostaAjuda(bruto);
      expect(limpo, isNot(contains('<think')));
      expect(limpo, isNot(contains('</think')));
      expect(limpo, isNot(contains('Vou pensar')));
      expect(limpo, isNot(contains('###')));
      expect(limpo, isNot(contains('**')));
      expect(limpo, isNot(contains('__')));
      expect(limpo, isNot(contains('`')));
      expect(limpo, isNot(contains('[[')));
      expect(limpo, isNot(contains(']]')));

      expect(limpo, contains('Como lançar'));
      expect(limpo, contains('Use Produto e confira a medida (1,5 L).'));
      expect(
        limpo,
        contains('Veja Conferir e enviar ou Ajuda - Sem sinal e fila.'),
      );
      expect(limpo, contains('• Primeiro passo: confira 2 * 3 tanques'));
      expect(limpo, contains('• Segundo passo: 1,5 L no total'));
      expect(limpo, contains('1. Toque em "Conferir antes de enviar"'));
      expect(limpo, contains('2. Toque em "Está certo, enviar"'));
      expect(limpo, isNot(contains('\n\n\n')));
    });

    test('limparRespostaAjuda remove tag think aberta truncada no fim', () {
      const bruto = 'Resposta curta.\n<THINK>raciocínio cortado no meio';
      expect(limparRespostaAjuda(bruto), 'Resposta curta.');
    });

    test('limparNotaObsidian remove frontmatter e seções meta, converte wikilinks e callouts', () {
      const nota = '''---
projeto: SystemAgro
autor: equipe
---
# Ajuda - Teste

> [!important] Atenção
> Não compartilhe seu PIN.

Texto com [[Nota A|Rótulo A]] e [[Nota B]].

## Instrução do sistema
Texto interno que não deve repetir no manual.

## Mapa da rede de ajuda
- [[Nota A]]

## O que fica FORA desta base
- Nunca coloque senhas ou chaves de API.

## Atualização SystemAgro
- [[Nota C]]
- [[Nota D]]

## Ligações
- [[Ajuda - Índice do trabalhador]]
''';

      final limpo = exportar_ajuda.limparNotaObsidian(nota);
      expect(limpo, isNot(contains('projeto: SystemAgro')));
      expect(limpo, isNot(contains('## Instrução do sistema')));
      expect(limpo, isNot(contains('## Mapa da rede de ajuda')));
      expect(limpo, isNot(contains('## Atualização SystemAgro')));
      expect(limpo, isNot(contains('## Ligações')));
      expect(limpo, isNot(contains('[!important]')));
      expect(limpo, isNot(contains('[[')));
      expect(limpo, isNot(contains(']]')));

      expect(limpo, contains('# Ajuda - Teste'));
      expect(limpo, contains('Atenção\nNão compartilhe seu PIN.'));
      expect(limpo, contains('Texto com Rótulo A e Nota B.'));
      expect(limpo, isNot(contains('## O que fica FORA desta base')));
      expect(limpo, isNot(contains('Nunca coloque senhas ou chaves de API.')));
      expect(limpo, isNot(contains('\n\n\n')));
    });

    test('limparRespostaAjuda limpa links, blockquote, tabela e itálico com _ preservando snake_case', () {
      const bruto = '''
> Dica rápida: veja [o guia](https://exemplo.test/guia) com _atenção_ e use o identificador desbrota_producao.

| Serviço | Medida |
| --- | --- |
| Desbrota | plantas |
| Colheita | medidas |
''';

      final limpo = limparRespostaAjuda(bruto);
      expect(limpo, isNot(contains('](')));
      expect(limpo, isNot(contains('https://')));
      expect(limpo, isNot(contains('> ')));
      expect(limpo, isNot(contains('|')));
      expect(limpo, isNot(contains('_atenção_')));
      expect(limpo, contains('Dica rápida: veja o guia com atenção'));
      expect(limpo, contains('desbrota_producao'));
      expect(limpo, contains('Serviço: Medida'));
      expect(limpo, contains('Desbrota: plantas'));
      expect(limpo, contains('Colheita: medidas'));
    });

    test('limparRespostaAjuda trata negrito com itálico aninhado, tabela sem barras externas, tachado e HTML comum', () {
      const bruto = '''
**Use *Produto* aqui** e ~~ignore isto~~ com <b>atenção</b>.<br>Confira se choveu em < 3 horas (a < b).

Serviço | Medida
--- | ---
Desbrota | plantas
Colheita | medidas
''';

      final limpo = limparRespostaAjuda(bruto);
      expect(limpo, isNot(contains('**')));
      expect(limpo, isNot(contains('*Produto*')));
      expect(limpo, isNot(contains('~~')));
      expect(limpo, isNot(contains('<b>')));
      expect(limpo, isNot(contains('</b>')));
      expect(limpo, isNot(contains('<br>')));
      expect(limpo, isNot(contains('|')));
      expect(limpo, contains('Use Produto aqui e ignore isto com atenção.'));
      expect(limpo, contains('Confira se choveu em < 3 horas (a < b).'));
      expect(limpo, contains('Serviço: Medida'));
      expect(limpo, contains('Desbrota: plantas'));
      expect(limpo, contains('Colheita: medidas'));
    });

    test('limparNotaObsidian remove seções meta com sufixo e normaliza separadores duplicados', () {
      const nota = '''
# Nota

---

---

## Instrução do sistema (base do prompt para a DeepSeek)
Prompt antigo conflitante.

## Atualização SystemAgro (20/12/2026)
- [[Nota X]]

## Conteúdo válido
Texto útil.

---

---
''';

      final limpo = exportar_ajuda.limparNotaObsidian(nota);
      expect(limpo, isNot(contains('Instrução do sistema')));
      expect(limpo, isNot(contains('Prompt antigo conflitante')));
      expect(limpo, isNot(contains('Atualização SystemAgro')));
      expect(limpo, isNot(contains('---\n\n---')));
      expect(limpo, endsWith('Texto útil.'));
    });

    test('limparNotaObsidian mantém Atualização SystemAgro com prosa útil', () {
      const nota = '''
# Nota

## Atualização SystemAgro
Agora o trabalhador pode lançar desbrota sem quantidade.
- [[Nota X]]
''';

      final limpo = exportar_ajuda.limparNotaObsidian(nota);
      expect(limpo, contains('## Atualização SystemAgro'));
      expect(
        limpo,
        contains('Agora o trabalhador pode lançar desbrota sem quantidade.'),
      );
      expect(limpo, isNot(contains('[[')));
    });
  });

  group('AgenteAjuda (DeepSeek)', () {
    test('sem chave devolve fallback adequado para cada perfil', () async {
      final agente = AgenteAjuda.semChave();
      expect(agente.ativo, isFalse);

      final trab = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: 'Como entro?',
        chaveUsuario: 't1',
      );
      expect(trab.usouIa, isFalse);
      expect(trab.aviso, 'sem_chave');
      expect(trab.texto, contains('administrador'));

      final admin = await agente.responder(
        perfil: PerfilAjuda.administrador,
        pergunta: 'Como aprovo?',
        chaveUsuario: 'a1',
      );
      expect(admin.usouIa, isFalse);
      expect(admin.aviso, 'sem_chave');
      expect(admin.texto, isNot(contains('fale com o administrador')));
    });

    test('envia payload DeepSeek correto e detecta cache hit', () async {
      Uri? urlUsada;
      Map<String, String>? headersUsados;
      Map<String, Object?>? corpoUsado;

      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (url, headers, corpo) async {
          urlUsada = url;
          headersUsados = headers;
          corpoUsado = jsonDecode(corpo) as Map<String, Object?>;
          return RespOkDeepSeek.ok(
            'Toque em "Está certo, enviar".',
            cacheHitTokens: 3200,
          );
        },
      );

      final r = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: 'Como envio a anotação?',
        chaveUsuario: 'trab-1',
        historico: const [
          MensagemHistoricoAjuda('user', 'oi 1'),
          MensagemHistoricoAjuda('assistant', 'ola 1'),
          MensagemHistoricoAjuda('user', 'oi 2'),
          MensagemHistoricoAjuda('assistant', 'ola 2'),
          MensagemHistoricoAjuda('user', 'oi 3'),
          MensagemHistoricoAjuda('assistant', 'ola 3'),
        ],
      );

      expect(r.usouIa, isTrue);
      expect(r.cacheHit, isTrue);
      expect(r.texto, 'Toque em "Está certo, enviar".');
      expect(urlUsada.toString(), endpointDeepSeekPadrao);
      expect(headersUsados?['Authorization'], 'Bearer sk-teste-falso-1234');
      expect(corpoUsado?['model'], modeloDeepSeekPadrao);
      expect(corpoUsado?['stream'], isFalse);
      expect(corpoUsado?['max_tokens'], 700);
      expect(corpoUsado?['temperature'], 0.15);
      expect(corpoUsado?.containsKey('user'), isFalse);

      final msgs = (corpoUsado!['messages'] as List).cast<Map>();
      // system + últimas 4 do histórico + pergunta atual = 6 mensagens
      expect(msgs, hasLength(6));
      expect(msgs.first['role'], 'system');
      expect(msgs.first['content'], PerfilAjuda.trabalhador.promptSistema);
      expect(msgs[1]['content'], 'oi 2');
      expect(msgs.last['role'], 'user');
      expect(msgs.last['content'], 'Como envio a anotação?');
    });

    test('envia contextoTela sanitizado apenas na mensagem user e limpa saída IA', () async {
      Map<String, Object?>? corpoUsado;
      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, corpo) async {
          corpoUsado = jsonDecode(corpo) as Map<String, Object?>;
          return RespOkDeepSeek.ok(
            '<think>analisando</think>Toque em **"Conferir antes de enviar"**.',
          );
        },
      );

      final telaLonga = '  Nova\n\nserviço   ${'x' * 100}';
      final r = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: 'Como salvo?',
        chaveUsuario: 'trab-ctx',
        contextoTela: telaLonga,
      );

      expect(r.usouIa, isTrue);
      expect(r.texto, 'Toque em "Conferir antes de enviar".');

      final msgs = (corpoUsado!['messages'] as List).cast<Map>();
      // System permanece byte a byte idêntico para preservar cache hit.
      expect(
        msgs.first['content'],
        equals(PerfilAjuda.trabalhador.promptSistema),
      );
      expect(msgs.first['content'], isNot(contains('Tela atual:')));

      final userMsg = msgs.last['content'] as String;
      expect(userMsg, startsWith('[Tela atual: Nova serviço '));
      expect(userMsg, endsWith(']\nComo salvo?'));
      final trechoTela = userMsg.substring(
        '[Tela atual: '.length,
        userMsg.indexOf(']\n'),
      );
      expect(trechoTela.length, lessThanOrEqualTo(tamanhoMaximoContextoTela));
    });

    test(
      'traduz slugs de contextoTela para português simples na mensagem user',
      () async {
        final recebidas = <String>[];
        final agente = AgenteAjuda(
          configuracao: ConfiguracaoDeepSeek(
            apiKey: 'sk-teste-falso-1234',
            endpoint: Uri.parse(endpointDeepSeekPadrao),
          ),
          enviarPost: (_, _, corpo) async {
            final mapa = jsonDecode(corpo) as Map<String, Object?>;
            final msgs = (mapa['messages'] as List).cast<Map>();
            recebidas.add(msgs.last['content'] as String);
            return RespOkDeepSeek.ok('Ok.');
          },
        );

        await agente.responder(
          perfil: PerfilAjuda.trabalhador,
          pergunta: 'Como anoto?',
          chaveUsuario: 't-slug',
          contextoTela: 'desbrota_producao',
        );
        await agente.responder(
          perfil: PerfilAjuda.administrador,
          pergunta: 'Como cadastro?',
          chaveUsuario: 'a-slug',
          contextoTela: 'cadastros_campo',
        );
        await agente.responder(
          perfil: PerfilAjuda.administrador,
          pergunta: 'Como aprovo?',
          chaveUsuario: 'a-slug',
          contextoTela: 'fila_aprovacoes',
        );

        expect(
          recebidas[0],
          '[Tela atual: tela de anotar desbrota com contagem de produção]\nComo anoto?',
        );
        expect(
          recebidas[1],
          '[Tela atual: parte Cadastros da tela Aprovações do campo]\nComo cadastro?',
        );
        expect(
          recebidas[2],
          '[Tela atual: parte Aprovações da tela Aprovações do campo]\nComo aprovo?',
        );
      },
    );

    test('não expõe reasoning_content quando content vier vazio e devolve resposta_vazia', () async {
      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, _) async => RespostaHttpAjuda(
          200,
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': '',
                  'reasoning_content': 'pensamento secreto interno',
                },
              },
            ],
          }),
        ),
      );

      final r = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: 'Como entro?',
        chaveUsuario: 't-vazio',
      );
      expect(r.usouIa, isFalse);
      expect(r.aviso, 'resposta_vazia');
      expect(r.texto, isNot(contains('pensamento secreto')));
    });

    test('registra erro HTTP e exceção de parse no RegistroErros sem vazar segredos', () async {
      final tempDir = Directory.systemTemp.createTempSync('ajuda_log_test_');
      final caminhoAnterior = RegistroErros.caminho;
      final caminhoLog = '${tempDir.path}/erros.log';
      RegistroErros.caminho = caminhoLog;
      addTearDown(() {
        RegistroErros.caminho = caminhoAnterior;
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      const chave = 'sk-segredo-log-nunca-vazar-12345';
      const pergunta = 'Minha duvida privada XYZ';
      final agenteHttp = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: chave,
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, _) async =>
            const RespostaHttpAjuda(502, 'erro com $chave'),
      );
      final rHttp = await agenteHttp.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: pergunta,
        chaveUsuario: 't-log-1',
      );
      expect(rHttp.aviso, 'http_502');

      final agenteJson = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: chave,
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, _) async =>
            const RespostaHttpAjuda(200, '{json-quebrado-$chave'),
      );
      final rJson = await agenteJson.responder(
        perfil: PerfilAjuda.administrador,
        pergunta: pergunta,
        chaveUsuario: 'a-log-1',
      );
      expect(rJson.aviso, 'erro_rede');

      final log = File(caminhoLog).readAsStringSync();
      expect(log, contains('agente ajuda deepseek'));
      expect(log, contains('http_502'));
      expect(log, contains('FormatException'));
      expect(log, isNot(contains(chave)));
      expect(log, isNot(contains(pergunta)));
      expect(log, isNot(contains('MANUAL OFICIAL')));
    });

    test('valida pergunta vazia e pergunta longa demais', () async {
      final agente = AgenteAjuda.semChave();
      await expectLater(
        agente.responder(
          perfil: PerfilAjuda.trabalhador,
          pergunta: '   ',
          chaveUsuario: 't1',
        ),
        throwsFormatException,
      );
      await expectLater(
        agente.responder(
          perfil: PerfilAjuda.trabalhador,
          pergunta: 'a' * (tamanhoMaximoPergunta + 1),
          chaveUsuario: 't1',
        ),
        throwsFormatException,
      );
    });

    test('trata erro HTTP e timeout sem vazar chave ou corpo cru', () async {
      const chave = 'sk-segredo-nunca-vazar-9999';
      final erroHttp = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: chave,
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, _) async =>
            const RespostaHttpAjuda(500, 'stacktrace com $chave'),
      );
      final r1 = await erroHttp.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: 'Teste erro?',
        chaveUsuario: 't1',
      );
      expect(r1.usouIa, isFalse);
      expect(r1.aviso, 'http_500');
      expect(r1.texto, isNot(contains(chave)));
      expect(r1.texto, isNot(contains('stacktrace')));

      final lento = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: chave,
          endpoint: Uri.parse(endpointDeepSeekPadrao),
          timeout: const Duration(milliseconds: 20),
        ),
        enviarPost: (_, _, _) async {
          await Future<void>.delayed(const Duration(milliseconds: 120));
          return RespOkDeepSeek.ok('tarde demais');
        },
      );
      final r2 = await lento.responder(
        perfil: PerfilAjuda.administrador,
        pergunta: 'Teste timeout?',
        chaveUsuario: 'a1',
      );
      expect(r2.usouIa, isFalse);
      expect(r2.aviso, 'timeout');
    });

    test('limita chamadas por minuto por perfil/usuário', () async {
      var relogio = DateTime(2026, 12, 19, 10, 0);
      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        agora: () => relogio,
        limitePorMinuto: 2,
        enviarPost: (_, _, _) async => RespOkDeepSeek.ok('ok'),
      );

      final r1 = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: '1?',
        chaveUsuario: 'u1',
      );
      final r2 = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: '2?',
        chaveUsuario: 'u1',
      );
      final r3 = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: '3?',
        chaveUsuario: 'u1',
      );
      // Outro usuário/perfil continua livre.
      final rAdmin = await agente.responder(
        perfil: PerfilAjuda.administrador,
        pergunta: 'admin?',
        chaveUsuario: 'u1',
      );

      expect(r1.usouIa, isTrue);
      expect(r2.usouIa, isTrue);
      expect(r3.usouIa, isFalse);
      expect(r3.aviso, 'limite');
      expect(rAdmin.usouIa, isTrue);

      relogio = relogio.add(const Duration(minutes: 2));
      final r4 = await agente.responder(
        perfil: PerfilAjuda.trabalhador,
        pergunta: '4?',
        chaveUsuario: 'u1',
      );
      expect(r4.usouIa, isTrue);
    });
  });

  group('Separação nas rotas do ServidorCampo', () {
    late ServidorCampo servidor;
    late UsuarioCampo trab;
    late UsuarioCampo admin;
    late List<String> promptsRecebidos;

    setUp(() async {
      promptsRecebidos = [];
      final repos = Repositorios.memoria();
      final campo = CampoRepositoryMemoria();
      final auth = Autenticacao(
        campo,
        chaveAssinatura: 'chave-de-teste-com-mais-de-16',
        voltas: 10,
      );
      final aprovacao = AprovacaoService(
        campo,
        repos,
        parametros: () =>
            ParametrosOperacionais(toleranciaSobredosePercentual: 10),
      );
      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, corpo) async {
          final mapa = jsonDecode(corpo) as Map<String, Object?>;
          final msgs = (mapa['messages'] as List).cast<Map>();
          promptsRecebidos.add(msgs.first['content'] as String);
          return RespOkDeepSeek.ok('Resposta de teste');
        },
      );
      trab = await auth.criarUsuario(
        nome: 'Zé',
        papel: PapelUsuario.trabalhador,
        segredo: '123456',
      );
      admin = await auth.criarUsuario(
        nome: 'Chefe',
        papel: PapelUsuario.administrador,
        segredo: 'senha-forte',
      );
      servidor = ServidorCampo(
        repos,
        campo,
        auth,
        aprovacao,
        agenteAjuda: agente,
      );
    });

    Future<String> entrar(int id, String segredo) async {
      final r = await servidor.responder(
        PedidoCampo(
          'POST',
          '/api/entrar',
          corpo: jsonEncode({'usuarioId': id, 'segredo': segredo}),
        ),
      );
      expect(r.status, 200);
      return r.novaSessao!;
    }

    test(
      'bloqueia sem sessão, separa trabalhador de admin e serve abas',
      () async {
        final paginaCel = await servidor.responder(
          const PedidoCampo('GET', '/'),
        );
        expect(paginaCel.texto, contains('id="tela-ajuda"'));
        expect(paginaCel.texto, contains('data-tela="tela-ajuda"'));

        final paginaAdmin = await servidor.responder(
          const PedidoCampo('GET', '/aprovacoes'),
        );
        expect(paginaAdmin.texto, contains('id="aba-ajuda"'));
        expect(paginaAdmin.texto, contains('id="form-admin-ajuda"'));

        final semSessaoInfo = await servidor.responder(
          const PedidoCampo('GET', '/api/ajuda/info'),
        );
        final semSessaoPost = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/ajuda',
            corpo: jsonEncode({'pergunta': 'oi'}),
          ),
        );
        expect(semSessaoInfo.status, 401);
        expect(semSessaoPost.status, 401);

        final sTrab = await entrar(trab.id!, '123456');
        final sAdmin = await entrar(admin.id!, 'senha-forte');

        // Trabalhador acessa só perfil trabalhador e toma 403 no admin.
        final infoTrab = await servidor.responder(
          PedidoCampo('GET', '/api/ajuda/info', sessao: sTrab),
        );
        expect(infoTrab.status, 200);
        expect((infoTrab.json as Map)['perfil'], 'trabalhador');

        final negadoInfo = await servidor.responder(
          PedidoCampo('GET', '/api/admin/ajuda/info', sessao: sTrab),
        );
        final negadoPost = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/admin/ajuda',
            sessao: sTrab,
            corpo: jsonEncode({'pergunta': 'como aprovo?'}),
          ),
        );
        expect(negadoInfo.status, 403);
        expect(negadoPost.status, 403);

        final respTrab = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/ajuda',
            sessao: sTrab,
            corpo: jsonEncode({'pergunta': 'como uso Outro?'}),
          ),
        );
        expect(respTrab.status, 200);
        expect((respTrab.json as Map)['perfil'], 'trabalhador');
        expect(
          promptsRecebidos.last,
          equals(PerfilAjuda.trabalhador.promptSistema),
        );

        // Admin na rota /api/admin/ajuda recebe perfil administrador.
        final respAdmin = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/admin/ajuda',
            sessao: sAdmin,
            corpo: jsonEncode({'pergunta': 'como resolvo caixa amarela?'}),
          ),
        );
        expect(respAdmin.status, 200);
        expect((respAdmin.json as Map)['perfil'], 'administrador');
        expect(
          promptsRecebidos.last,
          equals(PerfilAjuda.administrador.promptSistema),
        );

        // Mesmo um admin chamando /api/ajuda (rota do celular) recebe só o
        // perfil trabalhador.
        final adminNaRotaCel = await servidor.responder(
          PedidoCampo(
            'POST',
            '/api/ajuda',
            sessao: sAdmin,
            corpo: jsonEncode({'pergunta': 'onde fica Meus?'}),
          ),
        );
        expect(adminNaRotaCel.status, 200);
        expect((adminNaRotaCel.json as Map)['perfil'], 'trabalhador');
        expect(
          promptsRecebidos.last,
          equals(PerfilAjuda.trabalhador.promptSistema),
        );
      },
    );
  });

  group('Aba e rota de ajuda no Painel do escritório', () {
    late ServidorPainel painel;
    late HttpClient cliente;
    late List<String> promptsRecebidos;

    setUp(() async {
      promptsRecebidos = [];
      final repos = Repositorios.memoria();
      final statusBanco = ResultadoInicializacaoBanco(
        repositorios: repos,
        modo: ModoConexaoBanco.mysqlOfflineFallback,
        mensagemStatus: 'Teste em memória',
        instrucaoReconexao: '',
      );
      final agente = AgenteAjuda(
        configuracao: ConfiguracaoDeepSeek(
          apiKey: 'sk-teste-falso-1234',
          endpoint: Uri.parse(endpointDeepSeekPadrao),
        ),
        enviarPost: (_, _, corpo) async {
          final mapa = jsonDecode(corpo) as Map<String, Object?>;
          final msgs = (mapa['messages'] as List).cast<Map>();
          promptsRecebidos.add(msgs.first['content'] as String);
          return RespOkDeepSeek.ok('Use a aba Cadastros.');
        },
      );
      painel = ServidorPainel(statusBanco, agenteAjuda: agente);
      await painel.iniciar(porta: 0);
      cliente = HttpClient();
    });

    tearDown(() async {
      cliente.close(force: true);
      await painel.fechar();
    });

    test(
      'serve aba Ajuda e POST /api/ajuda usa perfil administrador',
      () async {
        final base = Uri.parse(painel.url!);
        final htmlReq = await cliente.getUrl(
          base.replace(queryParameters: {'aba': 'ajuda'}),
        );
        final htmlRes = await htmlReq.close();
        final html = await utf8.decoder.bind(htmlRes).join();
        expect(htmlRes.statusCode, 200);
        expect(html, contains('<h1>Ajuda</h1>'));
        expect(html, contains('id="form-painel-ajuda"'));
        expect(
          html,
          contains('Ele responde pelo manual do administrador.'),
          reason: 'com a chave, quem responde é o assistente',
        );

        final infoReq = await cliente.getUrl(base.resolve('/api/ajuda/info'));
        final infoRes = await infoReq.close();
        final info = jsonDecode(await utf8.decoder.bind(infoRes).join()) as Map;
        expect(infoRes.statusCode, 200);
        expect(info['perfil'], 'administrador');
        expect(info['ativo'], isTrue);

        final postReq = await cliente.postUrl(base.resolve('/api/ajuda'));
        postReq.headers.contentType = ContentType.json;
        postReq.write(jsonEncode({'pergunta': 'Como libero PIN?'}));
        final postRes = await postReq.close();
        final corpo =
            jsonDecode(await utf8.decoder.bind(postRes).join()) as Map;
        expect(postRes.statusCode, 200);
        expect(corpo['perfil'], 'administrador');
        expect(corpo['resposta'], 'Use a aba Cadastros.');
        expect(
          promptsRecebidos.single,
          equals(PerfilAjuda.administrador.promptSistema),
        );

        // Pedido vindo de outro site continua bloqueado com 403.
        final csrfReq = await cliente.postUrl(base.resolve('/api/ajuda'));
        csrfReq.headers
          ..contentType = ContentType.json
          ..set('origin', 'https://outro-site.example');
        csrfReq.write(jsonEncode({'pergunta': 'teste'}));
        final csrfRes = await csrfReq.close();
        await csrfRes.drain<void>();
        expect(csrfRes.statusCode, 403);
      },
    );
  });
}

class RespOkDeepSeek {
  static RespostaHttpAjuda ok(String conteudo, {int cacheHitTokens = 0}) {
    return RespostaHttpAjuda(
      200,
      jsonEncode({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': conteudo},
          },
        ],
        'usage': {'prompt_cache_hit_tokens': cacheHitTokens},
      }),
    );
  }
}
