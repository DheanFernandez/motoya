// HU-18 Viaje programado: reglas y textos (sin Flutter, para poder probarlos).
// Deben coincidir con programar_viaje() del SQL.

/// Anticipación mínima para programar un viaje.
const Duration kMinAnticipacion = Duration(minutes: 15);

/// Hasta cuántos días adelante se puede programar.
const Duration kMaxAnticipacion = Duration(days: 7);

/// Cuánto antes de la hora el servidor empieza a buscar conductor.
const Duration kBusquedaAntes = Duration(minutes: 10);

/// null si la hora es válida; si no, el mensaje para el pasajero.
String? validarHoraProgramada(DateTime hora, DateTime ahora) {
  if (hora.isBefore(ahora.add(kMinAnticipacion))) {
    return 'Elige una hora con al menos 15 minutos de anticipación';
  }
  if (hora.isAfter(ahora.add(kMaxAnticipacion))) {
    return 'Solo puedes programar hasta 7 días adelante';
  }
  return null;
}

/// Primera hora sugerida: dentro de 30 min, redondeada a los 5 min siguientes.
DateTime horaSugerida(DateTime ahora) {
  final t = ahora.add(const Duration(minutes: 30));
  final resto = t.minute % 5;
  final base = DateTime(t.year, t.month, t.day, t.hour, t.minute);
  return resto == 0 ? base : base.add(Duration(minutes: 5 - resto));
}

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

String _dos(int n) => n.toString().padLeft(2, '0');

/// "hoy 16:00", "mañana 07:30" o "vie 05/12 16:00" (hora local).
String describirHora(DateTime hora, DateTime ahora) {
  final h = hora.toLocal();
  final a = ahora.toLocal();
  final dia = DateTime(h.year, h.month, h.day);
  final hoy = DateTime(a.year, a.month, a.day);
  final diff = (dia.difference(hoy).inHours / 24).round();
  final hhmm = '${_dos(h.hour)}:${_dos(h.minute)}';
  if (diff == 0) return 'hoy $hhmm';
  if (diff == 1) return 'mañana $hhmm';
  return '${_dias[h.weekday - 1]} ${_dos(h.day)}/${_dos(h.month)} $hhmm';
}
