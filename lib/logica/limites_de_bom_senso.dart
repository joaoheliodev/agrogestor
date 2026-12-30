/// Limites acima dos quais o programa pergunta "tem certeza?" antes de
/// gravar. Ficam juntos aqui para ser fácil de ajustar à realidade da
/// fazenda.
library;

/// Calda acima disto (L/ha) é quase sempre zero a mais: drone usa 10 a 20
/// L/ha e trator, 200 a 600 L/ha.
const double taxaCaldaMaximaComum = 1000;

/// Quanto a soma dos hectares de cada equipamento pode se afastar da área dos
/// talhões: quem escreve arredonda (5,8 em vez de 5,84).
const double folgaDaDivisaoHa = 0.1;

/// Dose aplicada maior que esta quantidade de vezes a prevista é quase
/// sempre vírgula esquecida (300 em vez de 0,300).
const double doseVezesPrevistaMaximaComum = 10;

/// Dose abaixo disto (em L ou kg por hectare, ou seja, 1 mL ou 1 g) quase
/// sempre é a medida errada: 0,4 mL/ha no lugar de 0,4 L/ha.
const double doseMinimaComum = 0.001;

/// Talhão maior que isto (ha) é quase sempre vírgula esquecida (28 mil em
/// vez de 2,8).
const double hectaresMaximoComum = 500;

/// Primeiro ano aceito numa aplicação. Antes disso é erro de digitação.
const int anoMinimoAplicacao = 2000;

/// Até quantos dias no futuro uma aplicação pode ser lançada (planejada).
const int diasNoFuturoMaximoAplicacao = 366;

/// Contagem do galpão que se afasta do saldo mais que esta parte dele é quase
/// sempre vírgula esquecida (375 em vez de 37,5).
const double contagemDiferencaMaximaComum = 0.5;

/// Diferença menor que isto, em L ou kg, não pede para conferir: é o resto que
/// fica no fundo.
const double contagemDiferencaMinima = 1;

/// Até quantos dias atrás se anota uma contagem sem perguntar.
const int diasAtrasContagemComum = 31;

/// Preço de 1 litro ou 1 quilo de produto, em reais. Mais que isto é quase
/// sempre vírgula esquecida (4590 em vez de 45,90).
const double precoInsumoMaximoComum = 3000;

/// Alqueires que uma pessoa colhe num dia no mesmo talhão. Mais que isto é
/// quase sempre vírgula esquecida.
const double alqueiresPorDiaMaximoComum = 60;

/// Peso de 1 alqueire de café, em quilos. Fora desta faixa é quase sempre
/// erro de digitação.
const double pesoAlqueireMinimoComum = 15;
const double pesoAlqueireMaximoComum = 60;

/// Valor pago por 1 alqueire, em reais.
const double valorAlqueireMinimoComum = 5;
const double valorAlqueireMaximoComum = 200;

/// Adiantamento da colheita, em reais.
const double adiantamentoMaximoComum = 3000;

/// Até quantos dias atrás se lança colheita sem perguntar. Mais que isto é
/// quase sempre o ano errado.
const int diasAtrasColheitaComum = 200;

/// Preço da diária de um diarista, em reais.
const double diariaMinimaComum = 30;
const double diariaMaximaComum = 600;
