import '../api/api_client.dart';
import '../models/tribunal.dart';

/// CU-17: preguntas del tribunal, enviar respuesta y obtener su evaluación.
class TribunalService {
  TribunalService(this._api);
  final ApiClient _api;

  Future<List<Sesion>> sesiones() async {
    final res = await _api.get('/simulaciones') as List;
    return res.map((e) => Sesion.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<Pregunta>> preguntas(int sesionId) async {
    final res = await _api.get('/tribunal/sesiones/$sesionId/preguntas') as List;
    return res.map((e) => Pregunta.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Genera el set de preguntas (una sola vez por sesión).
  Future<List<Pregunta>> generarPreguntas(int sesionId) async {
    final res = await _api.post('/tribunal/sesiones/$sesionId/preguntas', body: {}) as List;
    return res.map((e) => Pregunta.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Envía la respuesta y devuelve su evaluación (CU-17).
  Future<Evaluacion> responder(int preguntaId, String texto) async => Evaluacion.fromJson(
        await _api.post('/tribunal/preguntas/$preguntaId/respuesta', body: {'texto': texto})
            as Map<String, dynamic>,
      );

  /// Evaluación ya generada de una pregunta (404 si aún no se respondió).
  Future<Evaluacion?> evaluacion(int preguntaId) async {
    try {
      final res = await _api.get('/tribunal/preguntas/$preguntaId/evaluacion');
      return res == null ? null : Evaluacion.fromJson(res as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }
}
