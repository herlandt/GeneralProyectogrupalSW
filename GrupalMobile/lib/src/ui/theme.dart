import 'package:flutter/material.dart';

const slate900 = Color(0xFF0F172A);
const slate500 = Color(0xFF64748B);
const emerald = Color(0xFF059669);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: slate900,
    primary: slate900,
    secondary: emerald,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF8FAFC),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: slate900,
      elevation: 0.5,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: slate900,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

/// Color por nivel ALTO/MEDIO/BAJO (documento o defensa).
Color nivelColor(String nivel) {
  switch (nivel.toUpperCase()) {
    case 'ALTO':
      return emerald;
    case 'MEDIO':
      return const Color(0xFFD97706); // amber-600
    case 'BAJO':
      return const Color(0xFFE11D48); // rose-600
    default:
      return slate500;
  }
}

/// Color por estado de análisis / pago / suscripción.
Color estadoColor(String estado) {
  switch (estado.toUpperCase()) {
    case 'COMPLETADO':
    case 'PAGADO':
    case 'ACTIVA':
      return emerald;
    case 'EN_PROCESO':
    case 'PENDIENTE':
      return const Color(0xFFD97706);
    case 'ERROR':
    case 'FALLIDO':
    case 'EXPIRADA':
    case 'CANCELADA':
      return const Color(0xFFE11D48);
    default:
      return slate500;
  }
}
