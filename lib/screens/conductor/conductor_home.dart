import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../config.dart';
import '../../services/geo.dart';
import '../../services/supa.dart';
import '../../services/ubicacion.dart';
import '../../widgets/comunes.dart';
import '../../widgets/mapa.dart';
import '../../widgets/menu_lateral.dart';

/// Pantalla del conductor: HU-03 (disponibilidad), HU-06 (aceptar/rechazar),
/// HU-08 (estados) y envío de ubicación para HU-09.
class ConductorHome extends StatefulWidget {
  const ConductorHome({super.key, required this.perfil});
  final Map<String, dynamic> perfil;

  @override
  State<ConductorHome> createState() => _ConductorHomeState();
}

class _ConductorHomeState extends State<ConductorHome> {
  final _mapa = MapController();
  late Map<String, dynamic> _perfil = widget.perfil;
  Map<String, dynamic>? _datos; // fila de conductores
  bool _disponible = false;
  LatLng? _yo;

  Timer? _timerUbicacion;
  Timer? _poll;
  StreamSubscription? _subViajes;

  // Oferta entrante (HU-06)
  Map<String, dynamic>? _oferta;
  String? _ofertaClave;
  DateTime? _ofertaInicio;
  Timer? _reloj;
  final Set<String> _descartadas = {};

  // Viaje en curso
  Map<String, dynamic>? _viaje;
  final Map<String, Map<String, dynamic>> _pasajeros = {};
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  @override
  void dispose() {
    _timerUbicacion?.cancel();
    _poll?.cancel();
    _reloj?.cancel();
    _subViajes?.cancel();
    super.dispose();
  }

