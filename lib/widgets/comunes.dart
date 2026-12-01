import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'avatar.dart';

void mostrarMensaje(BuildContext context, String texto) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
}

Future<void> llamar(String telefono) =>
    launchUrl(Uri(scheme: 'tel', path: telefono));

/// Panel blanco inferior sobre el mapa.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Card(
        margin: const EdgeInsets.all(12),
        elevation: 6,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

/// Nombre, detalle y botón para llamar (HU-07).
class TarjetaPersona extends StatelessWidget {
  const TarjetaPersona(
      {super.key,
      required this.nombre,
      this.telefono,
      required this.detalle,
      this.fotoUrl});
  final String nombre;
  final String? telefono;
  final String detalle;
  final String? fotoUrl;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: AvatarUsuario(nombre: nombre, fotoUrl: fotoUrl, radio: 26),
      title: Text(nombre),
      subtitle: Text(telefono == null ? detalle : '$detalle\n$telefono'),
      isThreeLine: telefono != null,
      trailing: telefono == null
          ? null
          : IconButton.filledTonal(
              icon: const Icon(Icons.call), onPressed: () => llamar(telefono!)),
    );
  }
}

/// Línea de tiempo Aceptado → Llegué → En curso → Finalizado (HU-08).
class EstadosViaje extends StatelessWidget {
  const EstadosViaje({super.key, required this.estado});
  final String estado;

  static const _pasos = ['aceptado', 'llegue', 'en_curso', 'finalizado'];
  static const _nombres = ['Aceptado', 'Llegué', 'En curso', 'Finalizado'];

  @override
  Widget build(BuildContext context) {
    final actual = _pasos.indexOf(estado);
    final color = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        for (var i = 0; i < _pasos.length; i++)
          Expanded(
            child: Column(children: [
              Icon(i <= actual ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 18, color: i <= actual ? color : Colors.grey),
              Text(_nombres[i],
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          i == actual ? FontWeight.bold : FontWeight.normal)),
            ]),
          ),
      ],
    );
  }
}
