import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:motoya/lugares.dart';
import 'package:motoya/services/geo.dart';

void main() {
  test('Todos los lugares frecuentes están dentro de Huamanga', () {
    for (final l in kLugaresFrecuentes) {
      expect(dentroDeHuamanga(l.punto), isTrue, reason: l.nombre);
      // A menos de 6 km de la Plaza de Armas.
      expect(haversineKm(const LatLng(-13.1588, -74.2239), l.punto),
          lessThan(6), reason: l.nombre);
    }
  });

  test('No hay lugares repetidos', () {
    final nombres = kLugaresFrecuentes.map((l) => l.nombre).toList();
    expect(nombres.toSet().length, nombres.length);
  });

  test('Lima queda fuera de la zona de búsqueda', () {
    expect(dentroDeHuamanga(const LatLng(-12.0464, -77.0428)), isFalse);
  });
}
