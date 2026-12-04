import 'package:flutter/material.dart';

import '../screens/historial_screen.dart';
import '../screens/pasajero/programar.dart';
import '../screens/perfil_screen.dart';
import '../screens/seguridad_screen.dart';
import 'avatar.dart';
import 'logo.dart';

/// Menú de las 3 líneas (pasajero y conductor): perfil, historial,
/// seguridad (solo pasajero) y cerrar sesión.
class MenuLateral extends StatelessWidget {
  const MenuLateral({
    super.key,
    required this.perfil,
    this.conductor,
    required this.onCerrarSesion,
    required this.onVolver,
    this.puedeCerrarSesion = true,
  });

  /// Fila de `perfiles`.
  final Map<String, dynamic> perfil;

  /// Fila de `conductores` (solo si es conductor).
  final Map<String, dynamic>? conductor;
  final Future<void> Function() onCerrarSesion;

  /// Se llama al volver de Mi perfil o Seguridad, para recargar los datos.
  final VoidCallback onVolver;
  final bool puedeCerrarSesion;

  bool get _esConductor => perfil['rol'] == 'conductor';

  Future<void> _abrir(BuildContext context, Widget pantalla) async {
    Navigator.pop(context); // cierra el menú
    await Navigator.push(context, MaterialPageRoute(builder: (_) => pantalla));
    onVolver();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final nombre = perfil['nombre'] as String? ?? '';
    return Drawer(
      child: Column(
        children: [
          // Cabecera con foto, nombre, rol y calificación
          Container(
            width: double.infinity,
            color: kAzulMotoYa,
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 24,
              20,
              20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AvatarUsuario(
                      nombre: nombre,
                      fotoUrl: perfil['foto_url'] as String?,
                      radio: 36,
                    ),
                    const Spacer(),
                    const LogoMotoYa(alto: 64, conFondo: false),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  nombre,
                  style: tt.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _Etiqueta(
                      icono: _esConductor ? Icons.two_wheeler : Icons.person,
                      texto: _esConductor ? 'Conductor' : 'Pasajero',
                    ),
                    if (_esConductor)
                      _Etiqueta(
                        icono: Icons.star,
                        texto: calificacion(conductor),
                      ),
                    if (_esConductor && conductor?['placa'] != null)
                      _Etiqueta(
                        icono: Icons.badge_outlined,
                        texto: conductor!['placa'] as String,
                      ),
                  ],
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: const Text('Mi perfil'),
            onTap: () => _abrir(context, const PerfilScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Historial de viajes'),
            onTap: () =>
                _abrir(context, HistorialScreen(esConductor: _esConductor)),
          ),
          if (!_esConductor)
            ListTile(
              leading: const Icon(Icons.event),
              title: const Text('Viajes programados'),
              onTap: () => _abrir(context, const ViajesProgramadosScreen()),
            ),
          if (!_esConductor)
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: const Text('Seguridad'),
              subtitle: const Text('Contacto de emergencia'),
              onTap: () => _abrir(context, const SeguridadScreen()),
            ),
          const Spacer(),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: ListTile(
              leading: Icon(
                Icons.logout,
                color: puedeCerrarSesion ? cs.error : null,
              ),
              title: Text(
                'Cerrar sesión',
                style: TextStyle(color: puedeCerrarSesion ? cs.error : null),
              ),
              subtitle: puedeCerrarSesion
                  ? null
                  : const Text('Termina tu viaje primero'),
              enabled: puedeCerrarSesion,
              onTap: () async {
                Navigator.pop(context);
                await onCerrarSesion();
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// "4.8 (12)" o "Nuevo" si aún no tiene calificaciones.
String calificacion(Map<String, dynamic>? conductor) {
  final n = (conductor?['total_calificaciones'] as num?) ?? 0;
  if (n == 0) return 'Nuevo';
  return '${(conductor!['calificacion_promedio'] as num).toStringAsFixed(1)} ($n)';
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta({required this.icono, required this.texto});
  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 14, color: cs.onSurface),
          const SizedBox(width: 4),
          Text(texto, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
