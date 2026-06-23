import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/documentos.dart';
import '../state/app_scope.dart';
import 'documento_detalle_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// CU-11: historial de documentos. CU-08: subir un documento nuevo (inicia análisis).
class DocumentosScreen extends StatefulWidget {
  const DocumentosScreen({super.key});

  @override
  State<DocumentosScreen> createState() => _DocumentosScreenState();
}

class _DocumentosScreenState extends State<DocumentosScreen> {
  bool _cargando = true;
  String? _error;
  List<Documento> _docs = [];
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
      final docs = await AppScope.of(context).services.documentos.listar();
      setState(() {
        _docs = docs;
        _cargando = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  Future<void> _subirNuevo() async {
    final docs = AppScope.of(context).services.documentos;
    final tituloCtrl = TextEditingController();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Nuevo documento'),
        content: TextField(
          controller: tituloCtrl,
          decoration: const InputDecoration(labelText: 'Título del documento'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Elegir archivo'),
          ),
        ],
      ),
    );
    if (confirmar != true || tituloCtrl.text.trim().isEmpty) return;

    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx'],
      withData: true,
    );
    if (res == null || res.files.isEmpty || res.files.first.bytes == null) return;
    final f = res.files.first;

    setState(() => _subiendo = true);
    try {
      final version = await docs.subirDocumento(tituloCtrl.text.trim(), f.name, f.bytes!);
      if (mounted) mostrarOk(context, 'Documento subido (v${version.numeroVersion})');
      await _cargar();
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis documentos'),
        actions: [IconButton(onPressed: _cargar, icon: const Icon(Icons.refresh))],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _subiendo ? null : _subirNuevo,
        backgroundColor: slate900,
        foregroundColor: Colors.white,
        icon: _subiendo
            ? const SizedBox(
                height: 18, width: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.upload_file),
        label: const Text('Subir'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? MensajeCentral('No se pudieron cargar los documentos.\n$_error',
                  icono: Icons.error_outline,
                  accion: FilledButton(onPressed: _cargar, child: const Text('Reintentar')))
              : _docs.isEmpty
                  ? const MensajeCentral(
                      'Aún no tienes documentos.\nToca "Subir" para analizar tu primer documento.',
                      icono: Icons.description_outlined,
                    )
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _docs.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final d = _docs[i];
                          return Card(
                            child: ListTile(
                              leading: const Icon(Icons.description_outlined, color: slate900),
                              title: Text(d.titulo),
                              subtitle: Text('Actualizado: ${fmtFecha(d.updatedAt ?? d.createdAt)}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DocumentoDetalleScreen(documento: d),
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
