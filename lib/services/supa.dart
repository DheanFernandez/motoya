import 'package:supabase_flutter/supabase_flutter.dart';

final supa = Supabase.instance.client;

String get miId => supa.auth.currentUser!.id;

/// Convierte errores de Supabase en un texto legible.
String mensajeError(Object e) {
  if (e is AuthException) return e.message;
  if (e is PostgrestException) return e.message;
  return e.toString();
}

/// Lee mi fila de `perfiles` (nombre, rol, teléfono, foto, contacto…).
Future<Map<String, dynamic>> cargarMiPerfil() =>
    supa.from('perfiles').select().eq('id', miId).single();
