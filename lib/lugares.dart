// ===================== LUGARES FRECUENTES DE HUAMANGA =====================
// Botones que aparecen abajo del mapa para elegir el destino con un toque.
// Para agregar, quitar o corregir un lugar, edita esta lista:
//   - nombre: lo que ve el pasajero en el botón.
//   - lat / lng: coordenadas (en Google Maps: mantén presionado el lugar y
//     copia los dos números, el primero es lat y el segundo lng).
//   - icono: cualquier ícono de https://fonts.google.com/icons
// El orden de la lista es el orden en que aparecen los botones.

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class Lugar {
  const Lugar(this.nombre, this.lat, this.lng,
      {this.icono = Icons.place, this.detalle});
  final String nombre;
  final double lat;
  final double lng;
  final IconData icono;
  final String? detalle; // dirección o referencia (opcional)

  LatLng get punto => LatLng(lat, lng);
}

const List<Lugar> kLugaresFrecuentes = [
  Lugar('Plaza de Armas', -13.160342725618843, -74.22606452411327,
      icono: Icons.account_balance, detalle: 'Parque Sucre'),
  Lugar('Plazuela Bellido', -13.154510, -74.224925, icono: Icons.park),
  Lugar('Arco del Triunfo', -13.163193, -74.227105, icono: Icons.fort),
  Lugar('Plaza Vea', -13.169920, -74.210548, icono: Icons.shopping_cart),
  Lugar('Terminal Sur', -13.169377, -74.211026,
      icono: Icons.directions_bus, detalle: 'A una cuadra de Plaza Vea'),
  Lugar('UNSCH', -13.148713, -74.222794,
      icono: Icons.school, detalle: 'Ciudad Universitaria y módulos'),
  Lugar('Hospital Regional', -13.163942, -74.199398,
      icono: Icons.local_hospital),
  Lugar('Aeropuerto', -13.153423, -74.206952, icono: Icons.flight),
  Lugar('Terminal Terrestre', -13.134509, -74.229722,
      icono: Icons.directions_bus, detalle: 'Terrapuerto'),
  Lugar('Puente Nuevo', -13.163878, -74.223494, icono: Icons.water),
];

// Zona de búsqueda: solo resultados dentro de Huamanga (Ayacucho, Carmen
// Alto, San Juan Bautista, Jesús Nazareno y alrededores).
const double kBusquedaOeste = -74.30;
const double kBusquedaEste = -74.16;
const double kBusquedaNorte = -13.10;
const double kBusquedaSur = -13.23;

bool dentroDeHuamanga(LatLng p) =>
    p.latitude <= kBusquedaNorte &&
    p.latitude >= kBusquedaSur &&
    p.longitude >= kBusquedaOeste &&
    p.longitude <= kBusquedaEste;
