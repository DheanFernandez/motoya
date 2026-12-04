import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Recorrido por calles entre dos puntos.
class Ruta {
  const Ruta(this.puntos, this.metros, this.segundos);
  final List<LatLng> puntos;
  final double metros;
  final double segundos;
}

/// Servidor gratuito de rutas de OpenStreetMap (OSRM). No necesita clave.
/// Es un servidor de demostración: sirve para el PMV, no para producción.
const kServidorRutas = 'router.project-osrm.org';

final _cache = <String, Ruta>{};

/// Convierte la respuesta JSON de OSRM en una [Ruta]. Devuelve null si no
/// encontró recorrido.
Ruta? rutaDesdeOsrm(Map<String, dynamic> json) {
  if (json['code'] != 'Ok') return null;
  final rutas = json['routes'] as List?;
  if (rutas == null || rutas.isEmpty) return null;
  final r = rutas.first as Map<String, dynamic>;
  final coords = (r['geometry'] as Map<String, dynamic>)['coordinates'] as List;
  final puntos = [
    for (final c in coords) LatLng((c as List)[1].toDouble(), c[0].toDouble()),
  ];
  if (puntos.length < 2) return null;
  return Ruta(
    puntos,
    (r['distance'] as num).toDouble(),
    (r['duration'] as num).toDouble(),
  );
}

/// Pide el recorrido por calles de [a] a [b]. Si no hay internet o el
/// servidor falla devuelve null y el mapa dibuja la línea recta.
Future<Ruta?> rutaPorCalles(LatLng a, LatLng b) async {
  String f(double v) => v.toStringAsFixed(6);
  final clave =
      '${f(a.longitude)},${f(a.latitude)};'
      '${f(b.longitude)},${f(b.latitude)}';
  final guardada = _cache[clave];
  if (guardada != null) return guardada;
  try {
    final uri = Uri.https(kServidorRutas, '/route/v1/driving/$clave', {
      'overview': 'full',
      'geometries': 'geojson',
    });
    final r = await http
        .get(
          uri,
          headers: {'User-Agent': 'MotoYa/1.0 (app de mototaxis, Huamanga)'},
        )
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    final ruta = rutaDesdeOsrm(
      jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>,
    );
    if (ruta != null) _cache[clave] = ruta;
    return ruta;
  } catch (_) {
    return null;
  }
}
