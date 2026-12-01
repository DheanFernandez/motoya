import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../config.dart';
import '../../lugares.dart';
import '../../services/buscador.dart';
import '../../services/geo.dart';
import '../../services/programacion.dart';
import '../../services/supa.dart';
import '../../services/ubicacion.dart';
import '../../widgets/comunes.dart';
import '../../widgets/mapa.dart';
import '../../widgets/menu_lateral.dart';
import 'buscar_destino.dart';
import 'calificar_dialog.dart';
import 'programar.dart';

const _estadosActivos = [
  'buscando',
  'asignado',
  'sin_conductor',
  'aceptado',
  'llegue',
  'en_curso',
];

/// Pantalla del pasajero: HU-04, 05, 07, 08, 09, 10 (y espera de HU-12).
class PasajeroHome extends StatefulWidget {
  const PasajeroHome({super.key, required this.perfil});
  final Map<String, dynamic> perfil;

  @override
  State<PasajeroHome> createState() => _PasajeroHomeState();
}

class _PasajeroHomeState extends State<PasajeroHome>
    with WidgetsBindingObserver {
  final _mapa = MapController();
  late Map<String, dynamic> _perfil = widget.perfil;
  LatLng? _origen;
  LatLng? _destino;
  String? _destinoNombre; // null = punto tocado en el mapa
  bool _enviando = false;

  // Viaje en curso
  String? _viajeId;
  Map<String, dynamic>? _viaje;
  StreamSubscription? _subViaje;
  StreamSubscription? _subConductor;
  Timer? _poll;

  // Contador de 20 s de la oferta actual (HU-12)
  String? _ofertaActual;
  Timer? _timerOferta;

  // Conductor asignado (HU-07, HU-09)
  String? _conductorCargado;
  Map<String, dynamic>? _conductor; // placa, calificación, lat, lng
  Map<String, dynamic>? _perfilConductor; // nombre, teléfono

  String? _estadoAnterior;
  bool _calificacionMostrada = false;

  // Viajes programados pendientes (HU-18)
  List<Map<String, dynamic>> _programados = [];
  Timer? _vigiaProgramados;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _iniciar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vigiaProgramados?.cancel();
    _detenerSeguimiento();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver a la app: ¿empezó un viaje programado mientras no mirábamos?
    if (state == AppLifecycleState.resumed && _viajeId == null) {
      _buscarViajeActivo(avisar: true);
      _cargarProgramados();
    }
  }

  Future<void> _iniciar() async {
    _cargarProgramados();
    await _ubicar();
    // ¿Quedó un viaje abierto (o empezó uno programado)? Lo retomamos.
    await _buscarViajeActivo(avisar: true);
    // Con la app abierta, el servidor lanza el viaje programado 10 min antes:
    // revisamos cada 15 s cuando falta poco para que aparezca solo.
    _vigiaProgramados = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_viajeId != null || _programados.isEmpty) return;
      final proximo =
          DateTime.parse(_programados.first['programado_para'] as String);
      if (proximo.isBefore(
          DateTime.now().add(kBusquedaAntes + const Duration(minutes: 1)))) {
        _buscarViajeActivo(avisar: true);
        _cargarProgramados();
      }
    });
  }

  Future<void> _buscarViajeActivo({bool avisar = false}) async {
    try {
      final filas = await supa
          .from('viajes')
          .select('id, estado, programado_para')
          .eq('pasajero_id', miId)
          .inFilter('estado', _estadosActivos)
          .order('creado_en', ascending: false)
          .limit(1);
      if (!mounted || _viajeId != null || filas.isEmpty) return;
      final v = filas.first;
      final prog = v['programado_para'] as String?;
      // Un programado que se quedó sin conductor hace rato ya no se retoma
      // (queda en el historial).
      if (prog != null &&
          v['estado'] == 'sin_conductor' &&
          DateTime.parse(prog)
              .isBefore(DateTime.now().subtract(const Duration(minutes: 30)))) {
        return;
      }
      if (avisar && prog != null) {
        final hora = describirHora(DateTime.parse(prog), DateTime.now());
        mostrarMensaje(context, 'Tu viaje programado de $hora ya empezó');
      }
      _seguirViaje(v['id'] as String);
    } catch (_) {/* sin conexión: se reintenta luego */}
  }

  Future<void> _cargarProgramados() async {
    try {
      final r = await cargarProgramados();
      if (mounted) setState(() => _programados = r);
    } catch (_) {}
  }

  Future<void> _abrirProgramados() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => const ViajesProgramadosScreen()));
    _cargarProgramados();
  }

  Future<void> _recargarPerfil() async {
    try {
      final p = await cargarMiPerfil();
      if (mounted) setState(() => _perfil = p);
    } catch (_) {}
  }

  Future<void> _ubicar() async {
    final p = await obtenerUbicacion(context);
    if (p == null || !mounted) return;
    setState(() => _origen = p);
    _mapa.move(p, 16);
  }

  // ---------------- Destino: mapa, lugares frecuentes o búsqueda ----------------
  void _fijarDestino(LatLng p, String? nombre) {
    setState(() {
      _destino = p;
      _destinoNombre = nombre;
    });
    // Si eligió un lugar de la lista o de la búsqueda, mostramos el recorrido.
    if (nombre != null) {
      final o = _origen;
      if (o == null) {
        _mapa.move(p, 16);
      } else {
        _mapa.fitCamera(CameraFit.coordinates(
          coordinates: [o, p],
          padding: const EdgeInsets.fromLTRB(48, 90, 48, 300),
          maxZoom: 17,
        ));
      }
    }
  }

  Future<void> _abrirBusqueda() async {
    final r = await Navigator.push<ResultadoBusqueda>(context,
        MaterialPageRoute(builder: (_) => const BuscarDestinoScreen()));
    if (r != null && mounted && _viajeId == null) {
      _fijarDestino(r.punto, r.nombre);
    }
  }

  // ---------------- Solicitud (HU-04, HU-05) ----------------
  Future<void> _confirmar() async {
    if (_origen == null) {
      await _ubicar();
      if (_origen == null) return;
    }
    if (_destino == null) return;
    setState(() => _enviando = true);
    try {
      final id = await supa.rpc('solicitar_viaje', params: {
        'p_origen_lat': _origen!.latitude,
        'p_origen_lng': _origen!.longitude,
        'p_destino_lat': _destino!.latitude,
        'p_destino_lng': _destino!.longitude,
      });
      _seguirViaje(id as String);
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  // ---------------- Viaje programado (HU-18) ----------------
  Future<void> _programar() async {
    if (_origen == null) {
      await _ubicar();
      if (_origen == null) return;
    }
    if (_destino == null || !mounted) return;
    final hora = await elegirHoraProgramada(context);
    if (hora == null || !mounted) return;
    setState(() => _enviando = true);
    try {
      await supa.rpc('programar_viaje', params: {
        'p_origen_lat': _origen!.latitude,
        'p_origen_lng': _origen!.longitude,
        'p_destino_lat': _destino!.latitude,
        'p_destino_lng': _destino!.longitude,
        'p_programado_para': hora.toUtc().toIso8601String(),
      });
      if (!mounted) return;
      mostrarMensaje(context,
          'Listo: viaje programado para ${describirHora(hora, DateTime.now())}');
      setState(() {
        _destino = null;
        _destinoNombre = null;
      });
      _cargarProgramados();
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  // ---------------- Seguimiento del viaje (HU-08) ----------------
  void _seguirViaje(String id) {
    _detenerSeguimiento();
    _viajeId = id;
    _calificacionMostrada = false;
    _estadoAnterior = null;
    // Realtime: cada cambio del viaje dispara una lectura.
    _subViaje = supa
        .from('viajes')
        .stream(primaryKey: ['id'])
        .eq('id', id)
        .listen((_) => _refrescar(), onError: (_) {});
    // Respaldo por si Realtime se corta: lectura cada 4 s.
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _refrescar());
    _refrescar();
  }

  void _detenerSeguimiento() {
    _subViaje?.cancel();
    _subConductor?.cancel();
    _poll?.cancel();
    _timerOferta?.cancel();
    _subViaje = _subConductor = null;
    _poll = _timerOferta = null;
  }

  Future<void> _refrescar() async {
    final id = _viajeId;
    if (id == null) return;
    try {
      final v =
          await supa.from('viajes').select().eq('id', id).maybeSingle();
      if (!mounted || v == null || id != _viajeId) return;
      _alCambiarViaje(v);
    } catch (_) {/* sin conexión: se reintenta en el siguiente ciclo */}
  }

  void _alCambiarViaje(Map<String, dynamic> v) {
    final estado = v['estado'] as String;
    setState(() => _viaje = v);

    if (estado != _estadoAnterior) {
      if (estado == 'llegue') {
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
        mostrarMensaje(context, '¡Tu mototaxi llegó!');
      } else if (estado == 'aceptado') {
        HapticFeedback.mediumImpact();
      }
      _estadoAnterior = estado;
    }

    // Contador de 20 s: si el conductor no responde, pasa al siguiente.
    if (estado == 'asignado') {
      final oferta = '${v['conductor_id']}|${v['oferta_en']}';
      if (oferta != _ofertaActual) {
        _ofertaActual = oferta;
        _programarTimeout(const Duration(seconds: kSegundosOferta));
      }
    } else {
      _timerOferta?.cancel();
      _ofertaActual = null;
    }

    // Datos y ubicación del conductor asignado
    final cid = v['conductor_id'] as String?;
    if (['aceptado', 'llegue', 'en_curso', 'finalizado'].contains(estado) &&
        cid != null &&
        cid != _conductorCargado) {
      _cargarConductor(cid);
    }

    if (estado == 'finalizado') {
      _poll?.cancel();
      _subConductor?.cancel();
      if (!_calificacionMostrada) {
        _calificacionMostrada = true;
        _calificar();
      }
    } else if (estado == 'cancelado') {
      _terminar();
    }
  }

  void _programarTimeout(Duration d) {
    _timerOferta?.cancel();
    _timerOferta = Timer(d, () async {
      final id = _viajeId;
      if (id == null || _viaje?['estado'] != 'asignado') return;
      try {
        final r = await supa.rpc('verificar_timeout', params: {'p_viaje': id});
        // Si el reloj del servidor aún no llega a 20 s, vuelve a intentar.
        if (r == 'asignado' && _ofertaActual != null) {
          _refrescar();
          _programarTimeout(const Duration(seconds: 3));
        }
      } catch (_) {}
    });
  }

  Future<void> _cargarConductor(String cid) async {
    _conductorCargado = cid;
    _subConductor?.cancel();
    try {
      final datos = await Future.wait([
        supa.from('perfiles').select('nombre, telefono, foto_url').eq('id', cid).single(),
        supa.from('conductores').select().eq('id', cid).single(),
      ]);
      if (!mounted) return;
      setState(() {
        _perfilConductor = datos[0];
        _conductor = datos[1];
      });
    } catch (_) {
      _conductorCargado = null; // se reintenta en el próximo refresco
      return;
    }
    // HU-09: el marcador del mototaxi se mueve con Realtime.
    _subConductor = supa
        .from('conductores')
        .stream(primaryKey: ['id'])
        .eq('id', cid)
        .listen((rows) {
      if (rows.isNotEmpty && mounted) setState(() => _conductor = rows.first);
    }, onError: (_) {});
  }

  Future<void> _cancelar() async {
    final id = _viajeId;
    if (id == null) return;
    try {
      await supa.rpc('cancelar_viaje', params: {'p_viaje': id});
      _terminar();
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    }
  }

  Future<void> _reintentar() async {
    try {
      await supa.rpc('reintentar_busqueda', params: {'p_viaje': _viajeId});
      _refrescar();
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    }
  }

  Future<void> _calificar() async {
    final v = _viaje!;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => CalificarDialog(
        viajeId: v['id'] as String,
        tarifa: (v['tarifa'] as num).toDouble(),
        nombreConductor: _perfilConductor?['nombre'] as String? ?? 'tu conductor',
      ),
    );
    _terminar();
  }

  void _terminar() {
    _detenerSeguimiento();
    if (!mounted) return;
    setState(() {
      _viajeId = null;
      _viaje = null;
      _destino = null;
      _destinoNombre = null;
      _conductor = null;
      _perfilConductor = null;
      _conductorCargado = null;
      _ofertaActual = null;
    });
    _cargarProgramados();
  }

  /// Hora pedida si el viaje actual nació de un viaje programado.
  DateTime? get _horaProgramada {
    final p = _viaje?['programado_para'] as String?;
    return p == null ? null : DateTime.parse(p);
  }

  /// El servidor reintenta un programado hasta 5 min después de la hora.
  bool get _sigueBuscandoProgramado {
    final h = _horaProgramada;
    return h != null &&
        DateTime.now().isBefore(h.add(const Duration(minutes: 5)));
  }

  // ---------------- Interfaz ----------------
  @override
  Widget build(BuildContext context) {
    final estado = _viaje?['estado'] as String?;
    final v = _viaje;
    final origen = v != null
        ? LatLng((v['origen_lat'] as num).toDouble(),
            (v['origen_lng'] as num).toDouble())
        : _origen;
    final destino = v != null
        ? LatLng((v['destino_lat'] as num).toDouble(),
            (v['destino_lng'] as num).toDouble())
        : _destino;
    LatLng? moto;
    if (_conductor?['lat'] != null &&
        ['aceptado', 'llegue', 'en_curso'].contains(estado)) {
      moto = LatLng((_conductor!['lat'] as num).toDouble(),
          (_conductor!['lng'] as num).toDouble());
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Hola, ${(_perfil['nombre'] as String).split(' ').first}'),
      ),
      drawer: MenuLateral(
        perfil: _perfil,
        onVolver: () {
          _recargarPerfil();
          _cargarProgramados();
        },
        puedeCerrarSesion: _viajeId == null,
        onCerrarSesion: () => supa.auth.signOut(),
      ),
      body: Stack(
        children: [
          MapaBase(
            controller: _mapa,
            centro: _origen ?? const LatLng(kLatInicial, kLngInicial),
            onTap: _viajeId == null ? (p) => _fijarDestino(p, null) : null,
            linea: origen != null && destino != null ? [origen, destino] : null,
            marcadores: [
              if (origen != null)
                marcador(origen, Icons.person_pin_circle, Colors.green),
              if (destino != null) marcador(destino, Icons.flag, Colors.red),
              if (moto != null) marcadorMoto(moto),
            ],
          ),
          if (_viajeId == null)
            Positioned(
              left: 12,
              right: 68,
              top: 12,
              child: _BarraBusqueda(onTap: _abrirBusqueda),
            ),
          if (_viajeId == null && _programados.isNotEmpty)
            Positioned(
              left: 12,
              top: 70,
              child: _AvisoProgramados(
                programados: _programados,
                onTap: _abrirProgramados,
              ),
            ),
          Positioned(
            right: 12,
            top: 12,
            child: FloatingActionButton.small(
              heroTag: 'ubicar',
              onPressed: _viajeId == null ? _ubicar : () {
                if (moto != null) _mapa.move(moto, 16);
              },
              child: Icon(_viajeId == null ? Icons.my_location : Icons.two_wheeler),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Panel(child: _panel(estado, origen, destino)),
          ),
        ],
      ),
    );
  }

  /// Franja deslizable con los lugares más visitados (lib/lugares.dart).
  Widget _franjaLugares() {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: kLugaresFrecuentes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final l = kLugaresFrecuentes[i];
          final elegido = _destinoNombre == l.nombre && _destino == l.punto;
          return ChoiceChip(
            avatar: Icon(l.icono, size: 18),
            label: Text(l.nombre),
            selected: elegido,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => _fijarDestino(l.punto, l.nombre),
          );
        },
      ),
    );
  }

  Widget _panel(String? estado, LatLng? origen, LatLng? destino) {
    switch (estado) {
      case null:
        if (_origen == null) {
          return Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Necesitamos tu ubicación para pedir un mototaxi.'),
            const SizedBox(height: 8),
            FilledButton.icon(
                onPressed: _ubicar,
                icon: const Icon(Icons.gps_fixed),
                label: const Text('Usar mi ubicación')),
          ]);
        }
        if (_destino == null) {
          return Column(mainAxisSize: MainAxisSize.min, children: [
            const ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(Icons.touch_app),
              title: Text('¿A dónde vas?'),
              subtitle: Text('Elige un lugar, búscalo arriba o toca el mapa'),
            ),
            _franjaLugares(),
          ]);
        }
        final km = distanciaViajeKm(_origen!, _destino!);
        return Column(mainAxisSize: MainAxisSize.min, children: [
          _franjaLugares(),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.flag, color: Colors.red),
            const SizedBox(width: 8),
            Expanded(
              child: Text(_destinoNombre ?? 'Punto marcado en el mapa',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            IconButton(
              tooltip: 'Quitar destino',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close),
              onPressed: () => setState(() {
                _destino = null;
                _destinoNombre = null;
              }),
            ),
          ]),
          Row(children: [
            const Icon(Icons.route),
            const SizedBox(width: 8),
            Text('${km.toStringAsFixed(2)} km aprox.'),
            const Spacer(),
            Text(soles(calcularTarifa(km)),
                style: Theme.of(context).textTheme.headlineSmall),
          ]),
          const Align(
              alignment: Alignment.centerLeft,
              child: Text('Tarifa estimada · pago en efectivo, Yape o Plin',
                  style: TextStyle(fontSize: 12))),
          const SizedBox(height: 12),
          Row(children: [
            OutlinedButton.icon(
              onPressed: _enviando ? null : _programar,
              icon: const Icon(Icons.schedule),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Programar'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _enviando ? null : _confirmar,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_enviando ? 'Enviando…' : 'Confirmar MotoYa'),
                ),
              ),
            ),
          ]),
        ]);
      case 'buscando':
      case 'asignado':
        final prog = _horaProgramada;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const CircularProgressIndicator(),
            title: const Text('Buscando conductor…'),
            subtitle: Text(prog == null
                ? 'Avisando al mototaxi más cercano'
                : 'Tu viaje programado de ${describirHora(prog, DateTime.now())}'),
          ),
          TextButton(onPressed: _cancelar, child: const Text('Cancelar')),
        ]);
      case 'sin_conductor':
        return Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.info_outline, color: Colors.orange),
            title: const Text('No hay conductores disponibles'),
            subtitle: Text(_sigueBuscandoProgramado
                ? 'Seguimos buscando para tu viaje programado de '
                    '${describirHora(_horaProgramada!, DateTime.now())}.'
                : 'Ningún mototaxi libre a menos de 2 km.'),
          ),
          Row(children: [
            Expanded(
                child: OutlinedButton(
                    onPressed: _cancelar, child: const Text('Cancelar'))),
            const SizedBox(width: 12),
            Expanded(
                child: FilledButton(
                    onPressed: _reintentar, child: const Text('Reintentar'))),
          ]),
        ]);
      case 'aceptado':
      case 'llegue':
      case 'en_curso':
        final titulos = {
          'aceptado': 'Tu mototaxi está en camino',
          'llegue': '¡Tu mototaxi llegó! Sal a encontrarlo',
          'en_curso': 'Viaje en curso',
        };
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Text(titulos[estado]!,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          EstadosViaje(estado: estado),
          const Divider(),
          TarjetaPersona(
            nombre: _perfilConductor?['nombre'] as String? ?? 'Cargando…',
            telefono: _perfilConductor?['telefono'] as String?,
            fotoUrl: _perfilConductor?['foto_url'] as String?,
            detalle:
                'Placa ${_conductor?['placa'] ?? '-'} · ★ ${calificacion(_conductor)}',
          ),
          Row(children: [
            Text('A pagar: ${soles(_viaje!['tarifa'] as num)}'),
            const Spacer(),
            if (estado != 'en_curso')
              TextButton(onPressed: _cancelar, child: const Text('Cancelar')),
          ]),
        ]);
      case 'finalizado':
        return Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Viaje finalizado'),
          Text('Paga ${soles(_viaje!['tarifa'] as num)} al conductor'),
          FilledButton(onPressed: _calificar, child: const Text('Calificar')),
        ]);
      default:
        return const SizedBox.shrink();
    }
  }
}

/// Barra "¿A dónde vas?" sobre el mapa; abre la pantalla de búsqueda.
class _BarraBusqueda extends StatelessWidget {
  const _BarraBusqueda({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(28),
      color: Theme.of(context).colorScheme.surface,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Icon(Icons.search),
            SizedBox(width: 12),
            Expanded(
              child: Text('¿A dónde vas?',
                  style: TextStyle(fontSize: 16, color: Colors.black54)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Aviso sobre el mapa: "Programado · hoy 16:00" (+N si hay más).
class _AvisoProgramados extends StatelessWidget {
  const _AvisoProgramados({required this.programados, required this.onTap});
  final List<Map<String, dynamic>> programados;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hora = describirHora(
        DateTime.parse(programados.first['programado_para'] as String),
        DateTime.now());
    final mas = programados.length > 1 ? '  +${programados.length - 1}' : '';
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      color: Theme.of(context).colorScheme.primaryContainer,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.event, size: 18),
            const SizedBox(width: 6),
            Text('Programado · $hora$mas',
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
