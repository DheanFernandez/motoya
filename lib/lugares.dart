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
  Lugar('Plaza de Armas', -13.1588, -74.2239,
      icono: Icons.account_balance, detalle: 'Parque Sucre'),
  Lugar('Plazuela Bellido', -13.1605, -74.2262, icono: Icons.park),
  Lugar('Mercado Vivanco', -13.1626, -74.2234,
      icono: Icons.storefront, detalle: 'Mercado Andrés F. Vivanco'),
  Lugar('Mercado 12 de Abril', -13.1548, -74.2228, icono: Icons.storefront),
  Lugar('Plaza Vea', -13.1618, -74.2181, icono: Icons.shopping_cart),
  Lugar('Terminal Sur', -13.1628, -74.2172,
      icono: Icons.directions_bus, detalle: 'A una cuadra de Plaza Vea'),
  Lugar('Real Plaza', -13.1555, -74.2207, icono: Icons.shopping_bag),
  Lugar('UNSCH', -13.1478, -74.2165,
      icono: Icons.school, detalle: 'Ciudad Universitaria y módulos'),
  Lugar('Hospital Regional', -13.1508, -74.2196,
      icono: Icons.local_hospital),
  Lugar('Aeropuerto', -13.15417, -74.20417, icono: Icons.flight),
  Lugar('Terminal Terrestre', -13.1430, -74.2238,
      icono: Icons.directions_bus, detalle: 'Terrapuerto, salida a Lima'),
  Lugar('Puente Nuevo', -13.1690, -74.2160, icono: Icons.water),
  Lugar('Arco de Carmen Alto', -13.1738, -74.2262, icono: Icons.fort),
  Lugar('Mirador de Acuchimay', -13.1700, -74.2206, icono: Icons.landscape),
  Lugar('Barrio Santa Ana', -13.1660, -74.2290, icono: Icons.church),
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
