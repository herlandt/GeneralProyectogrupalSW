import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/pagos.dart';
import '../state/app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// CU-03 (suscribirse vía Stripe) y CU-04 (historial de pagos + estado).
class PagosScreen extends StatefulWidget {
  const PagosScreen({super.key});

  @override
  State<PagosScreen> createState() => _PagosScreenState();
}

class _PagosScreenState extends State<PagosScreen> {
  bool _cargando = true;
  String? _error;
  SuscripcionEstado? _suscripcion;
  List<Plan> _planes = [];
  List<Pago> _historial = [];
  int? _procesando; // plan_id en checkout

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final s = AppScope.of(context).services.pagos;
    try {
      final res = await Future.wait([s.miSuscripcion(), s.planes(), s.historial()]);
      setState(() {
        _suscripcion = res[0] as SuscripcionEstado?;
        _planes = res[1] as List<Plan>;
        _historial = res[2] as List<Pago>;
        _cargando = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  Future<void> _pagar(Plan plan) async {
    setState(() => _procesando = plan.id);
    final s = AppScope.of(context).services.pagos;
    try {
      final url = await s.checkout(plan.id);
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok && mounted) mostrarError(context, 'No se pudo abrir el pago.');
      if (mounted) {
        showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Completa el pago'),
            content: const Text(
              'Termina el pago en el navegador. Al volver, toca "Actualizar" para ver tu '
              'suscripción activa.',
            ),
            actions: [
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  _cargar();
                },
                child: const Text('Actualizar'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _procesando = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Suscripción y pagos'),
        actions: [IconButton(onPressed: _cargar, icon: const Icon(Icons.refresh))],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? MensajeCentral('No se pudieron cargar los pagos.\n$_error',
                  icono: Icons.error_outline,
                  accion: FilledButton(onPressed: _cargar, child: const Text('Reintentar')))
              : RefreshIndicator(
                  onRefresh: _cargar,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _seccionSuscripcion(),
                      const SizedBox(height: 20),
                      const Text('Planes disponibles',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 8),
                      ..._planes.map(_planCard),
                      const SizedBox(height: 20),
                      const Text('Historial de pagos',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 8),
                      if (_historial.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Text('Aún no tienes pagos.', style: TextStyle(color: slate500)),
                        )
                      else
                        ..._historial.map(_pagoTile),
                    ],
                  ),
                ),
    );
  }

  Widget _seccionSuscripcion() {
    final estado = _suscripcion?.estado ?? 'SIN_SUSCRIPCION';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Mi suscripción', style: TextStyle(color: slate500, fontSize: 13)),
                const SizedBox(height: 6),
                if (_suscripcion?.fechaFin != null)
                  Text('Vence: ${fmtFecha(_suscripcion!.fechaFin)}',
                      style: const TextStyle(color: slate500, fontSize: 12)),
              ],
            ),
            EstadoChip(estado),
          ],
        ),
      ),
    );
  }

  Widget _planCard(Plan p) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  Text('${p.precio} ${p.moneda} · ${p.periodoDias} días',
                      style: const TextStyle(color: slate500, fontSize: 13)),
                ],
              ),
            ),
            FilledButton(
              onPressed: _procesando == p.id ? null : () => _pagar(p),
              style: FilledButton.styleFrom(backgroundColor: emerald, minimumSize: const Size(96, 44)),
              child: _procesando == p.id
                  ? const SizedBox(
                      height: 18, width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Pagar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pagoTile(Pago p) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text('${p.monto} ${p.moneda}'),
        subtitle: Text(fmtFecha(p.fecha)),
        trailing: EstadoChip(p.estado),
      ),
    );
  }
}
