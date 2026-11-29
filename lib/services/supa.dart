import 'package:supabase_flutter/supabase_flutter.dart';

final supa = Supabase.instance.client;

String get miId => supa.auth.currentUser!.id;

/// Convierte errores de Supabase en un texto legible.
String mensajeError(Object e) {
  if (e is AuthException) return e.message;
  if (e is PostgrestException) return e.message;
  return e.toString();
}
