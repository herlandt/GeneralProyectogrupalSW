import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/documentos.dart';
import '../state/app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// CU-09 (nueva versión), CU-08 (analizar + polling), enlace a CU-10 (resultado).
class DocumentoDetalleScreen extends StatefulWidget {
  const DocumentoDetalleScreen({super.key, required this.documento});

  final Documento documento;

  @override
  State<DocumentoDetalleScreen> createState() => _DocumentoDetalleScreenState();
}

class _DocumentoDetalleScreenState extends State<DocumentoDetalleScreen> {
  bool _cargando = true;
  String? _error;
  List<Version> _versiones = [];
  final Set<int> _analizando = {};
  bool _subiendo = false;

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
      final vs = await AppScope.of(context).services.documentos.versiones(widget.documento.id);
      vs.sort((a, b) => b.numeroVersion.compareTo(a.numeroVersion));
      setState(() {
        _versiones = vs;
        _cargando = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  Future<void> _nuevaVersion() async {
    final docs = AppScope.of(context).services.documentos;
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx'],
      withData: true,
    );
    if (res == null || res.files.isEmpty || res.files.first.bytes == null) return;
    final f = res.files.first;
    setState(() => _subiendo = true);
    try {
      final v = await docs.nuevaVersion(widget.documento.id, f.name, f.bytes!);
      if (mounted) mostrarOk(context, 'Versión v${v.numeroVersion} subida');
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  /// CU-08: dispara el análisis y hace polling hasta COMPLETADO/ERROR.
  Future<void> _analizar(Version v) async {
    setState(() => _analizando.add(v.id));
    final s = AppScope.of(context).services.documentos;
    try {
      await s.analizar(v.id);
      for (var i = 0; i < 40; i++) {
        await Future.delayed(const Duration(seconds: 3));
        if (!mounted) return;
        final est = await s.estado(v.id);
        if (est.completado || est.conError) break;
      }
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _analizando.remove(v.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.documento.titulo)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _subiendo ? null : _nuevaVersion,
        backgroundColor: slate900,
        foregroundColor: Colors.white,
        icon: _subiendo
            ? const SizedBox(
                height: 18, width: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.add),
        label: const Text('Nueva versión'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? MensajeCentral('No se pudieron cargar las versiones.\n$_error',
                  icono: Icons.error_outline,
                  accion: FilledButton(onPressed: _cargar, child: const Text('Reintentar')))
              : RefreshIndicator(
                  onRefresh: _cargar,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _versiones.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _versionCard(_versiones[i]),
                  ),
                ),
    );
  }

  Widget _versionCard(Version v) {
    final analizando = _analizando.contains(v.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Versión ${v.numeroVersion} · ${v.formato}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                EstadoChip(analizando ? 'EN_PROCESO' : v.estadoAnalisis),
              ],
            ),
            const SizedBox(height: 4),
            Text(fmtFecha(v.createdAt), style: const TextStyle(color: slate500, fontSize: 12)),
            if (v.nivelDocumento != null) ...[
              const SizedBox(height: 6),
              Text('Nivel: ${v.nivelDocumento}',
                  style: TextStyle(
                      color: nivelColor(v.nivelDocumento!),
                      fontWeight: FontWeight.w600,
                      fontSize: 13)),
            ],
            if (v.resumen != null && v.resumen!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(v.resumen!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: slate500, fontSize: 12)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                if (v.completado)
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ResultadoAuditoriaScreen(version: v),
                        ),
                      ),
                      icon: const Icon(Icons.assignment_turned_in_outlined),
                      label: const Text('Ver resultado'),
                    ),
                  )
                else
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: analizando ? null : () => _analizar(v),
                      style: FilledButton.styleFrom(backgroundColor: emerald),
                      icon: analizando
                          ? const SizedBox(
                              height: 18, width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.analytics_outlined),
                      label: Text(analizando
                          ? 'Analizando…'
                          : (v.conError ? 'Reintentar análisis' : 'Analizar')),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// CU-10: resultado de la auditoría (nivel + observaciones).
class ResultadoAuditoriaScreen extends StatefulWidget {
  const ResultadoAuditoriaScreen({super.key, required this.version});

  final Version version;

  @override
  State<ResultadoAuditoriaScreen> createState() => _ResultadoAuditoriaScreenState();
}

class _ResultadoAuditoriaScreenState extends State<ResultadoAuditoriaScreen> {
  late Future<ResultadoAuditoria> _future;

  @override
  void initState() {
    super.initState();
    _future = AppScope.of(context).services.documentos.resultado(widget.version.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Resultado · v${widget.version.numeroVersion}')),
      body: FutureBuilder<ResultadoAuditoria>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return MensajeCentral('No se pudo cargar el resultado.\n${snap.error}',
                icono: Icons.error_outline);
          }
          final r = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Nivel del documento', style: TextStyle(color: slate500)),
                      const SizedBox(height: 6),
                      Text(r.nivelDocumento,
                          style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: nivelColor(r.nivelDocumento))),
                      if (r.resumen != null && r.resumen!.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(r.resumen!, style: const TextStyle(color: Color(0xFF334155))),
                      ],
                    ],
                  ),
                ),
              ),
              if (r.comparacion != null) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Comparación con la versión anterior '
                          '(v${r.comparacion!['version_anterior_numero']})',
                          style: const TextStyle(color: slate500, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${r.comparacion!['nivel_anterior']} → '
                          '${r.comparacion!['nivel_actual']} · '
                          '${_tendenciaTexto('${r.comparacion!['tendencia']}')}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text('Observaciones (${r.observaciones.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              if (r.observaciones.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Sin observaciones. ¡Bien!', style: TextStyle(color: slate500)),
                )
              else
                ...r.observaciones.map(_obs),
            ],
          );
        },
      ),
    );
  }

  String _tendenciaTexto(String t) {
    switch (t) {
      case 'mejoro':
        return 'Mejoró ↑';
      case 'empeoro':
        return 'Empeoró ↓';
      default:
        return 'Sin cambios →';
    }
  }

  Widget _obs(Observacion o) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                EstadoChip(o.categoria, color: slate900),
                const SizedBox(width: 8),
                EstadoChip(o.severidad),
              ],
            ),
            const SizedBox(height: 8),
            Text(o.descripcion),
            if (o.ubicacion != null && o.ubicacion!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Ubicación: ${o.ubicacion}',
                  style: const TextStyle(color: slate500, fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }
}
