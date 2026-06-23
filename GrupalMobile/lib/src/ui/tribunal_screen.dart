import 'package:flutter/material.dart';

import '../models/tribunal.dart';
import '../state/app_scope.dart';
import 'theme.dart';
import 'tribunal_sesion_screen.dart';
import 'widgets.dart';

/// Lista de simulaciones; al entrar se ven preguntas y la evaluación de respuestas (CU-17).
class TribunalScreen extends StatefulWidget {
  const TribunalScreen({super.key});

  @override
  State<TribunalScreen> createState() => _TribunalScreenState();
}

class _TribunalScreenState extends State<TribunalScreen> {
  bool _cargando = true;
  String? _error;
  List<Sesion> _sesiones = [];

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
    try {
      final s = await AppScope.of(context).services.tribunal.sesiones();
      s.sort((a, b) => b.fechaInicio.compareTo(a.fechaInicio));
      setState(() {
        _sesiones = s;
        _cargando = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tribunal virtual'),
        actions: [IconButton(onPressed: _cargar, icon: const Icon(Icons.refresh))],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? MensajeCentral('No se pudieron cargar las simulaciones.\n$_error',
                  icono: Icons.error_outline,
                  accion: FilledButton(onPressed: _cargar, child: const Text('Reintentar')))
              : _sesiones.isEmpty
                  ? const MensajeCentral(
                      'No tienes simulaciones.\nInicia una desde la web para practicar tu defensa.',
                      icono: Icons.gavel_outlined,
                    )
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _sesiones.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final s = _sesiones[i];
                          return Card(
                            child: ListTile(
                              leading: const Icon(Icons.gavel_outlined, color: slate900),
                              title: Text('Simulación #${s.id} · ${s.nivelDificultad}'),
                              subtitle: Text(fmtFecha(s.fechaInicio)),
                              trailing: EstadoChip(s.estado),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => TribunalSesionScreen(sesion: s),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
