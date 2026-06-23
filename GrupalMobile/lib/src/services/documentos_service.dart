import '../api/api_client.dart';
import '../models/documentos.dart';

/// CU-08 (análisis), CU-09 (nueva versión), CU-10 (resultado), CU-11 (historial).
class DocumentosService {
  DocumentosService(this._api);
  final ApiClient _api;

  Future<List<Documento>> listar() async {
    final res = await _api.get('/documentos') as List;
    return res.map((e) => Documento.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<Version>> versiones(int documentoId) async {
    final res = await _api.get('/documentos/$documentoId/versiones') as List;
    return res.map((e) => Version.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// CU-08: sube el documento inicial (multipart: titulo + file).
  Future<Version> subirDocumento(String titulo, String filename, List<int> bytes) async =>
      Version.fromJson(
        await _api.postMultipart(
          '/documentos',
          field: 'file',
          filename: filename,
          bytes: bytes,
          fields: {'titulo': titulo},
        ) as Map<String, dynamic>,
      );

  /// CU-09: sube una nueva versión a un documento existente.
  Future<Version> nuevaVersion(int documentoId, String filename, List<int> bytes) async =>
      Version.fromJson(
        await _api.postMultipart(
          '/documentos/$documentoId/versiones',
          field: 'file',
          filename: filename,
          bytes: bytes,
        ) as Map<String, dynamic>,
      );

  /// CU-08: dispara el análisis (asíncrono e idempotente).
  Future<EstadoAnalisis> analizar(int versionId) async => EstadoAnalisis.fromJson(
        await _api.post('/auditoria/versiones/$versionId/analizar', body: {})
            as Map<String, dynamic>,
      );

  Future<EstadoAnalisis> estado(int versionId) async => EstadoAnalisis.fromJson(
        await _api.get('/auditoria/versiones/$versionId/estado') as Map<String, dynamic>,
      );

  /// CU-10: resultado completo (nivel + observaciones).
  Future<ResultadoAuditoria> resultado(int versionId) async => ResultadoAuditoria.fromJson(
        await _api.get('/auditoria/versiones/$versionId/resultado') as Map<String, dynamic>,
      );
}
