import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';

import '../../services/geo.dart';
import '../../services/supa.dart';

/// HU-10: calificación de 1 a 5 estrellas con comentario opcional.
class CalificarDialog extends StatefulWidget {
  const CalificarDialog({
    super.key,
    required this.viajeId,
    required this.tarifa,
    required this.nombreConductor,
  });
  final String viajeId;
  final double tarifa;
  final String nombreConductor;

  @override
  State<CalificarDialog> createState() => _CalificarDialogState();
}

class _CalificarDialogState extends State<CalificarDialog> {
  double _estrellas = 5;
  final _comentario = TextEditingController();
  bool _enviando = false;

  Future<void> _enviar() async {
    setState(() => _enviando = true);
    try {
      await supa.rpc('calificar_viaje', params: {
        'p_viaje': widget.viajeId,
        'p_estrellas': _estrellas.round(),
        'p_comentario': _comentario.text,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      final msg = mensajeError(e);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      if (msg.contains('ya fue calificado')) Navigator.pop(context);
      setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('¡Llegaste!'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Recuerda pagar ${soles(widget.tarifa)} en efectivo, Yape o Plin.'),
          const SizedBox(height: 16),
          Text('¿Cómo estuvo tu viaje con ${widget.nombreConductor}?'),
          const SizedBox(height: 8),
          RatingBar.builder(
            initialRating: _estrellas,
            minRating: 1,
            itemCount: 5,
            itemSize: 40,
            itemBuilder: (_, _) => const Icon(Icons.star, color: Colors.amber),
            onRatingUpdate: (r) => _estrellas = r,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _comentario,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Comentario (opcional)'),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: _enviando ? null : () => Navigator.pop(context),
            child: const Text('Omitir')),
        FilledButton(
            onPressed: _enviando ? null : _enviar, child: const Text('Enviar')),
      ],
    );
  }
}
