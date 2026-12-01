import 'package:flutter/material.dart';

import '../../services/geo.dart';
import '../../services/programacion.dart';
import '../../services/supa.dart';
import '../../widgets/comunes.dart';

/// HU-18: hoja para elegir el día y la hora del viaje programado.
/// Devuelve la hora elegida (local) o null si el pasajero cancela.
Future<DateTime?> elegirHoraProgramada(BuildContext context) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _HojaProgramar(),
  );
}

class _HojaProgramar extends StatefulWidget {
  const _HojaProgramar();

  @override
  State<_HojaProgramar> createState() => _HojaProgramarState();
}

class _HojaProgramarState extends State<_HojaProgramar> {
  late DateTime _hora = horaSugerida(DateTime.now());

  DateTime get _hoy {
    final a = DateTime.now();
    return DateTime(a.year, a.month, a.day);
  }

  void _elegirDia(DateTime dia) {
    setState(
      () => _hora = DateTime(
        dia.year,
        dia.month,
        dia.day,
        _hora.hour,
        _hora.minute,
      ),
    );
  }

  Future<void> _elegirHora() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_hora),
      helpText: 'Hora de recojo',
    );
    if (t == null) return;
    setState(
      () => _hora = DateTime(
        _hora.year,
        _hora.month,
        _hora.day,
        t.hour,
        t.minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ahora = DateTime.now();
    final error = validarHoraProgramada(_hora, ahora);
    final tt = Theme.of(context).textTheme;
    final dias = [for (var i = 0; i <= 7; i++) _hoy.add(Duration(days: i))];
    final hh = TimeOfDay.fromDateTime(_hora);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Programar viaje', style: tt.titleLarge),
            const SizedBox(height: 4),
            const Text(
              'Buscaremos tu mototaxi 10 minutos antes, '
              'aunque tengas la app cerrada.',
            ),
            const SizedBox(height: 16),
            const Text('Día'),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: dias.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final d = dias[i];
                  final elegido =
                      d.year == _hora.year &&
                      d.month == _hora.month &&
                      d.day == _hora.day;
                  final texto = describirHora(d, ahora).split(' ');
                  // "hoy", "mañana" o "vie 05/12"
                  final etiqueta = texto.length > 2
                      ? '${texto[0]} ${texto[1]}'
                      : texto.first;
                  return ChoiceChip(
                    label: Text(etiqueta),
                    selected: elegido,
                    showCheckmark: false,
                    onSelected: (_) => _elegirDia(d),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            const Text('Hora de recojo'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _elegirHora,
              icon: const Icon(Icons.schedule),
              label: Text(
                '${hh.hour.toString().padLeft(2, '0')}:'
                '${hh.minute.toString().padLeft(2, '0')}',
                style: tt.headlineSmall,
              ),
            ),
            const SizedBox(height: 12),
            if (error != null)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else
              Text('Recojo ${describirHora(_hora, ahora)}'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: error == null
                    ? () => Navigator.pop(context, _hora)
                    : null,
                icon: const Icon(Icons.event_available),
                label: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Programar MotoYa'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lista de viajes programados del pasajero, con opción de cancelar.
class ViajesProgramadosScreen extends StatefulWidget {
  const ViajesProgramadosScreen({super.key});

  @override
  State<ViajesProgramadosScreen> createState() =>
      _ViajesProgramadosScreenState();
}

class _ViajesProgramadosScreenState extends State<ViajesProgramadosScreen> {
  late Future<List<Map<String, dynamic>>> _datos = cargarProgramados();

  Future<void> _recargar() async {
    final f = cargarProgramados();
    setState(() => _datos = f);
    await f;
  }

  Future<void> _cancelar(Map<String, dynamic> v) async {
    final hora = describirHora(
      DateTime.parse(v['programado_para'] as String),
      DateTime.now(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Cancelar viaje programado?'),
        content: Text('Tu viaje de $hora se cancelará.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supa.rpc('cancelar_viaje', params: {'p_viaje': v['id']});
      if (mounted) mostrarMensaje(context, 'Viaje programado cancelado');
      _recargar();
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Viajes programados')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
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
              child: ListView(
                children: const [
                  SizedBox(height: 120),
                  Icon(Icons.event_busy, size: 64, color: Colors.grey),
                  SizedBox(height: 8),
                  Center(child: Text('No tienes viajes programados')),
                  SizedBox(height: 4),
                  Center(
                    child: Text(
                      'Elige un destino y toca "Programar"',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                ],
              ),
            );
          }
          final ahora = DateTime.now();
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                for (final v in items)
                  Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Colors.amber,
                        child: Icon(Icons.event, color: Colors.black87),
                      ),
                      title: Text(
                        describirHora(
                          DateTime.parse(v['programado_para'] as String),
                          ahora,
                        ),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${(v['distancia_km'] as num).toStringAsFixed(2)} km'
                        ' · ${soles(v['tarifa'] as num)}',
                      ),
                      trailing: TextButton(
                        onPressed: () => _cancelar(v),
                        child: const Text('Cancelar'),
                      ),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Buscamos tu mototaxi 10 minutos antes de la hora. '
                    'Abre la app para ver quién te recoge.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Viajes en estado 'programado' del pasajero, del más próximo al más lejano.
Future<List<Map<String, dynamic>>> cargarProgramados() async {
  final r = await supa
      .from('viajes')
      .select()
      .eq('pasajero_id', miId)
      .eq('estado', 'programado')
      .order('programado_para');
  return List<Map<String, dynamic>>.from(r);
}
