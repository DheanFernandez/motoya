import 'package:flutter/material.dart';

import '../services/supa.dart';
import 'conductor/conductor_home.dart';
import 'pasajero/pasajero_home.dart';

/// Lee el perfil y abre la pantalla del rol (pasajero o conductor).
class InicioRouter extends StatefulWidget {
  const InicioRouter({super.key});

  @override
  State<InicioRouter> createState() => _InicioRouterState();
}

class _InicioRouterState extends State<InicioRouter> {
  late Future<Map<String, dynamic>?> _perfil;

  @override
  void initState() {
    super.initState();
    _perfil = _cargar();
  }

  Future<Map<String, dynamic>?> _cargar() async {
    // El perfil lo crea un trigger; reintenta un par de veces por si tarda.
    for (var i = 0; i < 3; i++) {
      final p =
          await supa.from('perfiles').select().eq('id', miId).maybeSingle();
      if (p != null) return p;
      await Future.delayed(const Duration(seconds: 1));
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _perfil,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        final perfil = snap.data;
        if (snap.hasError || perfil == null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(snap.hasError
                      ? 'Error: ${mensajeError(snap.error!)}'
                      : 'No se encontró tu perfil. ¿Ejecutaste el script SQL?'),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: () => supa.auth.signOut(),
                      child: const Text('Cerrar sesión')),
                ]),
              ),
            ),
          );
        }
        return perfil['rol'] == 'conductor'
            ? ConductorHome(perfil: perfil)
            : PasajeroHome(perfil: perfil);
      },
    );
  }
}
