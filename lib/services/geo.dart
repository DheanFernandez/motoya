import 'dart:math';

import 'package:latlong2/latlong.dart';

import '../config.dart';

/// Distancia Haversine en km entre dos puntos.
double haversineKm(LatLng a, LatLng b) {
  const r = 6371.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h = pow(sin(dLat / 2), 2) +
      cos(rad(a.latitude)) * cos(rad(b.latitude)) * pow(sin(dLng / 2), 2);
  return 2 * r * asin(sqrt(h));
}

/// Distancia estimada por calles (Haversine × 1.3), redondeada a 2 decimales.
double distanciaViajeKm(LatLng origen, LatLng destino) =>
    (haversineKm(origen, destino) * kFactorCalles * 100).round() / 100;

/// Tarifa = max(mínima, base + S/ por km). Igual que calcular_tarifa() en SQL.
double calcularTarifa(double km) {
  final t = max(kTarifaMinima, kTarifaBase + kTarifaPorKm * km);
  return (t * 10).round() / 10;
}

String soles(num v) => 'S/ ${v.toStringAsFixed(2)}';
