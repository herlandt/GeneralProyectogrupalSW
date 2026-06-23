// Modelos del simulador/tribunal (CU-13/15/17).

class Sesion {
  Sesion({
    required this.id,
    required this.versionDocumentoId,
    required this.nivelDificultad,
    required this.estado,
    required this.fechaInicio,
    this.fechaFin,
  });

  final int id;
  final int versionDocumentoId;
  final String nivelDificultad;
  final String estado; // EN_CURSO | FINALIZADA | CANCELADA
  final DateTime fechaInicio;
  final DateTime? fechaFin;

  factory Sesion.fromJson(Map<String, dynamic> j) => Sesion(
        id: j['id'] as int,
        versionDocumentoId: (j['version_documento_id'] ?? 0) as int,
        nivelDificultad: (j['nivel_dificultad'] ?? '') as String,
        estado: (j['estado'] ?? '') as String,
        fechaInicio: DateTime.parse(j['fecha_inicio'] as String),
        fechaFin: j['fecha_fin'] == null ? null : DateTime.parse(j['fecha_fin'] as String),
      );
}

class Pregunta {
  Pregunta({required this.id, required this.orden, required this.texto});

  final int id;
  final int orden;
  final String texto;

  factory Pregunta.fromJson(Map<String, dynamic> j) => Pregunta(
        id: j['id'] as int,
        orden: (j['orden'] ?? 0) as int,
        texto: (j['texto'] ?? '') as String,
      );
}

/// Resultado de la evaluación de una respuesta (CU-17).
class Evaluacion {
  Evaluacion({
    required this.id,
    required this.respuestaId,
    required this.puntuacion,
    this.observaciones,
    this.profundidad,
  });

  final int id;
  final int respuestaId;
  final String puntuacion; // Decimal como string (ej. "7.50")
  final String? observaciones;
  final String? profundidad;

  double get puntuacionNum => double.tryParse(puntuacion) ?? 0;

  factory Evaluacion.fromJson(Map<String, dynamic> j) => Evaluacion(
        id: (j['id'] ?? 0) as int,
        respuestaId: (j['respuesta_id'] ?? 0) as int,
        puntuacion: '${j['puntuacion'] ?? '0'}',
        observaciones: j['observaciones'] as String?,
        profundidad: j['profundidad'] as String?,
      );
}
