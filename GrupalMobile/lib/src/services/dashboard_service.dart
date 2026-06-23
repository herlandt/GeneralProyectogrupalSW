import '../api/api_client.dart';
import '../models/dashboard.dart';

/// CU-06: dashboard personal de progreso.
class DashboardService {
  DashboardService(this._api);
  final ApiClient _api;

  Future<Dashboard> obtener() async =>
      Dashboard.fromJson(await _api.get('/dashboard') as Map<String, dynamic>);
}
