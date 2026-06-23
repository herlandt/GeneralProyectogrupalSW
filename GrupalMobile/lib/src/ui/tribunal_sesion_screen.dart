import 'package:flutter/material.dart';

import '../models/tribunal.dart';
import '../state/app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// CU-16/17: generar/listar preguntas, responder y ver la EVALUACIÓN de cada respuesta.
class TribunalSesionScreen extends StatefulWidget {
  const TribunalSesionScreen({super.key, required this.sesion});

  final Sesion sesion;

  @override
  State<TribunalSesionScreen> createState() => _TribunalSesionScreenState();
}

class _TribunalSesionScreenState extends State<TribunalSesionScreen> {
  bool _cargando = true;
  bool _generando = false;
  String? _error;
  List<Pregunta> _preguntas = [];
  final Map<int, Evaluacion?> _evaluaciones = {};
  final Map<int, TextEditingController> _ctrls = {};
  final Set<int> _enviando = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final t = AppScope.of(context).services.tribunal;
    try {
      final preguntas = await t.preguntas(widget.sesion.id);
      final evals = await Future.wait(preguntas.map((p) => t.evaluacion(p.id)));
      _evaluaciones.clear();
      for (var i = 0; i < preguntas.length; i++) {
        _evaluaciones[preguntas[i].id] = evals[i];
        _ctrls.putIfAbsent(preguntas[i].id, () => TextEditingController());
      }
      setState(() {
        _preguntas = preguntas;
        _cargando = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  Future<void> _generar() async {
    setState(() => _generando = true);
    try {
      await AppScope.of(context).services.tribunal.generarPreguntas(widget.sesion.id);
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _generando = false);
    }
  }

  Future<void> _responder(Pregunta p) async {
    final texto = _ctrls[p.id]?.text.trim() ?? '';
    if (texto.isEmpty) {
      mostrarError(context, 'Escribe tu respuesta primero.');
      return;
    }
    setState(() => _enviando.add(p.id));
    try {
      final eval = await AppScope.of(context).services.tribunal.responder(p.id, texto);
      setState(() => _evaluaciones[p.id] = eval);
      if (mounted) mostrarOk(context, 'Respuesta evaluada');
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _enviando.remove(p.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Defensa #${widget.sesion.id}')),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? MensajeCentral('No se pudo cargar el tribunal.\n$_error',
                  icono: Icons.error_outline,
                  accion: FilledButton(onPressed: _cargar, child: const Text('Reintentar')))
              : _preguntas.isEmpty
                  ? MensajeCentral(
                      'Esta simulación aún no tiene preguntas.',
                      icono: Icons.help_outline,
                      accion: FilledButton.icon(
                        onPressed: _generando ? null : _generar,
                        icon: _generando
                            ? const SizedBox(
                                height: 18, width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.auto_awesome),
                        label: const Text('Generar preguntas'),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _preguntas.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _preguntaCard(_preguntas[i]),
                      ),
                    ),
    );
  }

  Widget _preguntaCard(Pregunta p) {
    final eval = _evaluaciones[p.id];
    final enviando = _enviando.contains(p.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pregunta ${p.orden}',
                style: const TextStyle(color: slate500, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(p.texto, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 12),
            if (eval != null)
              _evaluacionView(eval)
            else ...[
              TextField(
                controller: _ctrls[p.id],
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  hintText: 'Escribe tu respuesta…',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: enviando ? null : () => _responder(p),
                icon: enviando
                    ? const SizedBox(
                        height: 18, width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send),
                label: const Text('Responder y evaluar'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _evaluacionView(Evaluacion e) {
    final p = e.puntuacionNum;
    final color = p >= 7 ? emerald : (p >= 4 ? const Color(0xFFD97706) : const Color(0xFFE11D48));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${e.puntuacion} / 10',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
              const Spacer(),
              if (e.profundidad != null && e.profundidad!.isNotEmpty)
                EstadoChip('Profundidad: ${e.profundidad}', color: color),
            ],
          ),
          if (e.observaciones != null && e.observaciones!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(e.observaciones!, style: const TextStyle(color: Color(0xFF334155))),
          ],
        ],
      ),
    );
  }
}