  Future<void> _iniciar() async {
    final d = await supa.from('conductores').select().eq('id', miId).single();
    if (!mounted) return;
    setState(() {
      _datos = d;
      _disponible = d['disponible'] == true;
    });
    // Realtime: cualquier cambio en mis viajes dispara una lectura.
    _subViajes = supa
        .from('viajes')
        .stream(primaryKey: ['id'])
        .eq('conductor_id', miId)
        .listen((_) => _refrescar(), onError: (_) {});
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _refrescar());
    await _refrescar();
    if (_disponible || _viaje != null) await _arrancarUbicacion();
  }

  // ---------------- Ubicación (HU-03, HU-09) ----------------
  Future<bool> _arrancarUbicacion() async {
    final p = await obtenerUbicacion(context);
    if (p == null) return false;
    _yo = p;
    _mapa.move(p, 16);
    await _enviarUbicacion(p);
    _timerUbicacion?.cancel();
    _timerUbicacion =
        Timer.periodic(const Duration(seconds: kSegundosUbicacion), (_) async {
      final p = await ubicacionActual();
      if (p != null) await _enviarUbicacion(p);
    });
    return true;
  }

  Future<void> _enviarUbicacion(LatLng p) async {
    if (mounted) setState(() => _yo = p);
    try {
      await supa.rpc('actualizar_ubicacion',
          params: {'p_lat': p.latitude, 'p_lng': p.longitude});
    } catch (_) {}
  }

  Future<void> _cambiarDisponible(bool valor) async {
    try {
      if (valor) {
        if (!await _arrancarUbicacion()) return;
      } else if (_viaje == null) {
        _timerUbicacion?.cancel();
      }
      await supa.rpc('set_disponible', params: {'p_disponible': valor});
      setState(() => _disponible = valor);
      if (mounted) {
        mostrarMensaje(context,
            valor ? 'Estás disponible: recibirás solicitudes' : 'Ya no recibirás solicitudes');
      }
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    }
  }

  // ---------------- Viajes asignados ----------------
  Future<void> _refrescar() async {
    try {
      final filas = await supa
          .from('viajes')
          .select()
          .eq('conductor_id', miId)
          .inFilter('estado', ['asignado', 'aceptado', 'llegue', 'en_curso'])
          .order('creado_en');
      if (!mounted) return;

      final activo = filas.where((v) => v['estado'] != 'asignado').firstOrNull;
      final oferta = filas.where((v) {
        return v['estado'] == 'asignado' &&
            !_descartadas.contains('${v['id']}|${v['oferta_en']}');
      }).firstOrNull;

      for (final v in [activo, oferta]) {
        if (v != null) _cargarPasajero(v['pasajero_id'] as String);
      }

      setState(() => _viaje = activo);
      if (activo == null && oferta != null) {
        _mostrarOferta(oferta);
      } else if (oferta == null && _oferta != null) {
        _cerrarOferta(); // el pasajero canceló o pasó al siguiente
      }
    } catch (_) {}
  }

  /// Al volver de Mi perfil: nombre, foto o placa pueden haber cambiado.
  Future<void> _recargarPerfil() async {
    try {
      final res = await Future.wait([
        cargarMiPerfil(),
        supa.from('conductores').select().eq('id', miId).single(),
      ]);
      if (mounted) {
        setState(() {
          _perfil = res[0];
          _datos = res[1];
        });
      }
    } catch (_) {}
  }

  Future<void> _cerrarSesion() async {
    _timerUbicacion?.cancel();
    try {
      await supa.rpc('set_disponible', params: {'p_disponible': false});
    } catch (_) {}
    await supa.auth.signOut();
  }

  Future<void> _cargarPasajero(String id) async {
    if (_pasajeros.containsKey(id)) return;
    _pasajeros[id] = {};
    try {
      final p = await supa
          .from('perfiles')
          .select('nombre, telefono, foto_url')
          .eq('id', id)
          .single();
      if (mounted) setState(() => _pasajeros[id] = p);
    } catch (_) {
      _pasajeros.remove(id);
    }
  }

  void _mostrarOferta(Map<String, dynamic> v) {
    final clave = '${v['id']}|${v['oferta_en']}';
    if (clave == _ofertaClave) return;
    _ofertaClave = clave;
    _ofertaInicio = DateTime.now();
    setState(() => _oferta = v);
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
    _reloj?.cancel();
    _reloj = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_restante() <= 0) {
        _descartadas.add(clave);
        _cerrarOferta();
      } else if (mounted) {
        setState(() {});
      }
    });
  }

  int _restante() {
    if (_ofertaInicio == null) return 0;
    return kSegundosOferta - DateTime.now().difference(_ofertaInicio!).inSeconds;
  }

  void _cerrarOferta() {
    _reloj?.cancel();
    if (mounted) {
      setState(() {
        _oferta = null;
        _ofertaClave = null;
      });
    }
  }

  Future<void> _aceptar() async {
    final v = _oferta;
    if (v == null) return;
    setState(() => _ocupado = true);
    try {
      await supa.rpc('aceptar_viaje', params: {'p_viaje': v['id']});
      _cerrarOferta();
      await _refrescar();
    } catch (e) {
      _descartadas.add('${v['id']}|${v['oferta_en']}');
      _cerrarOferta();
      if (mounted) mostrarMensaje(context, mensajeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _rechazar() async {
    final v = _oferta;
    if (v == null) return;
    _descartadas.add('${v['id']}|${v['oferta_en']}');
    _cerrarOferta();
    try {
      await supa.rpc('rechazar_viaje', params: {'p_viaje': v['id']});
    } catch (_) {}
  }

  // ---------------- Estados (HU-08) ----------------
  Future<void> _avanzar() async {
    final v = _viaje;
    if (v == null) return;
    setState(() => _ocupado = true);
    try {
      final nuevo = await supa.rpc('avanzar_estado', params: {'p_viaje': v['id']});
      if (nuevo == 'finalizado' && mounted) {
        final tarifa = (v['tarifa'] as num).toDouble();
        await showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Viaje finalizado'),
            content: Text('Cobra ${soles(tarifa)} en efectivo, Yape o Plin.\n\n'
                'Comisión MotoYa (5 %): ${soles(tarifa * kComision)}'),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Listo')),
            ],
          ),
        );
        if (!_disponible) _timerUbicacion?.cancel();
      }
      await _refrescar();
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  // ---------------- Interfaz ----------------
  LatLng _p(Map v, String pre) =>
      LatLng((v['${pre}_lat'] as num).toDouble(), (v['${pre}_lng'] as num).toDouble());

  @override
  Widget build(BuildContext context) {
    final v = _viaje ?? _oferta;
    final origen = v == null ? null : _p(v, 'origen');
    final destino = v == null ? null : _p(v, 'destino');

    return Scaffold(
      appBar: AppBar(
        title: Text('Conductor · ${_datos?['placa'] ?? ''}'),
      ),
      drawer: MenuLateral(
        perfil: _perfil,
        conductor: _datos,
        onVolver: _recargarPerfil,
        puedeCerrarSesion: _viaje == null,
        onCerrarSesion: _cerrarSesion,
      ),
      body: Stack(children: [
        MapaBase(
          controller: _mapa,
          centro: _yo ?? const LatLng(kLatInicial, kLngInicial),
          linea: origen != null && destino != null ? [origen, destino] : null,
          marcadores: [
            if (origen != null)
              marcador(origen, Icons.person_pin_circle, Colors.green),
            if (destino != null) marcador(destino, Icons.flag, Colors.red),
            if (_yo != null) marcadorMoto(_yo!),
          ],
        ),
        if (_viaje == null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Card(
              margin: const EdgeInsets.all(12),
              color: _disponible ? Colors.green.shade50 : null,
              child: SwitchListTile(
                title: Text(_disponible ? 'Disponible' : 'No disponible',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    '★ ${calificacion(_datos)} · ${_perfil['nombre']}'),
                value: _disponible,
                onChanged: _datos == null ? null : _cambiarDisponible,
              ),
            ),
          ),
        Align(
          alignment: Alignment.bottomCenter,
          child: _viaje != null
              ? Panel(child: _panelViaje(_viaje!))
              : _oferta != null
                  ? Panel(child: _panelOferta(_oferta!))
                  : Panel(
                      child: ListTile(
                        leading: Icon(
                            _disponible ? Icons.wifi_tethering : Icons.pause_circle,
                            color: _disponible ? Colors.green : Colors.grey),
                        title: Text(_disponible
                            ? 'Esperando solicitudes…'
                            : 'Activa "Disponible" para recibir viajes'),
                        subtitle: _disponible
                            ? const Text('Mantén la app abierta')
                            : null,
                      ),
                    ),
        ),
      ]),
    );
  }

  Widget _panelOferta(Map<String, dynamic> v) {
    final pasajero = _pasajeros[v['pasajero_id']];
    final recogida =
        _yo == null ? null : haversineKm(_yo!, _p(v, 'origen'));
    final restante = _restante().clamp(0, kSegundosOferta);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Text('Nueva solicitud', style: Theme.of(context).textTheme.titleLarge),
        const Spacer(),
        Text('${restante}s',
            style: const TextStyle(
                fontSize: 22, fontWeight: FontWeight.bold, color: Colors.red)),
      ]),
      const SizedBox(height: 6),
      LinearProgressIndicator(value: restante / kSegundosOferta),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.person_pin_circle, color: Colors.green),
        title: Text(pasajero?['nombre'] as String? ?? 'Pasajero'),
        subtitle: Text(recogida == null
            ? 'Recogida en el punto verde'
            : 'Recogida a ${(recogida * 1000).round()} m de ti'),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.flag, color: Colors.red),
        title: Text('Viaje de ${(v['distancia_km'] as num).toStringAsFixed(2)} km'),
        trailing: Text(soles(v['tarifa'] as num),
            style: Theme.of(context).textTheme.headlineSmall),
      ),
      Row(children: [
        Expanded(
          child: OutlinedButton(
              onPressed: _ocupado ? null : _rechazar,
              child: const Text('Rechazar')),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton(
              onPressed: _ocupado ? null : _aceptar,
              child: const Text('Aceptar')),
        ),
      ]),
    ]);
  }

  Widget _panelViaje(Map<String, dynamic> v) {
    final estado = v['estado'] as String;
    final pasajero = _pasajeros[v['pasajero_id']];
    final boton = {
      'aceptado': 'Llegué',
      'llegue': 'Iniciar viaje',
      'en_curso': 'Finalizar viaje',
    }[estado];
    final ayuda = {
      'aceptado': 'Ve al punto verde a recoger al pasajero',
      'llegue': 'Espera al pasajero',
      'en_curso': 'Lleva al pasajero a la bandera roja',
    }[estado];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      EstadosViaje(estado: estado),
      const SizedBox(height: 4),
      Text(ayuda ?? ''),
      TarjetaPersona(
        nombre: pasajero?['nombre'] as String? ?? 'Pasajero',
        telefono: pasajero?['telefono'] as String?,
        fotoUrl: pasajero?['foto_url'] as String?,
        detalle: 'Cobrar ${soles(v['tarifa'] as num)}',
      ),
      if (boton != null)
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _ocupado ? null : _avanzar,
            child: Padding(
                padding: const EdgeInsets.all(12), child: Text(boton)),
          ),
        ),
    ]);
  }
}
