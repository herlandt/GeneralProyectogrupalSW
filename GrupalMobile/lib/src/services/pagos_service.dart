import '../api/api_client.dart';
import '../models/pagos.dart';

/// CU-03 (método de pago / Stripe) y CU-04 (historial + suscripción).
class PagosService {
  PagosService(this._api);
  final ApiClient _api;

  Future<List<Plan>> planes() async {
    final res = await _api.get('/planes') as List;
    return res.map((e) => Plan.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Devuelve la URL de Stripe Checkout para abrir en el navegador.
  Future<String> checkout(int planId) async {
    final res = await _api.post('/pagos/checkout', body: {'plan_id': planId}) as Map<String, dynamic>;
    return res['checkout_url'] as String;
  }

  Future<SuscripcionEstado?> confirmar(String sessionId) async {
    final res = await _api.post('/pagos/confirmar', body: {'session_id': sessionId});
    return res == null ? null : SuscripcionEstado.fromJson(res as Map<String, dynamic>);
  }

  Future<SuscripcionEstado?> miSuscripcion() async {
    final res = await _api.get('/pagos/mi-suscripcion');
    return res == null ? null : SuscripcionEstado.fromJson(res as Map<String, dynamic>);
  }

  Future<List<Pago>> historial() async {
    final res = await _api.get('/pagos/historial') as List;
    return res.map((e) => Pago.fromJson(e as Map<String, dynamic>)).toList();
  }
}
