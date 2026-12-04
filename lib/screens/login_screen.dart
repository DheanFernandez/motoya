import 'package:flutter/material.dart';

import '../config.dart';
import '../services/supa.dart';
import '../widgets/logo.dart';
import 'registro_screen.dart';

String correoDesdeCelular(String celular) =>
    '${celular.trim()}@$kDominioCorreo';

/// HU-01: inicio de sesión con celular y contraseña.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _celular = TextEditingController();
  final _clave = TextEditingController();
  bool _cargando = false;

  Future<void> _entrar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _cargando = true);
    try {
      await supa.auth.signInWithPassword(
        email: correoDesdeCelular(_celular.text),
        password: _clave.text,
      );
    } catch (e) {
      if (!mounted) return;
      final msg = mensajeError(e).contains('Invalid login')
          ? 'Celular o contraseña incorrectos'
          : mensajeError(e);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const LogoMotoYa(alto: 150),
                  const SizedBox(height: 12),
                  const Text(
                    'Tu mototaxi en Huamanga',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _celular,
                    keyboardType: TextInputType.phone,
                    maxLength: 9,
                    decoration: const InputDecoration(
                      labelText: 'Celular',
                      prefixIcon: Icon(Icons.phone),
                    ),
                    validator: validarCelular,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _clave,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: Icon(Icons.lock),
                    ),
                    validator: (v) =>
                        (v ?? '').length < 6 ? 'Mínimo 6 caracteres' : null,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _cargando ? null : _entrar,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: _cargando
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Ingresar'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const RegistroScreen()),
                    ),
                    child: const Text('¿No tienes cuenta? Regístrate'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String? validarCelular(String? v) {
  final t = (v ?? '').trim();
  if (!RegExp(r'^9\d{8}$').hasMatch(t)) {
    return 'Celular de 9 dígitos que empiece con 9';
  }
  return null;
}
