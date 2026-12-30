/// As fotos que vieram com uma anotação do celular, na tela Aprovações.
library;

import 'package:caderno_fazenda/campo/fotos_campo.dart';
import 'package:caderno_fazenda/painel_web/pecas_painel.dart';

String _abrir(FotoCampo foto, String oQueTocar) =>
    '<a href="/aprovacoes/foto?id=${foto.id}" target="_blank" rel="noopener">'
    '$oQueTocar</a>';

/// Miniaturas, no cartão que espera a conferência.
void escreverFotos(StringBuffer buffer, List<FotoCampo> fotos) {
  final chegaram = fotos.where((f) => f.temImagem);
  if (chegaram.isNotEmpty) {
    buffer.writeln('<ul class="cc-recibos cc-antes">');
    for (final (i, foto) in chegaram.indexed) {
      final imagem =
          '<img src="/aprovacoes/foto?id=${foto.id}" alt="Foto ${i + 1}" '
          'loading="lazy">';
      buffer.writeln('<li>${_abrir(foto, imagem)}</li>');
    }
    buffer.writeln('</ul>');
  }
  final recado = recadoDasFotos(fotos);
  if (recado.isNotEmpty) {
    escreverAviso(buffer, tom: Tom.pendente, titulo: recado);
  }
}

/// Links, na linha do que já foi decidido.
String linksDasFotos(List<FotoCampo> fotos) {
  final partes = [
    for (final (i, foto) in fotos.where((f) => f.temImagem).indexed)
      _abrir(foto, 'Foto ${i + 1}'),
    if (recadoDasFotos(fotos) case final recado when recado.isNotEmpty) recado,
  ];
  return partes.isEmpty ? '' : '<small>${partes.join(' ')}</small>';
}
