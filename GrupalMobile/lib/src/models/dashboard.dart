/// Dashboard personal de progreso (CU-06). `metricas` es un dict abierto: parseo defensivo.
class Dashboard {
  Dashboard({required this.rol, required this.metricas});

  final String rol;
  final Map<String, dynamic> metricas;

  Map<String, dynamic>? _seccion(String k) =>
      metricas[k] is Map ? (metricas[k] as Map).cast<String, dynamic>() : null;

  Map<String, dynamic>? get cuenta => _seccion('cuenta');
  Map<String, dynamic>? get suscripcion => _seccion('suscripcion');
  Map<String, dynamic>? get pagos => _seccion('pagos');
  Map<String, dynamic>? get avance => _seccion('avance');
  // CU-06: progreso académico del estudiante (documentos, simulaciones, biométrico).
  Map<String, dynamic>? get documentos => _seccion('documentos');
  Map<String, dynamic>? get simulaciones => _seccion('simulaciones');
  Map<String, dynamic>? get biometrico => _seccion('biometrico');

  factory Dashboard.fromJson(Map<String, dynamic> j) => Dashboard(
        rol: (j['rol'] ?? '') as String,
        metricas: (j['metricas'] is Map)
            ? (j['metricas'] as Map).cast<String, dynamic>()
            : <String, dynamic>{},
      );
}
