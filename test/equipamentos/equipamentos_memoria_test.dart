import 'package:caderno_fazenda/repositories/repositorios.dart';

import 'regras_dos_equipamentos.dart';

void main() {
  regrasDosEquipamentos(novos: Repositorios.memoria);
  relatorioDosEquipamentos(Repositorios.memoria);
}
