import 'package:flutter/widgets.dart';

import '../api/api_client.dart';
import '../api/auth_store.dart';
import '../services/auth_service.dart';
import '../services/dashboard_service.dart';
import '../services/documentos_service.dart';
import '../services/pagos_service.dart';
import '../services/tribunal_service.dart';
import 'session.dart';

/// Contenedor de servicios de la app (un único [ApiClient] compartido).
class Services {
  Services(AuthStore store, ApiClient api)
      : auth = AuthService(api, store),
        pagos = PagosService(api),
        documentos = DocumentosService(api),
        tribunal = TribunalService(api),
        dashboard = DashboardService(api);

  final AuthService auth;
  final PagosService pagos;
  final DocumentosService documentos;
  final TribunalService tribunal;
  final DashboardService dashboard;
}

/// Expone servicios + sesión a todo el árbol de widgets.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.services,
    required this.session,
    required super.child,
  });

  final Services services;
  final Session session;

  // Sin crear dependencia (los servicios/sesión son estables): seguro desde initState.
  static AppScope of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}
