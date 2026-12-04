import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/services/ruta.dart';

void main() {
  test('Lee la respuesta de OSRM (lng,lat → LatLng)', () {
    final r = rutaDesdeOsrm({
      'code': 'Ok',
      'routes': [
        {
          'distance': 1234.5,
          'duration': 300,
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [-74.2236, -13.1588],
              [-74.2200, -13.1600],
              [-74.2100, -13.1650],
            ],
          },
        },
      ],
    })!;
    expect(r.puntos.length, 3);
    expect(r.puntos.first.latitude, -13.1588);
    expect(r.puntos.first.longitude, -74.2236);
    expect(r.metros, 1234.5);
  });

  test('Sin ruta devuelve null', () {
    expect(rutaDesdeOsrm({'code': 'NoRoute'}), isNull);
    expect(rutaDesdeOsrm({'code': 'Ok', 'routes': []}), isNull);
  });
}
