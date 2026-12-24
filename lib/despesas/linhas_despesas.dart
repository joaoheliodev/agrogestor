/// Cada gasto, pagamento e linha do extrato como uma linha de tabela: nome da
/// coluna e valor.
///
/// É a mesma escrita para o MySQL (`banco/gastos.sql`), para o arquivo usado
/// sem banco e para o histórico de alterações. Assim um campo novo entra num
/// lugar só.
library;

import 'package:caderno_fazenda/despesas/modelos_despesas.dart';
import 'package:caderno_fazenda/repositories/mysql/ajuda_mysql.dart';

typedef Linha = Map<String, Object?>;

String? _diaOuNulo(DateTime? data) => data == null ? null : dataSql(data);

String _mes(Competencia mes) => dataSql(DateTime(mes.ano, mes.mes));

DateTime? _data(Object? valor) {
  final texto = textoOuNulo(valor);
  return texto == null ? null : DateTime.tryParse(texto);
}

Competencia _competencia(Object? valor) =>
    Competencia.de(DateTime.parse(valor.toString()));

String _texto(Object? valor) => textoOuNulo(valor) ?? '';

int? _inteiroOuNulo(Object? valor) => valor == null ? null : inteiro(valor);

/// O MySQL entrega `1`, o arquivo entrega `true`.
bool _sim(Object? valor) => const {'1', 'true'}.contains(valor.toString());

// ---------------------------------------------------------------------------
// Tipos de gasto
// ---------------------------------------------------------------------------

Linha colunasDaConta(ContaDespesa c) => {
  'nome': c.nome,
  'tipo': c.tipo.texto,
  'em_uso': c.emUso ? 1 : 0,
  'observacao': c.observacao,
};

ContaDespesa lerConta(Linha l) => ContaDespesa(
  id: _inteiroOuNulo(l['id_conta_despesa']),
  nome: _texto(l['nome']),
  tipo: TipoConta.ler(_texto(l['tipo'])) ?? TipoConta.variavel,
  emUso: _sim(l['em_uso']),
  observacao: _texto(l['observacao']),
);

// ---------------------------------------------------------------------------
// Gastos
// ---------------------------------------------------------------------------

/// As colunas de `conta_mes`, menos o id e o tipo (que no banco é um número).
Linha colunasDoGasto(ContaDoMes g) => {
  'mes_referencia': _mes(g.mes),
  'numero': g.numero,
  'valor': arredondar(g.valor, 2),
  'vencimento': _diaOuNulo(g.vencimento),
  'observacao': g.observacao,
  'descricao': g.descricao,
  'data_gasto': _diaOuNulo(g.data),
  'nao_identificado': g.naoIdentificado ? 1 : 0,
  'explicacao': g.explicacao,
  'explicado_por': g.explicadoPor,
  'explicado_em': _diaOuNulo(g.explicadoEm),
  'origem': g.origem?.tipo,
  'id_origem': g.origem?.id,
  'lancado_por': g.lancadoPor,
  'lancado_em': g.lancadoEm == null ? null : dataHoraSql(g.lancadoEm!),
};

/// Lê um gasto. A linha traz também `id_conta_mes` e `conta` (o nome do tipo).
ContaDoMes lerGasto(Linha l, {List<PessoaDoGasto> pessoas = const []}) {
  final origem = textoOuNulo(l['origem']);
  return ContaDoMes(
    id: _inteiroOuNulo(l['id_conta_mes']),
    conta: _texto(l['conta']),
    mes: _competencia(l['mes_referencia']),
    numero: inteiro(l['numero']),
    valor: decimal(l['valor']),
    vencimento: _data(l['vencimento']),
    observacao: _texto(l['observacao']),
    descricao: _texto(l['descricao']),
    data: _data(l['data_gasto']),
    pessoas: pessoas,
    naoIdentificado: _sim(l['nao_identificado']),
    explicacao: _texto(l['explicacao']),
    explicadoPor: _texto(l['explicado_por']),
    explicadoEm: _data(l['explicado_em']),
    origem: origem == null
        ? null
        : OrigemGasto(origem, _inteiroOuNulo(l['id_origem'])),
    lancadoPor: _texto(l['lancado_por']),
    lancadoEm: _data(l['lancado_em']),
  );
}

Linha colunasDaPessoa(PessoaDoGasto p) => {
  'id_pessoa_equipe': p.idPessoa,
  'valor': arredondar(p.valor, 2),
};

PessoaDoGasto lerPessoaDoGasto(Linha l) =>
    PessoaDoGasto(inteiro(l['id_pessoa_equipe']), decimal(l['valor']));

// ---------------------------------------------------------------------------
// Pagamentos
// ---------------------------------------------------------------------------

