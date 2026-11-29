import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Mapa base de OpenStreetMap.
class MapaBase extends StatelessWidget {
  const MapaBase({
    super.key,
    required this.controller,
    required this.centro,
    this.marcadores = const [],
    this.linea,
    this.onTap,
  });

  final MapController controller;
  final LatLng centro;
  final List<Marker> marcadores;
  final List<LatLng>? linea;
  final void Function(LatLng)? onTap;

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: centro,
        initialZoom: 16,
        onTap: onTap == null ? null : (_, p) => onTap!(p),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.motoya.motoya',
        ),
        if (linea != null)
          PolylineLayer(polylines: [
            Polyline(points: linea!, strokeWidth: 4, color: Colors.blue),
          ]),
        MarkerLayer(markers: marcadores),
        const SimpleAttributionWidget(source: Text('OpenStreetMap')),
      ],
    );
  }
}

Marker marcador(LatLng p, IconData icono, Color color, {double size = 40}) =>
    Marker(
      point: p,
      width: size,
      height: size,
      alignment: Alignment.topCenter,
      child: Icon(icono, color: color, size: size),
    );

Marker marcadorMoto(LatLng p) => Marker(
      point: p,
      width: 44,
      height: 44,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.amber,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.black87, width: 2),
        ),
        child: const Icon(Icons.two_wheeler, color: Colors.black87),
      ),
    );
