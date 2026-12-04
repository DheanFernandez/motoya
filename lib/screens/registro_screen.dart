import 'package:flutter/material.dart';

import '../services/supa.dart';
import '../widgets/logo.dart';
import 'login_screen.dart';

/// HU-01 (pasajero) y HU-02 (conductor con placa y autorización municipal).
class RegistroScreen extends StatefulWidget {
  const RegistroScreen({super.key});

  @override
  State<RegistroScreen> createState() => _RegistroScreenState();
}

class _RegistroScreenState extends State<RegistroScreen> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _celular = TextEditingController();
  final _clave = TextEditingController();
  final _placa = TextEditingController();
  final _autorizacion = TextEditingController();
  String _rol = 'pasajero';
  bool _cargando = false;

  bool get _esConductor => _rol == 'conductor';

  Future<void> _registrar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _cargando = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final celular = _celular.text.trim();
      final existe = await supa.rpc(
        'telefono_existe',
        params: {'p_telefono': celular},
      );
      if (existe == true) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Ese celular ya está registrado. Inicia sesión.'),
          ),
        );
        return;
      }
      final res = await supa.auth.signUp(
        email: correoDesdeCelular(celular),
        password: _clave.text,
        data: {
          'rol': _rol,
          'nombre': _nombre.text.trim(),
          'telefono': celular,
          if (_esConductor) 'placa': _placa.text.trim(),
          if (_esConductor) 'n_autorizacion': _autorizacion.text.trim(),
        },
      );
      if (res.session == null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Cuenta creada, pero falta desactivar "Confirm email" en Supabase.',
            ),
          ),
        );
        return;
      }
      navigator.popUntil((r) => r.isFirst);
    } catch (e) {
      var msg = mensajeError(e);
      if (msg.contains('already registered')) {
        msg = 'Ese celular ya está registrado. Inicia sesión.';
      }
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  String? _requerido(String? v, String campo) =>
      (v ?? '').trim().isEmpty ? '$campo es obligatorio' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Crear cuenta')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LogoMotoYa(alto: 90),
                const SizedBox(height: 20),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'pasajero',
                      label: Text('Pasajero'),
                      icon: Icon(Icons.person),
                    ),
                    ButtonSegment(
                      value: 'conductor',
                      label: Text('Conductor'),
                      icon: Icon(Icons.two_wheeler),
                    ),
                  ],
                  selected: {_rol},
                  onSelectionChanged: (s) => setState(() => _rol = s.first),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _nombre,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nombre completo',
                  ),
                  validator: (v) => _requerido(v, 'El nombre'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _celular,
                  keyboardType: TextInputType.phone,
                  maxLength: 9,
                  decoration: const InputDecoration(labelText: 'Celular'),
                  validator: validarCelular,
                ),
                TextFormField(
                  controller: _clave,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Contraseña'),
                  validator: (v) =>
                      (v ?? '').length < 6 ? 'Mínimo 6 caracteres' : null,
                ),
                if (_esConductor) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _placa,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Placa del mototaxi',
                    ),
                    validator: (v) => _requerido(v, 'La placa'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _autorizacion,
                    decoration: const InputDecoration(
                      labelText: 'N.° de autorización municipal',
                    ),
                    validator: (v) => _requerido(v, 'La autorización'),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _cargando ? null : _registrar,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(_cargando ? 'Creando…' : 'Registrarme'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
