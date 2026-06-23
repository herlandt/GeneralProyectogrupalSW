import 'package:flutter/material.dart';

import 'dashboard_screen.dart';
import 'documentos_screen.dart';
import 'pagos_screen.dart';
import 'perfil_screen.dart';
import 'tribunal_screen.dart';

/// Navegación principal del estudiante (los 9 CU del móvil se reparten en 5 destinos).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _pantallas = [
    DashboardScreen(), // CU-06
    DocumentosScreen(), // CU-08/09/10/11
    TribunalScreen(), // CU-17
    PagosScreen(), // CU-03/04
    PerfilScreen(), // CU-01
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pantallas),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.description_outlined), label: 'Documentos'),
          NavigationDestination(icon: Icon(Icons.gavel_outlined), label: 'Tribunal'),
          NavigationDestination(icon: Icon(Icons.credit_card_outlined), label: 'Pagos'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Perfil'),
        ],
      ),
    );
  }
}
