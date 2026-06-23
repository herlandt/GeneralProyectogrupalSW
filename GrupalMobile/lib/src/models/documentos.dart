// Modelos de auditoría documental (CU-08/09/10/11).

class Documento {
  Documento({required this.id, required this.titulo, required this.createdAt, this.updatedAt});

  final int id;
  final String titulo;
  final DateTime createdAt;
  final DateTime? updatedAt;

  factory Documento.fromJson(Map<String, dynamic> j) => Documento(
        id: j['id'] as int,
        titulo: (j['titulo'] ?? '') as String,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: j['updated_at'] == null ? null : DateTime.parse(j['updated_at'] as String),
      );
}

class Version {
  Version({
    required this.id,
    required this.documentoId,
    required this.numeroVersion,
    required this.formato,
    required this.estadoAnalisis,
    required this.createdAt,
    this.archivoUrl,
    this.nivelDocumento,
    this.resumen,
  });

  final int id;
  final int documentoId;
  final int numeroVersion;
  final String formato; // DOCX | PDF
  final String estadoAnalisis; // PENDIENTE | EN_PROCESO | COMPLETADO | ERROR
  final DateTime createdAt;
  final String? archivoUrl;
  final String? nivelDocumento; // CU-11: nivel del análisis si ya hay resultado
  final String? resumen; // CU-11: resumen del análisis de la versión

  bool get completado => estadoAnalisis == 'COMPLETADO';
  bool get enProceso => estadoAnalisis == 'PENDIENTE' || estadoAnalisis == 'EN_PROCESO';
  bool get conError => estadoAnalisis == 'ERROR';

  factory Version.fromJson(Map<String, dynamic> j) => Version(
        id: j['id'] as int,
        documentoId: (j['documento_id'] ?? 0) as int,
        numeroVersion: (j['numero_version'] ?? 0) as int,
        formato: (j['formato'] ?? '') as String,
        estadoAnalisis: (j['estado_analisis'] ?? 'PENDIENTE') as String,
        createdAt: DateTime.parse(j['created_at'] as String),
        archivoUrl: j['archivo_url'] as String?,
        nivelDocumento: j['nivel_documento'] as String?,
        resumen: j['resumen'] as String?,
      );
}

/// Estado del análisis (polling).
class EstadoAnalisis {
  EstadoAnalisis({required this.versionId, required this.estado, required this.tieneResultado});

  final int versionId;
  final String estado;
  final bool tieneResultado;

  bool get completado => estado == 'COMPLETADO';
  bool get conError => estado == 'ERROR';

  factory EstadoAnalisis.fromJson(Map<String, dynamic> j) => EstadoAnalisis(
        versionId: (j['version_id'] ?? 0) as int,
        estado: (j['estado_analisis'] ?? 'PENDIENTE') as String,
        tieneResultado: (j['tiene_resultado'] ?? false) as bool,
      );
}

class Observacion {
  Observacion({
    required this.id,
    required this.categoria,
    required this.severidad,
    required this.descripcion,
    this.ubicacion,
  });

  final int id;
  final String categoria; // COHERENCIA | NORMAS | SUGERENCIA
  final String severidad;
  final String descripcion;
  final String? ubicacion;

  factory Observacion.fromJson(Map<String, dynamic> j) => Observacion(
        id: (j['id'] ?? 0) as int,
        categoria: (j['categoria'] ?? '') as String,
        severidad: (j['severidad'] ?? '') as String,
        descripcion: (j['descripcion'] ?? '') as String,
        ubicacion: j['ubicacion'] as String?,
      );
}

class ResultadoAuditoria {
  ResultadoAuditoria({
    required this.id,
    required this.versionId,
    required this.nivelDocumento,
    required this.createdAt,
    required this.observaciones,
    this.resumen,
    this.comparacion,
  });

  final int id;
  final int versionId;
  final String nivelDocumento; // ALTO | MEDIO | BAJO
  final DateTime createdAt;
  final List<Observacion> observaciones;
  final String? resumen;
  final Map<String, dynamic>? comparacion; // CU-09: comparación con la versión anterior

  factory ResultadoAuditoria.fromJson(Map<String, dynamic> j) => ResultadoAuditoria(
        id: (j['id'] ?? 0) as int,
        versionId: (j['version_id'] ?? 0) as int,
        nivelDocumento: (j['nivel_documento'] ?? '') as String,
        createdAt: DateTime.parse(j['created_at'] as String),
        resumen: j['resumen'] as String?,
        comparacion: j['comparacion'] is Map
            ? (j['comparacion'] as Map).cast<String, dynamic>()
            : null,
        observaciones: ((j['observaciones'] ?? []) as List)
            .map((o) => Observacion.fromJson(o as Map<String, dynamic>))
            .toList(),
      );
}