/// As colunas de `pagamento_despesa`, menos o id, o gasto e a saída do banco
/// (que no banco são números).
Linha colunasDoPagamento(Pagamento p) => {
  'forma': p.forma.texto,
  'valor': arredondar(p.valor, 2),
  'data_pagamento': _diaOuNulo(p.data),
  'numero_cheque': p.eCheque && p.numeroCheque.trim().isNotEmpty
      ? p.numeroCheque.trim()
      : null,
  'quem_recebeu': p.quemRecebeu,
  'data_desconto': p.eCheque ? _diaOuNulo(p.dataDesconto) : null,
  'observacao': p.observacao,
  'banco_cheque': p.eCheque ? p.chequeBanco : '',
  'bom_para': p.eCheque ? _diaOuNulo(p.bomPara) : null,
};

/// Lê um pagamento. A linha traz também `id_pagamento_despesa`, o gasto
/// (`conta`, `mes_referencia`, `numero`) e a `saida_do_banco` (a chave dela).
Pagamento lerPagamento(Linha l) => Pagamento(
  id: _inteiroOuNulo(l['id_pagamento_despesa']),
  conta: _texto(l['conta']),
  mesDaConta: _competencia(l['mes_referencia']),
  numeroDaConta: inteiro(l['numero']),
  forma: FormaPagamento.ler(_texto(l['forma'])) ?? FormaPagamento.pix,
  valor: decimal(l['valor']),
  data: _data(l['data_pagamento']),
  numeroCheque: _texto(l['numero_cheque']),
  chequeBanco: _texto(l['banco_cheque']),
  bomPara: _data(l['bom_para']),
  quemRecebeu: _texto(l['quem_recebeu']),
  dataDesconto: _data(l['data_desconto']),
  observacao: _texto(l['observacao']),
  saidaDoBanco: textoOuNulo(l['saida_do_banco']),
);

// ---------------------------------------------------------------------------
// Gastos fixos
// ---------------------------------------------------------------------------

Linha colunasDoFixo(ValorFixo f) => {
  'a_partir_de': _mes(f.aPartirDe),
  'valor': arredondar(f.valor, 2),
  'dia_vencimento': f.diaVencimento,
  'variacao': arredondar(f.variacao, 2),
};

ValorFixo lerFixo(Linha l) => ValorFixo(
  id: _inteiroOuNulo(l['id_conta_fixa_valor']),
  conta: _texto(l['conta']),
  aPartirDe: _competencia(l['a_partir_de']),
  valor: decimal(l['valor']),
  diaVencimento: _inteiroOuNulo(l['dia_vencimento']),
  variacao: decimal(l['variacao']),
);

Linha colunasDaExplicacao(ExplicacaoFixo e) => {
  'mes_referencia': _mes(e.mes),
  'explicacao': e.texto,
  'valor_visto': arredondar(e.valorVisto, 2),
  'explicado_por': e.por,
  'explicado_em': _diaOuNulo(e.em),
};

ExplicacaoFixo lerExplicacao(Linha l) => ExplicacaoFixo(
  id: _inteiroOuNulo(l['id_conta_fixa_explicacao']),
  conta: _texto(l['conta']),
  mes: _competencia(l['mes_referencia']),
  texto: _texto(l['explicacao']),
  valorVisto: decimal(l['valor_visto']),
  por: _texto(l['explicado_por']),
  em: _data(l['explicado_em']),
);

// ---------------------------------------------------------------------------
// Banco
// ---------------------------------------------------------------------------

Linha colunasDaSaida(SaidaDoBanco s) => {
  'conta_banco': s.contaBanco,
  'data_lancamento': dataSql(s.data),
  'valor': arredondar(s.valor, 2),
  'historico': s.historico,
  'documento': s.documento,
  'chave': s.chave,
  'explicacao': s.explicacao,
  'explicado_por': s.explicadoPor,
  'explicado_em': _diaOuNulo(s.explicadoEm),
  'importado_por': s.importadoPor,
  'importado_em': dataHoraSql(s.importadoEm),
};

SaidaDoBanco lerSaida(Linha l) => SaidaDoBanco(
  id: _inteiroOuNulo(l['id_banco_lancamento']),
  contaBanco: _texto(l['conta_banco']),
  data: _data(l['data_lancamento'])!,
  valor: decimal(l['valor']),
  historico: _texto(l['historico']),
  documento: _texto(l['documento']),
  chave: _texto(l['chave']),
  explicacao: _texto(l['explicacao']),
  explicadoPor: _texto(l['explicado_por']),
  explicadoEm: _data(l['explicado_em']),
  importadoPor: _texto(l['importado_por']),
  importadoEm: _data(l['importado_em'])!,
);

Linha colunasDoSaldo(SaldoDoBanco s) => {
  'conta_banco': s.contaBanco,
  'data_saldo': dataSql(s.data),
  'valor': arredondar(s.valor, 2),
  'do_extrato': s.doExtrato ? 1 : 0,
  'anotado_por': s.por,
};

SaldoDoBanco lerSaldo(Linha l) => SaldoDoBanco(
  id: _inteiroOuNulo(l['id_saldo_banco']),
  contaBanco: _texto(l['conta_banco']),
  data: _data(l['data_saldo'])!,
  valor: decimal(l['valor']),
  doExtrato: _sim(l['do_extrato']),
  por: _texto(l['anotado_por']),
);
