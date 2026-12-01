import 'package:flutter/material.dart';

import '../services/supa.dart';
import '../widgets/comunes.dart';

/// Seguridad (pasajero): contacto de emergencia y números útiles.
class SeguridadScreen extends StatefulWidget {
  const SeguridadScreen({super.key});

  @override
  State<SeguridadScreen> createState() => _SeguridadScreenState();
}

class _SeguridadScreenState extends State<SeguridadScreen> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _telefono = TextEditingController();
  Map<String, dynamic>? _perfil;
  Object? _error;
  bool _guardando = false;

  String? get _telGuardado =>
      _perfil?['contacto_emergencia_telefono'] as String?;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _telefono.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final p = await cargarMiPerfil();
      if (!mounted) return;
      setState(() {
        _perfil = p;
        _error = null;
        _nombre.text = p['contacto_emergencia_nombre'] as String? ?? '';
        _telefono.text = p['contacto_emergencia_telefono'] as String? ?? '';
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _guardar({bool borrar = false}) async {
    if (!borrar && !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _guardando = true);
    try {
      await supa.rpc('actualizar_perfil', params: {
        'p_nombre': _perfil!['nombre'],
        'p_contacto_nombre': borrar ? null : _nombre.text.trim(),
        'p_contacto_telefono': borrar ? null : _telefono.text.trim(),
      });
      await _cargar();
      if (mounted) {
        mostrarMensaje(context,
            borrar ? 'Contacto eliminado' : 'Contacto de emergencia guardado');
      }
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Seguridad')),
      body: _perfil == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(mensajeError(_error!)),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: _cargar, child: const Text('Reintentar')),
                    ]))
          : _contenido(),
    );
  }

  Widget _contenido() {
    final cs = Theme.of(context).colorScheme;
    final tel = _telGuardado;
    final nombreGuardado =
        _perfil?['contacto_emergencia_nombre'] as String? ?? 'Mi contacto';
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            color: cs.secondaryContainer,
            child: const ListTile(
              leading: Icon(Icons.shield_outlined, size: 32),
              title: Text('Contacto de emergencia'),
              subtitle: Text(
                  'Una persona de confianza a quien puedas llamar rápido '
                  'si algo pasa durante tu viaje.'),
            ),
          ),
          if (tel != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.favorite)),
                title: Text(nombreGuardado),
                subtitle: Text(tel),
                trailing: FilledButton.icon(
                  onPressed: () => llamar(tel),
                  icon: const Icon(Icons.call),
                  label: const Text('Llamar'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(tel == null ? 'Agregar contacto' : 'Editar contacto',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: cs.primary)),
          const SizedBox(height: 12),
          TextFormField(
            controller: _nombre,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Nombre (ej. Mamá, Juan Pérez)',
                prefixIcon: Icon(Icons.person_outline)),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Escribe un nombre' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _telefono,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
                labelText: 'Teléfono', prefixIcon: Icon(Icons.phone_outlined)),
            validator: (v) => RegExp(r'^\+?\d{6,12}$').hasMatch((v ?? '').trim())
                ? null
                : 'Teléfono de 6 a 12 dígitos',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _guardando ? null : _guardar,
            icon: const Icon(Icons.save_outlined),
            label: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_guardando ? 'Guardando…' : 'Guardar contacto')),
          ),
          if (tel != null)
            TextButton(
              onPressed: _guardando ? null : () => _guardar(borrar: true),
              child: const Text('Eliminar contacto'),
            ),
          const SizedBox(height: 24),
          Text('Números de emergencia en Perú',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: cs.primary)),
          const _NumeroEmergencia(
              icono: Icons.local_police_outlined,
              nombre: 'Policía Nacional',
              numero: '105'),
          const _NumeroEmergencia(
              icono: Icons.local_hospital_outlined,
              nombre: 'SAMU (ambulancia)',
              numero: '106'),
          const _NumeroEmergencia(
              icono: Icons.local_fire_department_outlined,
              nombre: 'Bomberos',
              numero: '116'),
        ],
      ),
    );
  }
}

class _NumeroEmergencia extends StatelessWidget {
  const _NumeroEmergencia(
      {required this.icono, required this.nombre, required this.numero});
  final IconData icono;
  final String nombre;
  final String numero;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icono),
        title: Text(nombre),
        subtitle: Text(numero),
        trailing: IconButton.filledTonal(
            icon: const Icon(Icons.call), onPressed: () => llamar(numero)),
      );
}
