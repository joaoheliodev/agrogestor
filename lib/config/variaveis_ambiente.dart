/// Lê variáveis de ambiente do SystemAgro (`SYSTEMAGRO_<sufixo>`),
/// mantendo compatibilidade com o nome antigo (`AGROGESTOR_<sufixo>`).
///
/// Quando as duas estiverem preenchidas, vale sempre a nova (`SYSTEMAGRO_*`).
String? lerVariavelSystemAgro(Map<String, String> ambiente, String sufixo) {
  final nova = ambiente['SYSTEMAGRO_$sufixo']?.trim();
  if (nova != null && nova.isNotEmpty) {
    return nova;
  }
  final antiga = ambiente['AGROGESTOR_$sufixo']?.trim();
  if (antiga != null && antiga.isNotEmpty) {
    return antiga;
  }
  return null;
}

/// Domínios do site em `SYSTEMAGRO_DOMINIO` (ou `--dominio`), separados por
/// vírgula, sem espaços, em minúsculas e sem repetir. O primeiro é o
/// principal; os outros também abrem o site (por exemplo o endereço antigo,
/// enquanto os celulares mudam para o novo).
List<String> separarDominios(String? texto) => {
  for (final parte in (texto ?? '').split(','))
    if (parte.trim().isNotEmpty) parte.trim().toLowerCase(),
}.toList();
