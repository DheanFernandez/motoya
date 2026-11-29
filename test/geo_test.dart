import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:motoya/services/geo.dart';

void main() {
  test('Haversine: 1 km aprox. al sur de la Plaza de Armas', () {
    final km = haversineKm(const LatLng(-13.1588, -74.2239), const LatLng(-13.1678, -74.2239));
    expect(km, closeTo(1.0, 0.02));
  });

  test('Tarifa mínima y por km (igual que en SQL)', () {
    expect(calcularTarifa(0.3), 3.0);
    expect(calcularTarifa(2.06), 4.1); // mismo caso probado en Postgres
  });
}
