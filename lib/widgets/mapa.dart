import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/ruta.dart';

/// Mapa base de OpenStreetMap.
///
/// Si [linea] tiene 2 puntos (origen y destino) se dibuja el recorrido por
/// las calles. Mientras carga, o si no hay conexión con el servidor de rutas,
/// se muestra la línea recta punteada.
class MapaBase extends StatefulWidget {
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
  State<MapaBase> createState() => _MapaBaseState();
}

class _MapaBaseState extends State<MapaBase> {
  List<LatLng>? _recorrido;
  String? _pedido;

  @override
  void initState() {
    super.initState();
    _buscarRuta();
  }

  @override
  void didUpdateWidget(MapaBase old) {
    super.didUpdateWidget(old);
    _buscarRuta();
  }

  Future<void> _buscarRuta() async {
    final l = widget.linea;
    if (l == null || l.length != 2) {
      _pedido = null;
      _recorrido = null;
      return;
    }
    final clave =
        '${l[0].latitude},${l[0].longitude};'
        '${l[1].latitude},${l[1].longitude}';
    if (clave == _pedido) return;
    _pedido = clave;
    _recorrido = null;
    final ruta = await rutaPorCalles(l[0], l[1]);
    if (!mounted || _pedido != clave) return;
    setState(() => _recorrido = ruta?.puntos);
  }

  @override
  Widget build(BuildContext context) {
    final linea = widget.linea;
    return FlutterMap(
      mapController: widget.controller,
      options: MapOptions(
        initialCenter: widget.centro,
        initialZoom: 16,
        onTap: widget.onTap == null ? null : (_, p) => widget.onTap!(p),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.motoya.motoya',
        ),
        if (linea != null)
          PolylineLayer(
            polylines: [
              if (_recorrido != null)
                Polyline(
                  points: _recorrido!,
                  strokeWidth: 5,
                  color: Colors.blue.shade700,
                  borderStrokeWidth: 1.5,
                  borderColor: Colors.white,
                )
              else
                Polyline(
                  points: linea,
                  strokeWidth: 3,
                  color: Colors.blue.withValues(alpha: 0.6),
                  pattern: StrokePattern.dashed(segments: const [10, 8]),
                ),
            ],
          ),
        MarkerLayer(markers: widget.marcadores),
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
