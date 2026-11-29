import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Pide permiso y GPS encendido. Devuelve la ubicación o null (y avisa al usuario).
Future<LatLng?> obtenerUbicacion(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!await Geolocator.isLocationServiceEnabled()) {
    messenger.showSnackBar(SnackBar(
      content: const Text('Activa el GPS para continuar'),
      action: SnackBarAction(
          label: 'Activar', onPressed: Geolocator.openLocationSettings),
    ));
    return null;
  }
  var permiso = await Geolocator.checkPermission();
  if (permiso == LocationPermission.denied) {
    permiso = await Geolocator.requestPermission();
  }
  if (permiso == LocationPermission.denied ||
      permiso == LocationPermission.deniedForever) {
    messenger.showSnackBar(SnackBar(
      content: const Text('MotoYa necesita permiso de ubicación'),
      action: SnackBarAction(
          label: 'Ajustes', onPressed: Geolocator.openAppSettings),
    ));
    return null;
  }
  return ubicacionActual();
}

/// Ubicación actual sin diálogos (asume permisos ya concedidos).
Future<LatLng?> ubicacionActual() async {
  try {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return LatLng(p.latitude, p.longitude);
  } catch (_) {
    final ultima = await Geolocator.getLastKnownPosition();
    return ultima == null ? null : LatLng(ultima.latitude, ultima.longitude);
  }
}
