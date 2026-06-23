import 'package:flutter/material.dart';

import '../models/dashboard.dart';
import '../state/app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// CU-06: Dashboard personal de progreso.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<Dashboard> _future;

  @override
  void initState() {
    super.initState();
    _future = AppScope.of(context).services.dashboard.obtener();
  }

  void _recargar() =>
      setState(() => _future = AppScope.of(context).services.dashboard.obtener());

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).session.user;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi progreso')),
      body: RefreshIndicator(
        onRefresh: () async => _recargar(),
        child: FutureBuilder<Dashboard>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(children: [
                const SizedBox(height: 80),
                MensajeCentral(
                  'No se pudo cargar el dashboard.\n${snap.error}',
                  icono: Icons.error_outline,
                  accion: FilledButton(onPressed: _recargar, child: const Text('Reintentar')),
                ),
              ]);
            }
            final d = snap.data!;
            final cuenta = d.cuenta;
            final susc = d.suscripcion;
            final pagos = d.pagos;
            final avance = d.avance;
            final documentos = d.documentos;
            final simulaciones = d.simulaciones;
            final biometrico = d.biometrico;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Hola, ${user?.nombre ?? 'estudiante'} 👋',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                if (susc != null)
                  _Card(
                    titulo: 'Suscripción',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        EstadoChip('${susc['estado'] ?? 'SIN_SUSCRIPCION'}'),
                        if (susc['fecha_fin'] != null)
                          Text('Vence: ${fmtFecha(DateTime.tryParse('${susc['fecha_fin']}'))}',
                              style: const TextStyle(color: slate500, fontSize: 13)),
                      ],
                    ),
                  ),
                if (documentos != null)
                  _Card(
                    titulo: 'Documentos',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _Metric('${documentos['total_documentos'] ?? 0}', 'Documentos', slate900),
                            _Metric('${documentos['total_versiones'] ?? 0}', 'Versiones', slate900),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('Último nivel: ${documentos['ultimo_nivel'] ?? '—'}',
                            style: const TextStyle(color: slate500, fontSize: 13)),
                      ],
                    ),
                  ),
                if (simulaciones != null)
                  _Card(
                    titulo: 'Simulaciones',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Metric('${simulaciones['total_sesiones'] ?? 0}', 'Sesiones', slate900),
                        const SizedBox(height: 6),
                        Text('Último nivel de defensa: ${simulaciones['ultimo_nivel_defensa'] ?? '—'}',
                            style: const TextStyle(color: slate500, fontSize: 13)),
                      ],
                    ),
                  ),
                if (biometrico != null)
                  _Card(
                    titulo: 'Oratoria (biométrico)',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _Metric('${biometrico['muletillas_total'] ?? 0}', 'Muletillas',
                                const Color(0xFFD97706)),
                            _Metric('${biometrico['silencios_largos_total'] ?? 0}', 'Silencios',
                                const Color(0xFFD97706)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('Mayor fallo: ${biometrico['mayor_fallo'] ?? '—'}',
                            style: const TextStyle(color: slate500, fontSize: 13)),
                      ],
                    ),
                  ),
                if (avance != null)
                  _Card(
                    titulo: 'Avance de documentos',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _Metric('${avance['aprobadas'] ?? 0}', 'Aprobadas', emerald),
                        _Metric('${avance['pendientes'] ?? 0}', 'Pendientes', const Color(0xFFD97706)),
                        _Metric('${avance['rechazadas'] ?? 0}', 'Rechazadas', const Color(0xFFE11D48)),
                      ],
                    ),
                  ),
                if (pagos != null)
                  _Card(
                    titulo: 'Pagos',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Total de pagos: ${pagos['total_pagos'] ?? 0}'),
                        if (pagos['ultimo_pago'] is Map) ...[
                          const SizedBox(height: 6),
                          Builder(builder: (_) {
                            final up = (pagos['ultimo_pago'] as Map);
                            return Text(
                              'Último: ${up['monto']} ${up['moneda']} · ${up['estado']}',
                              style: const TextStyle(color: slate500, fontSize: 13),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                if (cuenta != null)
                  _Card(
                    titulo: 'Cuenta',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${cuenta['email'] ?? ''}'),
                        if (cuenta['miembro_desde'] != null)
                          Text('Miembro desde: ${fmtFecha(DateTime.tryParse('${cuenta['miembro_desde']}'))}',
                              style: const TextStyle(color: slate500, fontSize: 13)),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.titulo, required this.child});
  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo,
                style: const TextStyle(fontWeight: FontWeight.w600, color: slate500, fontSize: 13)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.valor, this.label, this.color);
  final String valor;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(valor, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color)),
        Text(label, style: const TextStyle(color: slate500, fontSize: 12)),
      ],
    );
  }
}
