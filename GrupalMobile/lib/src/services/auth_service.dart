import '../api/api_client.dart';
import '../api/auth_store.dart';
import '../models/usuario.dart';

/// CU-01: registro, login, perfil y foto.
class AuthService {
  AuthService(this._api, this._store);
  final ApiClient _api;
  final AuthStore _store;

  Future<Usuario> login(String email, String password) async {
    final res = await _api.postForm('/auth/login', {
      'username': email,
      'password': password,
    }) as Map<String, dynamic>;
    await _store.save(res['access_token'] as String);
    return me();
  }

  Future<Usuario> register(String nombre, String email, String password) async {
    await _api.post('/auth/register', body: {
      'nombre': nombre,
      'email': email,
      'password': password,
    });
    return login(email, password);
  }

  Future<Usuario> me() async =>
      Usuario.fromJson(await _api.get('/usuarios/me') as Map<String, dynamic>);

  Future<Usuario> actualizarNombre(String nombre) async => Usuario.fromJson(
        await _api.patch('/usuarios/me', body: {'nombre': nombre}) as Map<String, dynamic>,
      );

  Future<Usuario> subirFoto(String filename, List<int> bytes) async => Usuario.fromJson(
        await _api.postMultipart(
          '/usuarios/me/foto',
          field: 'file',
          filename: filename,
          bytes: bytes,
        ) as Map<String, dynamic>,
      );

  Future<void> logout() => _store.clear();
}
