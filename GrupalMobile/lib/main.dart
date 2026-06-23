import 'package:flutter/material.dart';

import 'src/api/api_client.dart';
import 'src/api/auth_store.dart';
import 'src/config.dart';
import 'src/state/app_scope.dart';
import 'src/state/session.dart';
import 'src/ui/home_shell.dart';
import 'src/ui/login_screen.dart';
import 'src/ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AuthStore();
  await store.load();
  final services = Services(store, ApiClient(store));
  final session = Session();

  // Restaura la sesión si hay un token guardado y sigue siendo válido.
  if (store.isLoggedIn) {
    try {
      session.setUser(await services.auth.me());
    } catch (_) {
      await store.clear();
    }
  }

  runApp(TesisGuardApp(services: services, session: session));
}

class TesisGuardApp extends StatelessWidget {
  const TesisGuardApp({super.key, required this.services, required this.session});

  final Services services;
  final Session session;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      session: session,
      child: MaterialApp(
        title: Config.appNombre,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: ListenableBuilder(
          listenable: session,
          builder: (context, _) =>
              session.loggedIn ? const HomeShell() : const LoginScreen(),
        ),
      ),
    );
  }
}
