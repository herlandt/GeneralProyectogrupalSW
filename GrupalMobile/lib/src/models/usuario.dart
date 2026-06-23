/// Usuario autenticado (UsuarioRead).
class Usuario {
  Usuario({
    required this.id,
    required this.nombre,
    required this.email,
    required this.rol,
    required this.activo,
    this.fotoPerfilUrl,
  });

  final int id;
  final String nombre;
  final String email;
  final String rol;
  final bool activo;
  final String? fotoPerfilUrl;

  bool get esEstudiante => rol == 'ESTUDIANTE';

  factory Usuario.fromJson(Map<String, dynamic> j) => Usuario(
        id: j['id'] as int,
        nombre: (j['nombre'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        rol: (j['rol'] ?? 'ESTUDIANTE') as String,
        activo: (j['activo'] ?? true) as bool,
        fotoPerfilUrl: j['foto_perfil_url'] as String?,
      );
}
