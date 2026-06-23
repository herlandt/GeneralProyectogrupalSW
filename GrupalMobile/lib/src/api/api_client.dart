import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import 'auth_store.dart';

/// Error de API con el código HTTP y un mensaje legible (extraído de `detail`).
class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;

  bool get requierePago => status == 402; // suscripción inactiva
  bool get noAutorizado => status == 401;

  @override
  String toString() => message;
}

/// Cliente HTTP de TesisGuard: añade el Bearer del [AuthStore] y normaliza errores.
class ApiClient {
  ApiClient(this._auth);
  final AuthStore _auth;

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = query?.map((k, v) => MapEntry(k, '$v'));
    return Uri.parse('${Config.baseUrl}$path').replace(queryParameters: q);
  }

  Map<String, String> _headers({bool json = true}) {
    final h = <String, String>{};
    if (json) h['Content-Type'] = 'application/json';
    final t = _auth.token;
    if (t != null && t.isNotEmpty) h['Authorization'] = 'Bearer $t';
    return h;
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    final r = await http.get(_uri(path, query), headers: _headers(json: false));
    return _process(r);
  }

  Future<dynamic> post(String path, {Object? body}) async {
    final r = await http.post(
      _uri(path),
      headers: _headers(),
      body: body == null ? null : jsonEncode(body),
    );
    return _process(r);
  }

  Future<dynamic> patch(String path, {Object? body}) async {
    final r = await http.patch(
      _uri(path),
      headers: _headers(),
      body: body == null ? null : jsonEncode(body),
    );
    return _process(r);
  }

  /// Login OAuth2: `application/x-www-form-urlencoded` con `username`/`password`.
  Future<dynamic> postForm(String path, Map<String, String> fields) async {
    final h = _headers(json: false);
    h['Content-Type'] = 'application/x-www-form-urlencoded';
    final r = await http.post(_uri(path), headers: h, body: fields);
    return _process(r);
  }

  /// Subida multipart (documento/versión/foto). [field] suele ser `file`.
  Future<dynamic> postMultipart(
    String path, {
    required String field,
    required String filename,
    required List<int> bytes,
    Map<String, String> fields = const {},
  }) async {
    final req = http.MultipartRequest('POST', _uri(path));
    final t = _auth.token;
    if (t != null && t.isNotEmpty) req.headers['Authorization'] = 'Bearer $t';
    req.fields.addAll(fields);
    req.files.add(http.MultipartFile.fromBytes(field, bytes, filename: filename));
    final r = await http.Response.fromStream(await req.send());
    return _process(r);
  }

  dynamic _process(http.Response r) {
    if (r.statusCode >= 200 && r.statusCode < 300) {
      if (r.bodyBytes.isEmpty) return null;
      return jsonDecode(utf8.decode(r.bodyBytes));
    }
    String msg;
    try {
      final body = jsonDecode(utf8.decode(r.bodyBytes));
      final detail = body is Map ? body['detail'] : null;
      msg = detail == null ? 'Error ${r.statusCode}' : '$detail';
    } catch (_) {
      msg = 'Error ${r.statusCode}';
    }
    throw ApiException(r.statusCode, msg);
  }
}
