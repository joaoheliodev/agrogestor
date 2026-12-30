import 'package:caderno_fazenda/models/insumo.dart';
import 'package:caderno_fazenda/painel_web/telas/tela_preco.dart';
import 'package:caderno_fazenda/preco/preco_insumo.dart';
import 'package:caderno_fazenda/repositories/repositorios.dart';
import 'package:test/test.dart';

import '../preco/cenario_preco.dart';
import 'painel_de_teste.dart';

/// A aba **Preço**: escrever o preço dos produtos e ver o gasto dos talhões.
void main() {
  const tela = '/?aba=preco&safra=todas';
  late Repositorios repos;
  late PainelDeTeste painel;
  late CenarioPreco fazenda;

  setUp(() async {
    repos = Repositorios.memoria();
    fazenda = await CenarioPreco.criar(repos);
    painel = await PainelDeTeste.ligar(repos);
  });

  tearDown(() => painel.desligar());

  String campo(Insumo insumo, String medida) => 'preco_${insumo.id}_$medida';

  /// O que o navegador manda: o que a tela mostrava e o que a pessoa escreveu.
  Map<String, Object> mudou(String campo, String para, {String de = ''}) => {
    'era_$campo': de,
    campo: para,
  };

  Future<void> umaAplicacao() => fazenda.aplicou(
    {fazenda.fungicida: (0.5, litros), fazenda.adubo: (200, quilos)},
    talhoes: [fazenda.morro, fazenda.baixada],
  );

  test('sem aplicação nenhuma já dá para escrever o preço', () async {
    final html = await painel.abrir(tela);
    expect(html, contains('Nenhuma aplicação nesta escolha'));
    final id = fazenda.novo.id;
    // Ninguém sabe ainda se o produto é em litro ou em quilo.
    expect(html, contains('name="preco_$id"'));
    expect(html, contains('name="medida_$id"'));

    final ida = await painel.mandar('precos', {
      ...mudou('preco_$id', '12,5'),
      'medida_$id': 'kg',
    });
    expect(ida.queryParameters['ok'], 'Preço salvo: Produto Novo.');
    expect(await repos.precos.listar(), {
      (insumoId: id!, unidade: quilos): 12.5,
    });
    // Agora a medida é a que a pessoa escolheu.
    final depois = await painel.abrir(tela);
    expect(depois, contains('name="preco_${id}_kg" value="12,50"'));
    expect(depois, isNot(contains('name="medida_$id"')));
  });

  test('do preço ao gasto de cada talhão', () async {
    await umaAplicacao();
    final antes = await painel.abrir(tela);
    expect(antes, contains('Escreva o preço dos produtos para ver o gasto'));
    expect(antes, contains('usou 6,25 L</small>'));
    expect(antes, contains('usou 2.500 kg</small>'));
    expect(antes, isNot(contains('<tfoot>')));

    var ida = await painel.mandar(
      'precos',
      mudou(campo(fazenda.fungicida, 'L'), '100'),
    );
    final meio = await painel.abrir(ida.toString());
    expect(meio, contains('Falta o preço de 1 produto'));
    expect(meio, contains('falta 1 preço'));
    expect(meio, contains('<strong>R\$ 500,00</strong>'));
    expect(meio, contains('sem os produtos que estão sem preço'));

    ida = await painel.mandar(
      'precos',
      mudou(campo(fazenda.adubo, 'kg'), 'R\$ 2,345'),
    );
    final fim = await painel.abrir(ida.toString());
    expect(fim, isNot(contains('Falta o preço')));
    expect(fim, contains('<strong>R\$ 5.190,00</strong>'));
    expect(fim, contains('<strong>R\$ 1.297,50</strong>'));
    expect(fim, contains('R\$ 519,00 por ha'));
    expect(fim, contains('Adubo Verde: 2.000 kg, R\$ 4.690,00'));
    // O total de baixo e o que cada produto custou.
    expect(fim, contains('<strong>R\$ 6.487,50</strong>'));
    expect(fim, contains('usou 6,25 L</small><small>R\$ 625,00</small>'));
  });

  test(
    'a área escolhida filtra os talhões e o que cada produto custou',
    () async {
      await umaAplicacao();
      await painel.mandar(
        'precos',
        mudou(campo(fazenda.fungicida, 'L'), '100'),
      );
      final html = await painel.abrir(
        '$tela&area_id=${fazenda.baixada.area.id}',
      );
      expect(html, contains('<strong>Baixada</strong>'));
      expect(html, isNot(contains('<strong>Morro</strong>')));
      expect(html, contains('usou 1,25 L</small><small>R\$ 125,00</small>'));
    },
  );

  test('aplicação só planejada não aparece como gasto', () async {
    await fazenda.aplicou(
      {fazenda.fungicida: (0.5, litros)},
      talhoes: [fazenda.morro],
      aplicada: false,
    );
    expect(
      await painel.abrir(tela),
      contains('Nenhuma aplicação nesta escolha'),
    );
  });

  test('campo apagado tira o preço; sem mexer, não grava nada', () async {
    await umaAplicacao();
    final azul = campo(fazenda.fungicida, 'L');
    await painel.mandar('precos', mudou(azul, '100'));

    var ida = await painel.mandar('precos', mudou(azul, '100', de: '100,00'));
    expect(ida.queryParameters['ok'], 'Nenhum preço mudou.');
    ida = await painel.mandar('precos', mudou(azul, '', de: '100,00'));
    expect(ida.queryParameters['ok'], 'Preço tirado: Fungicida Azul.');
    expect(await repos.precos.listar(), isEmpty);
  });

  test('número errado não grava nenhum e diz qual é o produto', () async {
    await umaAplicacao();
    final certo = mudou(campo(fazenda.adubo, 'kg'), '3');
    for (final (escrito, recado) in [
      (
        'abc',
        'Número inválido no preço de Fungicida Azul: "abc". Escreva como 45,90.',
      ),
      (
        '0',
        'Preço de Fungicida Azul: escreva um número maior que zero, ou deixe '
            'em branco.',
      ),
      (
        '-5',
        'Preço de Fungicida Azul: escreva um número maior que zero, ou deixe '
            'em branco.',
      ),
      (
        '0,00001',
        'Preço de Fungicida Azul: número pequeno demais: o menor é 0,0001.',
      ),
      ('999999999', 'Preço de Fungicida Azul: número grande demais.'),
    ]) {
      final ida = await painel.mandar('precos', {
        ...certo,
        ...mudou(campo(fazenda.fungicida, 'L'), escrito),
      });
      expect(ida.queryParameters['erro'], recado);
      expect(ida.queryParameters['aba'], 'preco');
    }
    expect(await repos.precos.listar(), isEmpty);
  });

  test('vírgula esquecida: pergunta, e grava com "Conferi"', () async {
    await umaAplicacao();
    final azul = campo(fazenda.fungicida, 'L');
    final ida = await painel.mandar('precos', mudou(azul, '4590'));
    expect(
      ida.queryParameters['erro'],
      'Confira a vírgula: Fungicida Azul a R\$ 4.590,00 por litro. Se está '
      'certo, marque "Conferi" e salve de novo.',
    );
    expect(await repos.precos.listar(), isEmpty);
    expect(await painel.abrir(ida.toString()), contains('name="confirmado"'));
    // Um "Conferi" vale para todos: o recado diz todos.
    final dois = await painel.mandar('precos', {
      ...mudou(azul, '4590'),
      ...mudou(campo(fazenda.adubo, 'kg'), '3500'),
    });
    expect(
      dois.queryParameters['erro'],
      contains(
        'Fungicida Azul a R\$ 4.590,00 por litro e Adubo Verde a '
        'R\$ 3.500,00 por quilo.',
      ),
    );

    await painel.mandar('precos', {
      ...mudou(azul, '4590'),
      'confirmado': 'sim',
    });
    expect((await repos.precos.listar()).values, [4590]);
    // O preço alto que já estava lá não pergunta de novo.
    final outro = await painel.mandar('precos', {
      ...mudou(azul, '4.590,00', de: '4.590,00'),
      ...mudou(campo(fazenda.adubo, 'kg'), '3'),
    });
    expect(outro.queryParameters['ok'], 'Preço salvo: Adubo Verde.');
  });

  test(
    'duas pessoas ao mesmo tempo: não desfaz o que a outra salvou',
    () async {
      await umaAplicacao();
      final azul = campo(fazenda.fungicida, 'L');
      final verde = campo(fazenda.adubo, 'kg');
      await painel.mandar('precos', mudou(azul, '100'));

      // A tela desta pessoa abriu antes do 100, e ela só mexeu no adubo.
      var ida = await painel.mandar('precos', {
        ...mudou(azul, ''),
        ...mudou(verde, '3'),
      });
      expect(ida.queryParameters['ok'], 'Preço salvo: Adubo Verde.');

      // Mexeu no mesmo: avisa, e fica o que estava.
      ida = await painel.mandar('precos', mudou(azul, '90'));
      expect(
        ida.queryParameters['erro'],
        'O preço de Fungicida Azul mudou enquanto você escrevia: agora é '
        'R\$ 100,00. Confira e escreva de novo.',
      );
      expect(
        (await repos.precos.listar())[(
          insumoId: fazenda.fungicida.id!,
          unidade: litros,
        )],
        100,
      );
    },
  );

  test('nome com letra de HTML sai como texto', () async {
    await repos.insumos.salvar(Insumo(nome: '<b>"X" & Y', tipo: 'Outro'));
    final html = await painel.abrir(tela);
    expect(html, isNot(contains('<b>"X"')));
    expect(html, contains('&lt;b&gt;&quot;X&quot; &amp; Y'));
  });

  test('sem produto cadastrado, manda cadastrar', () async {
    final vazio = await PainelDeTeste.ligar(Repositorios.memoria());
    addTearDown(vazio.desligar);
    expect(
      await vazio.abrir('/?aba=preco'),
      contains('Nenhum produto cadastrado ainda'),
    );
  });

  test('a aba não existe no celular do funcionário', () async {
    final r = await painel.pedir('/campo/');
    expect(r.corpo, isNot(contains('aba=preco')));
  });

  test('o preço sai com os centavos e sem zero sobrando', () {
    expect(escreverPreco(45.9), '45,90');
    expect(escreverPreco(100), '100,00');
    expect(escreverPreco(1250), '1.250,00');
    expect(escreverPreco(2.345), '2,345');
    expect(mesmoPreco(45.9, 45.90001), isTrue);
    expect(mesmoPreco(null, 0.01), isFalse);
  });
}
