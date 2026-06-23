import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../state/app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// CU-01: ver/editar perfil, cambiar foto y cerrar sesión.
class PerfilScreen extends StatefulWidget {
  const PerfilScreen({super.key});

  @override
  State<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends State<PerfilScreen> {
  bool _ocupado = false;

  Future<void> _editarNombre() async {
    final scope = AppScope.of(context);
    final ctrl = TextEditingController(text: scope.session.user?.nombre ?? '');
    final nuevo = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Editar nombre'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Nombre')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (nuevo == null || nuevo.isEmpty) return;
    setState(() => _ocupado = true);
    try {
      final u = await scope.services.auth.actualizarNombre(nuevo);
      scope.session.setUser(u);
      if (mounted) mostrarOk(context, 'Perfil actualizado');
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cambiarFoto() async {
    final scope = AppScope.of(context);
    final res = await FilePicker.pickFiles(type: FileType.image, withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    if (f.bytes == null) return;
    setState(() => _ocupado = true);
    try {
      final u = await scope.services.auth.subirFoto(f.name, f.bytes!);
      scope.session.setUser(u);
      if (mounted) mostrarOk(context, 'Foto actualizada');
    } catch (e) {
      if (mounted) mostrarError(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cerrarSesion() async {
    final scope = AppScope.of(context);
    await scope.services.auth.logout();
    scope.session.setUser(null);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: scope.session,
      builder: (context, _) {
        final user = scope.session.user;
        final foto = user?.fotoPerfilUrl;
        final fotoUrl = (foto != null && foto.startsWith('http'))
            ? foto
            : (foto != null ? '${Config.baseUrl.replaceFirst('/api/v1', '')}$foto' : null);
        return Scaffold(
          appBar: AppBar(title: const Text('Mi perfil')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const SizedBox(height: 8),
              Center(
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 48,
                      backgroundColor: const Color(0xFFE2E8F0),
                      backgroundImage: fotoUrl != null ? NetworkImage(fotoUrl) : null,
                      child: fotoUrl == null
                          ? const Icon(Icons.person, size: 48, color: slate500)
                          : null,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: slate900,
                        child: IconButton(
                          iconSize: 16,
                          color: Colors.white,
                          icon: const Icon(Icons.camera_alt),
                          onPressed: _ocupado ? null : _cambiarFoto,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(user?.nombre ?? '',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
              Center(child: Text(user?.email ?? '', style: const TextStyle(color: slate500))),
              const SizedBox(height: 24),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: const Text('Editar nombre'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _ocupado ? null : _editarNombre,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.image_outlined),
                      title: const Text('Cambiar foto de perfil'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _ocupado ? null : _cambiarFoto,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _cerrarSesion,
                icon: const Icon(Icons.logout, color: Color(0xFFE11D48)),
                label: const Text('Cerrar sesión', style: TextStyle(color: Color(0xFFE11D48))),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ],
          ),
        );
      },
    );
  }
}
