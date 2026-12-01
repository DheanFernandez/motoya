import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../lugares.dart';

/// Resultado de la búsqueda de un lugar.
class ResultadoBusqueda {
  const ResultadoBusqueda(this.nombre, this.detalle, this.punto);
  final String nombre;
  final String detalle;
  final LatLng punto;
}

/// Busca lugares en el buscador gratuito de OpenStreetMap (Nominatim),
/// solo dentro de Huamanga. No necesita clave ni cuenta.
/// Política de uso: máximo 1 búsqueda por segundo (la pantalla espera a que
/// el usuario deje de escribir antes de buscar).
Future<List<ResultadoBusqueda>> buscarLugares(String texto) async {
  final q = texto.trim();
  if (q.length < 3) return [];
  final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
    'q': q,
    'format': 'jsonv2',
    'addressdetails': '1',
    'limit': '8',
    'countrycodes': 'pe',
    'accept-language': 'es',
    'bounded': '1',
    'viewbox': '$kBusquedaOeste,$kBusquedaNorte,$kBusquedaEste,$kBusquedaSur',
  });
  final r = await http.get(uri, headers: {
    // Nominatim exige identificar la app (sin datos personales).
    'User-Agent': 'MotoYa/1.0 (app de mototaxis, Huamanga)',
  }).timeout(const Duration(seconds: 10));
  if (r.statusCode != 200) throw Exception('Buscador no disponible');
  final lista = jsonDecode(utf8.decode(r.bodyBytes)) as List;
  final vistos = <String>{};
  final res = <ResultadoBusqueda>[];
  for (final e in lista.cast<Map<String, dynamic>>()) {
    final p = LatLng(double.parse(e['lat'] as String),
        double.parse(e['lon'] as String));
    if (!dentroDeHuamanga(p)) continue;
    final display = (e['display_name'] as String? ?? '').split(', ');
    final nombre = (e['name'] as String?)?.trim().isNotEmpty == true
        ? e['name'] as String
        : display.first;
    final detalle = _detalle(e['address'] as Map<String, dynamic>?, nombre);
    if (!vistos.add('$nombre|$detalle')) continue;
    res.add(ResultadoBusqueda(nombre, detalle, p));
  }
  return res;
}

String _detalle(Map<String, dynamic>? a, String nombre) {
  if (a == null) return 'Huamanga';
  final partes = <String>[
    for (final k in ['road', 'neighbourhood', 'suburb', 'city_district', 'city', 'town'])
      if (a[k] is String && a[k] != nombre) a[k] as String,
  ];
  return partes.take(3).join(', ');
}
