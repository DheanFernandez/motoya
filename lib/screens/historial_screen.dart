import 'package:flutter/material.dart';

import '../config.dart';
import '../services/geo.dart';
import '../services/supa.dart';

/// HU-13: historial de viajes del pasajero o del conductor.
class HistorialScreen extends StatefulWidget {
  const HistorialScreen({super.key, required this.esConductor});
  final bool esConductor;

  @override
  State<HistorialScreen> createState() => _HistorialScreenState();
}

class _HistorialScreenState extends State<HistorialScreen> {
  late Future<List<_Item>> _datos = _cargar();

  Future<List<_Item>> _cargar() async {
    final campo = widget.esConductor ? 'conductor_id' : 'pasajero_id';
    final viajes = await supa
        .from('viajes')
        .select()
        .eq(campo, miId)
        .inFilter('estado', widget.esConductor
            ? ['finalizado']
            : ['finalizado', 'cancelado', 'sin_conductor'])
        .order('creado_en', ascending: false)
        .limit(100);
    // "Sin conductor" solo se muestra para viajes programados que ya pasaron
    // (los normales siguen en pantalla para reintentar).
    final limite = DateTime.now().subtract(const Duration(minutes: 30));
    viajes.removeWhere((v) =>
        v['estado'] == 'sin_conductor' &&
        (v['programado_para'] == null ||
            DateTime.parse(v['programado_para'] as String).isAfter(limite)));
    if (viajes.isEmpty) return [];

    // Nombre de la otra persona del viaje
    final otroCampo = widget.esConductor ? 'pasajero_id' : 'conductor_id';
    final otrosIds =
        viajes.map((v) => v[otroCampo]).whereType<String>().toSet().toList();
    final ids = viajes.map((v) => v['id'] as String).toList();

    final res = await Future.wait([
      otrosIds.isEmpty
          ? Future.value(<Map<String, dynamic>>[])
          : supa.from('perfiles').select('id, nombre').inFilter('id', otrosIds),
      widget.esConductor || otrosIds.isEmpty
          ? Future.value(<Map<String, dynamic>>[])
          : supa.from('conductores').select('id, placa').inFilter('id', otrosIds),
      supa
          .from('calificaciones')
          .select('viaje_id, estrellas, comentario')
          .inFilter('viaje_id', ids),
    ]);
    final nombres = {for (final p in res[0]) p['id']: p['nombre'] as String};
    final placas = {for (final c in res[1]) c['id']: c['placa'] as String};
    final calif = {for (final c in res[2]) c['viaje_id']: c};

    return [
      for (final v in viajes)
        _Item(
          viaje: v,
          otro: nombres[v[otroCampo]],
          placa: placas[v[otroCampo]],
          calificacion: calif[v['id']],
        ),
    ];
  }

  Future<void> _recargar() async {
    final f = _cargar();
    setState(() => _datos = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mis viajes')),
      body: FutureBuilder<List<_Item>>(
        future: _datos,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${mensajeError(snap.error!)}'));
          }
          final items = snap.data!;
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: _recargar,
              child: ListView(children: const [
                SizedBox(height: 120),
                Icon(Icons.history, size: 64, color: Colors.grey),
                Center(child: Text('Aún no tienes viajes')),
              ]),
            );
          }
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                _resumen(items),
                for (final i in items) _tarjeta(i),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _resumen(List<_Item> items) {
    final finalizados = items.where((i) => i.viaje['estado'] == 'finalizado');
    final total = finalizados.fold<double>(
        0, (s, i) => s + (i.viaje['tarifa'] as num).toDouble());
    final comision = finalizados.fold<double>(
        0,
        (s, i) =>
            s +
            ((i.viaje['comision'] as num?)?.toDouble() ??
                (i.viaje['tarifa'] as num).toDouble() * kComision));
    final cifras = widget.esConductor
        ? [
            ('Viajes', '${finalizados.length}'),
            ('Cobrado', soles(total)),
            ('Comisión 5 %', soles(comision)),
          ]
        : [
            ('Viajes', '${finalizados.length}'),
            ('Gastado', soles(total)),
          ];
    return Card(
      margin: const EdgeInsets.all(12),
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            for (final (titulo, valor) in cifras)
              Expanded(
                child: Column(children: [
                  Text(valor,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  Text(titulo, style: const TextStyle(fontSize: 12)),
                ]),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tarjeta(_Item i) {
    final v = i.viaje;
    final sinConductor = v['estado'] == 'sin_conductor';
    final cancelado = v['estado'] == 'cancelado' || sinConductor;
    final programado = v['programado_para'] != null;
    final fecha = DateTime.parse(v['creado_en'] as String).toLocal();
    final duracion = v['inicio_en'] != null && v['fin_en'] != null
        ? DateTime.parse(v['fin_en'] as String)
            .difference(DateTime.parse(v['inicio_en'] as String))
            .inMinutes
        : null;
    final estrellas = i.calificacion?['estrellas'] as int?;
    final comentario = i.calificacion?['comentario'] as String?;

    final lineas = <String>[
      programado
          ? 'Programado: ${_fecha(DateTime.parse(v['programado_para'] as String).toLocal())}'
          : _fecha(fecha),
      if (i.otro != null)
        widget.esConductor
            ? 'Pasajero: ${i.otro}'
            : 'Conductor: ${i.otro}${i.placa != null ? ' · ${i.placa}' : ''}',
      '${(v['distancia_km'] as num).toStringAsFixed(2)} km'
          '${duracion != null ? ' · $duracion min' : ''}',
      if (comentario != null) '"$comentario"',
    ];

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: cancelado ? Colors.grey.shade300 : Colors.amber,
          child: Icon(
              sinConductor
                  ? Icons.event_busy
                  : cancelado
                      ? Icons.close
                      : Icons.two_wheeler,
              color: Colors.black87),
        ),
        title: Row(children: [
          Text(
              sinConductor
                  ? 'Sin conductor'
                  : cancelado
                      ? 'Cancelado'
                      : soles(v['tarifa'] as num),
              style: const TextStyle(fontWeight: FontWeight.bold)),
          const Spacer(),
          if (estrellas != null)
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var s = 1; s <= 5; s++)
                Icon(s <= estrellas ? Icons.star : Icons.star_border,
                    size: 16, color: Colors.amber),
            ])
          else if (!cancelado)
            const Text('Sin calificar',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
        subtitle: Text(lineas.join('\n')),
        isThreeLine: true,
      ),
    );
  }

  String _fecha(DateTime d) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(d.day)}/${dos(d.month)}/${d.year} ${dos(d.hour)}:${dos(d.minute)}';
  }
}

class _Item {
  _Item({required this.viaje, this.otro, this.placa, this.calificacion});
  final Map<String, dynamic> viaje;
  final String? otro;
  final String? placa;
  final Map<String, dynamic>? calificacion;
}
