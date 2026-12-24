import 'dart:io';

import 'package:caderno_fazenda/exceptions/persistencia_exception.dart';
import 'package:caderno_fazenda/folha/consultas_folha.dart';
import 'package:caderno_fazenda/folha/folha_repository.dart';
import 'package:caderno_fazenda/folha/folha_repository_mysql.dart';
import 'package:caderno_fazenda/folha/modelos_folha.dart';
import 'package:caderno_fazenda/folha/planilha_folha_csv.dart';
import 'package:caderno_fazenda/repositories/configuracao_banco.dart';
import 'package:test/test.dart';

// O CSV de exemplo imita o jeito da aba "Folha 2026", mas pessoas e valores
// são inventados. Folha real nunca entra no repositório.
const _arquivo = 'test/folha/arquivos/aba_exemplo.csv';
const _nov = Competencia(2026, 11);
const _out = Competencia(2026, 10);

LeituraFolha _ler() => lerAbaFolha(File(_arquivo).readAsStringSync());

void main() {
  group('CSV da aba', () {
    test('acha as tabelas 1, 5 e 6 e ignora os resumos', () {
      final l = _ler();
      expect(l.avisos, isEmpty);
      expect(l.dados.lancamentos, hasLength(5));
      expect(l.dados.guias, hasLength(2));
      expect(l.dados.ocorrencias, hasLength(2));
      expect(l.dados.meses, [_out, _nov]);
      expect(l.dados.funcionarios, [
        'Beltrano Silva',
        'Ciclana Souza',
        'Fulano de Tal',
      ]);
    });

    test('lê os valores de um lançamento ("–" vale zero)', () {
      final b = _ler().dados.lancamentos[1];
      expect(b.mes, _out);
      expect(b.codigo, '2');
      expect(b.funcionario, 'Beltrano Silva');
      expect(b.cargo, 'Tratorista');
      expect(b.proventos, 2500);
      expect(b.afastamentoInss, 0);
      expect(b.faltasValor, 100);
      expect(b.diasFalta, 1);
      expect(b.liquido, 1200);
      expect(b.aPagarNoFechamento, 1200);
      expect(b.totalRecebido, 2200);
      expect(b.custo, 2700);
    });

    test('lê as guias e as ocorrências', () {
      final d = _ler().dados;
      final g = d.guiasDe(_nov)!;
      expect(g.guiaInss, 950);
      expect(g.fgtsMes, 360);
      expect(g.fgtsRescisorio, 800);
      expect(g.holerite, 'PDF');
      expect(d.ocorrencias.last.funcionario, 'Beltrano Silva');
      expect(d.ocorrencias.last.texto, startsWith('DEMITIDO'));
    });

    test('recusa CSV sem a tabela de lançamentos', () {
      expect(
        () => lerAbaFolha('Produto,Valor total\nx,1\n'),
        throwsFormatException,
      );
    });

    test('avisa valor que não é número', () {
      final texto = File(_arquivo)
          .readAsStringSync()
          .replaceFirst('"R\$ 150,00"', 'abc');
      final l = lerAbaFolha(texto);
      expect(l.avisos.single, contains('INSS descontado "abc"'));
    });

    test('avisa na prévia o que não cabe no banco, em vez de falhar depois', () {
      String csv(Map<String, String> troca, {String guia = '1,00'}) {
        final campos = {
          'Mês': '03/2020',
          'Cód.': '1',
          'Funcionário': 'Fulano Inventado',
          'Líquido do holerite': '10,00',
          ...troca,
        };
        return '${cabecalhoGuias.join(',')}\n'
            '03/2020,"$guia","1,00","1,00",\n\n'
            '${cabecalhoLancamentos.join(',')}\n'
            '${cabecalhoLancamentos.map((c) => '"${campos[c] ?? ''}"').join(',')}\n';
      }

      LeituraFolha ler(Map<String, String> troca) => lerAbaFolha(csv(troca));
      expect(ler({}).avisos, isEmpty);

      final nome = ler({'Funcionário': 'N' * 300});
      expect(nome.avisos.single, contains('tem 300 letras e só cabem 120'));
      expect(nome.avisos.single.length, lessThan(150));
      expect(nome.dados.lancamentos.single.funcionario, 'N' * 120);

      for (final (coluna, letras) in [
        ('Cód.', 20),
        ('Cargo', 80),
        ('Vínculo', 40),
        ('Situação', 40),
        ('Ocorrência', 255),
        ('Holerite', 500),
      ]) {
        expect(ler({coluna: 'x' * letras}).avisos, isEmpty, reason: coluna);
        expect(
          ler({coluna: 'x' * (letras + 1)}).avisos.single,
          contains('só cabem $letras'),
          reason: coluna,
        );
      }

      for (final enorme in ['9999999999999,00', '9' * 320]) {
        final l = ler({'Salário base': enorme});
        expect(l.avisos.single, contains('Salário base'));
        expect(l.avisos.single, contains('grande demais (usei 0)'));
        expect(l.avisos.single.length, lessThan(120));
        expect(l.dados.lancamentos.single.salarioBase, 0);
        final g = lerAbaFolha(csv({}, guia: enorme));
        expect(g.avisos.single, contains('grande demais (usei 0)'));
        expect(g.dados.guias.single.guiaInss, 0);
      }
      expect(ler({'Salário base': '9999999999,99'}).avisos, isEmpty);

      for (final dias in ['-3', '1000', '9' * 320]) {
        final l = ler({'Dias de falta': dias});
        expect(l.avisos.single, contains('Dias de falta'));
        expect(l.dados.lancamentos.single.diasFalta, 0);
      }
    });

    test('o que o programa escreve ele lê de volta igual', () {
      final d = _ler().dados;
      final volta = lerAbaFolha(escreverFolha(d)).dados;
      expect(volta.lancamentos, hasLength(5));
      expect(volta.guias, hasLength(2));
      expect(volta.ocorrencias, hasLength(2));
      for (var i = 0; i < 5; i++) {
        expect(volta.lancamentos[i].liquido, d.lancamentos[i].liquido);
        expect(volta.lancamentos[i].custo, d.lancamentos[i].custo);
        expect(volta.lancamentos[i].diasFalta, d.lancamentos[i].diasFalta);
      }
      expect(volta.guiasDe(_nov)!.fgtsRescisorio, 800);
    });
  });

  group('resumos', () {
    test('resumo do mês bate com a tabela 1 da planilha', () {
      final r = resumoDoMes(_ler().dados, _nov);
      expect(r.funcionarios, 3);
      expect(r.proventos, 6300);
      expect(r.adiantamentos, 2300);
      expect(r.liquido, 1850);
      expect(r.rescisoes, 3000);
      expect(r.aPagarNoFechamento, 4850);
      expect(r.inssEmpresa, 600);
      expect(r.fgts, 360);
      expect(r.custoTotal, 6260);
      expect(r.pagarSalariosAte, DateTime(2026, 12, 5));
      expect(r.vencimentoGuias, DateTime(2026, 12, 18));
      expect(resumoDoMes(_ler().dados, _out).custoTotal, 5410);
    });

    test('5º dia útil conta sábado e pula domingo', () {
      expect(quintoDiaUtil(_out), DateTime(2026, 11, 6));
      expect(quintoDiaUtil(_nov), DateTime(2026, 12, 5));
    });

    test('guias no dia 20, antes se cair no fim de semana', () {
      expect(vencimentoDasGuias(_out), DateTime(2026, 11, 20)); // sexta
      expect(vencimentoDasGuias(_nov), DateTime(2026, 12, 18)); // domingo
      expect(
        vencimentoDasGuias(const Competencia(2026, 5)),
        DateTime(2026, 6, 19), // sábado
      );
    });

    test('sem guia, usa o FGTS dos holerites e não calcula INSS empresa', () {
      final d = _ler().dados..guias.clear();
      final r = resumoDoMes(d, _out);
      expect(r.inssEmpresa, isNull);
      expect(r.fgts, 360);
      expect(r.custoTotal, 4860);
    });

    test('resumo do ano e por funcionário', () {
      final d = _ler().dados;
      expect(resumoDoAno(d, 2026), hasLength(2));
      expect(resumoDoAno(d, 2025), isEmpty);
      final porPessoa = resumoPorFuncionario(d, 2026);
      expect(porPessoa.map((r) => r.funcionario).first, 'Beltrano Silva');
      final beltrano = porPessoa.first;
      expect(beltrano.meses, 2);
      expect(beltrano.totalRecebido, 7500);
      expect(beltrano.diasFalta, 1);
      final ciclana = porPessoa[1];
      expect(ciclana.custo, 0); // afastamento pago pelo INSS não é custo
    });

    test('histórico e procura de funcionário', () {
      final d = _ler().dados;
      expect(procurarFuncionario(d, 'silva'), ['Beltrano Silva']);
      expect(procurarFuncionario(d, 'a'), hasLength(3));
      expect(procurarFuncionario(d, ''), isEmpty);
      final h = historicoDoFuncionario(d, 'fulano de tal', 2026);
      expect(h.map((l) => l.situacao), ['Trabalhando', 'Férias']);
    });

    test('conferência', () {
      final d = _ler().dados;
      expect(conferirFolha(d), isEmpty);
      d.lancamentos.add(
        LancamentoFolha(
          mes: _nov,
          funcionario: 'fulano de tal',
          proventos: 100,
          totalDescontos: 10,
          liquido: 80,
        ),
      );
      d.guias.add(const GuiasDoMes(mes: Competencia(2027, 1)));
      d.guias.removeWhere((g) => g.mes == _out);
      final tipos = {for (final p in conferirFolha(d)) p.tipo};
      expect(tipos, {
        TipoProblemaFolha.liquidoNaoBate,
        TipoProblemaFolha.funcionarioRepetido,
        TipoProblemaFolha.semGuias,
        TipoProblemaFolha.guiaSemLancamento,
      });
    });

    test('juntar: trazer outro ano não apaga o que já estava', () {
      final d = _ler().dados;
      final ano2025 = DadosFolha(
        lancamentos: [
          const LancamentoFolha(
            mes: Competencia(2025, 12),
            funcionario: 'Fulano de Tal',
            proventos: 1900,
          ),
        ],
      );
      final juntos = d.juntar(ano2025);
      expect(juntos.meses, [const Competencia(2025, 12), _out, _nov]);
      // Trazer de novo novembro troca só novembro.
      final novembro = DadosFolha(
        lancamentos: [
          const LancamentoFolha(mes: _nov, funcionario: 'Fulano de Tal'),
        ],
      );
      final trocado = juntos.juntar(novembro);
      expect(trocado.doMes(_nov), hasLength(1));
      expect(trocado.doMes(_out), hasLength(2));
      expect(trocado.guiasDe(_nov), isNull);
      expect(trocado.guiasDe(_out), isNotNull);
    });
  });

  group('onde guardar', () {
    test('arquivo grava e lê de volta', () async {
      final pasta = await Directory.systemTemp.createTemp('folha_teste_');
      addTearDown(() => pasta.delete(recursive: true));
      final repo = FolhaRepositoryArquivo('${pasta.path}/sub/f.csv');
      expect((await repo.carregar()).vazio, isTrue);
      await repo.gravar(_ler().dados);
      final lido = await FolhaRepositoryArquivo('${pasta.path}/sub/f.csv')
          .carregar();
      expect(lido.lancamentos, hasLength(5));
    });

    test('sem --mysql fica no arquivo local', () async {
      final inicio = await abrirRepositorioDaFolha(tentarMysql: false);
      expect(inicio.repositorio, isA<FolhaRepositoryArquivo>());
      expect(inicio.conexao, isNull);
    });

    test('com --mysql mas sem usuário da folha, não usa o banco', () async {
      var abriu = false;
      final inicio = await abrirRepositorioDaFolha(
        tentarMysql: true,
        ambiente: const {'DB_FOLHA_USER': '', 'DB_FOLHA_PASSWORD': ''},
        abridor: (_) async {
          abriu = true;
          throw StateError('não devia conectar');
        },
      );
      expect(abriu, isFalse);
      expect(inicio.repositorio, isA<FolhaRepositoryArquivo>());
      expect(inicio.aviso, contains('DB_FOLHA_USER'));
    });

    test('conecta com o usuário da folha e o banco fazenda_folha', () async {
      ConfiguracaoBanco? usada;
      final inicio = await abrirRepositorioDaFolha(
        tentarMysql: true,
        ambiente: const {
          'DB_HOST': 'banco.exemplo',
          'DB_PORT': '3306',
          'DB_NAME': 'caderno_fazenda',
          'DB_USER': 'agrogestor_app',
          'DB_PASSWORD': 'x',
          'DB_FOLHA_USER': 'folha_fazenda',
          'DB_FOLHA_PASSWORD': 'y',
        },
        abridor: (config) async {
          usada = config;
          throw PersistenciaException('conectar', causa: 'teste offline');
        },
      );
      expect(usada!.usuario, 'folha_fazenda');
      expect(usada!.senha, 'y');
      expect(usada!.nomeBanco, 'fazenda_folha');
      expect(usada!.host, 'banco.exemplo');
      // Falhou a conexão: fica no arquivo, com aviso.
      expect(inicio.repositorio, isA<FolhaRepositoryArquivo>());
      expect(inicio.aviso, contains('teste offline'));
    });

    test('memória devolve cópia', () async {
      final repo = FolhaRepositoryMemoria(_ler().dados);
      (await repo.carregar()).lancamentos.clear();
      expect((await repo.carregar()).lancamentos, hasLength(5));
    });
  });
}
