// Modelos de planes, pagos y suscripción (CU-02/03/04).

class Plan {
  Plan({
    required this.id,
    required this.nombre,
    required this.precio,
    required this.moneda,
    required this.periodoDias,
    required this.activo,
  });

  final int id;
  final String nombre;
  final String precio; // Decimal serializado como string
  final String moneda;
  final int periodoDias;
  final bool activo;

  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
        id: j['id'] as int,
        nombre: (j['nombre'] ?? '') as String,
        precio: '${j['precio'] ?? '0'}',
        moneda: (j['moneda'] ?? 'USD') as String,
        periodoDias: (j['periodo_dias'] ?? 0) as int,
        activo: (j['activo'] ?? true) as bool,
      );
}

class Pago {
  Pago({
    required this.id,
    required this.monto,
    required this.moneda,
    required this.estado,
    required this.fecha,
  });

  final int id;
  final String monto;
  final String moneda;
  final String estado;
  final DateTime fecha;

  factory Pago.fromJson(Map<String, dynamic> j) => Pago(
        id: j['id'] as int,
        monto: '${j['monto'] ?? '0'}',
        moneda: (j['moneda'] ?? 'USD') as String,
        estado: (j['estado'] ?? '') as String,
        fecha: DateTime.parse(j['created_at'] as String),
      );
}

class SuscripcionEstado {
  SuscripcionEstado({
    required this.estado,
    this.planId,
    this.fechaInicio,
    this.fechaFin,
  });

  final String estado;
  final int? planId;
  final DateTime? fechaInicio;
  final DateTime? fechaFin;

  bool get activa => estado == 'ACTIVA';

  static DateTime? _date(dynamic v) => v == null ? null : DateTime.parse(v as String);

  factory SuscripcionEstado.fromJson(Map<String, dynamic> j) => SuscripcionEstado(
        estado: (j['estado'] ?? 'SIN_SUSCRIPCION') as String,
        planId: j['plan_id'] as int?,
        fechaInicio: _date(j['fecha_inicio']),
        fechaFin: _date(j['fecha_fin']),
      );
}
