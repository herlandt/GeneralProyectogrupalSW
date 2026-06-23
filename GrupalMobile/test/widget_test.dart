import 'package:flutter_test/flutter_test.dart';
import 'package:tesisguard_mobile/src/models/documentos.dart';
import 'package:tesisguard_mobile/src/models/usuario.dart';

void main() {
  test('Usuario.fromJson parsea los campos básicos', () {
    final u = Usuario.fromJson({
      'id': 1,
      'nombre': 'Ana',
      'email': 'ana@uagrm.edu.bo',
      'rol': 'ESTUDIANTE',
      'activo': true,
      'foto_perfil_url': null,
    });
    expect(u.id, 1);
    expect(u.esEstudiante, true);
    expect(u.fotoPerfilUrl, isNull);
  });

  test('Version distingue estados de análisis', () {
    final v = Version.fromJson({
      'id': 5,
      'documento_id': 2,
      'numero_version': 1,
      'formato': 'PDF',
      'estado_analisis': 'COMPLETADO',
      'created_at': '2026-06-01T10:00:00',
    });
    expect(v.completado, true);
    expect(v.enProceso, false);
  });
}
