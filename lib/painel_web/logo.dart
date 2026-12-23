/// A logo do projeto: o "A" em listras, desenhado em cima da imagem que o
/// João mandou em 22/12/2026.
library;

/// O contorno, num quadro de 324,8 por 284,4. É o mesmo de `assets/logo.svg`,
/// de onde saem os ícones do app (`tool/gerar_icones.mjs`).
const String contornoDaLogo =
    'M0 284.4L162.4 0L167.4 8.8L10 284.4ZM20 284.4L172.4 17.5L177.4 26.3L'
    '30 284.4ZM40 284.4L182.4 35L187.4 43.8L50 284.4ZM60 284.4L192.4 52.5'
    'L324.8 284.4L314.8 284.4L192.4 70.1L187.4 78.8L304.8 284.4L294.8 284'
    '.4L182.4 87.6L177.4 96.3L284.8 284.4L274.8 284.4L172.4 105.1L167.4 1'
    '13.8L264.8 284.4L254.8 284.4L212.4 210.2L202 228.4L212.8 228.4L244.8'
    ' 284.4L234.8 284.4L207.9 237.3L116.9 237.3L90 284.4L80 284.4L136.7 1'
    '85.1L126.7 185.1L70 284.4ZM162.4 122.6L131.9 176L192.9 176ZM146.7 18'
    '5.1L122 228.4L132 228.4L156.7 185.1ZM166.7 185.1L142 228.4L152 228.4'
    'L176.7 185.1ZM186.7 185.1L162 228.4L172 228.4L196.7 185.1ZM202.4 192'
    '.6L182 228.4L192 228.4L207.4 201.4Z';

/// A logo dentro da página, na cor do texto em volta: verde no claro, clara
/// no menu escuro. Abaixo de uns 30 pixels as listras se juntam; na aba do
/// navegador vai o `favicon.svg`, com menos listras.
String logoSystemAgro({required String classe}) =>
    '<svg class="$classe" viewBox="0 0 324.8 284.4" fill="currentColor" '
    'aria-hidden="true"><path d="$contornoDaLogo"/></svg>';
