import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'theme.dart';

final _fmt = DateFormat('dd/MM/yyyy HH:mm');
String fmtFecha(DateTime? d) => d == null ? '—' : _fmt.format(d.toLocal());

/// Chip de estado/nivel con color semántico.
class EstadoChip extends StatelessWidget {
  const EstadoChip(this.texto, {super.key, this.color});
  final String texto;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? estadoColor(texto);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texto,
        style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Vista de estado vacío / error reutilizable.
class MensajeCentral extends StatelessWidget {
  const MensajeCentral(this.texto, {super.key, this.icono, this.accion});
  final String texto;
  final IconData? icono;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono ?? Icons.inbox_outlined, size: 48, color: slate500),
            const SizedBox(height: 12),
            Text(texto, textAlign: TextAlign.center, style: const TextStyle(color: slate500)),
            if (accion != null) ...[const SizedBox(height: 16), accion!],
          ],
        ),
      ),
    );
  }
}

void mostrarError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('$e'), backgroundColor: const Color(0xFFE11D48)),
  );
}

void mostrarOk(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), backgroundColor: emerald),
  );
}
