import 'dart:async';

import 'package:flutter/material.dart';

import '../../lugares.dart';
import '../../services/buscador.dart';

/// Pantalla "¿A dónde vas?": escribe un lugar de Huamanga y elige un
/// resultado. Devuelve un [ResultadoBusqueda] o null si se cancela.
class BuscarDestinoScreen extends StatefulWidget {
  const BuscarDestinoScreen({super.key});

  @override
  State<BuscarDestinoScreen> createState() => _BuscarDestinoScreenState();
}

class _BuscarDestinoScreenState extends State<BuscarDestinoScreen> {
  final _texto = TextEditingController();
  Timer? _espera;
  List<ResultadoBusqueda> _resultados = [];
  bool _buscando = false;
  String? _error;
  int _consulta = 0;

  @override
  void dispose() {
    _espera?.cancel();
    _texto.dispose();
    super.dispose();
  }

  void _alEscribir(String t) {
    _espera?.cancel();
    setState(() {}); // refresca la lista de lugares frecuentes filtrada
    if (t.trim().length < 3) {
      setState(() {
        _resultados = [];
        _buscando = false;
        _error = null;
      });
      return;
    }
    // Espera a que deje de escribir (y respeta 1 búsqueda/seg de Nominatim).
    _espera = Timer(const Duration(milliseconds: 800), () => _buscar(t));
  }

  Future<void> _buscar(String t) async {
    final n = ++_consulta;
    setState(() {
      _buscando = true;
      _error = null;
    });
    try {
      final r = await buscarLugares(t);
      if (!mounted || n != _consulta) return;
      setState(() => _resultados = r);
    } catch (_) {
      if (!mounted || n != _consulta) return;
      setState(() {
        _resultados = [];
        _error = 'No se pudo buscar. Revisa tu conexión.';
      });
    } finally {
      if (mounted && n == _consulta) setState(() => _buscando = false);
    }
  }

  String _normalizar(String s) {
    const de = 'áéíóúüñ';
    const a = 'aeiouun';
    var r = s.toLowerCase();
    for (var i = 0; i < de.length; i++) {
      r = r.replaceAll(de[i], a[i]);
    }
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final t = _normalizar(_texto.text.trim());
    final frecuentes = kLugaresFrecuentes
        .where((l) =>
            t.isEmpty ||
            _normalizar('${l.nombre} ${l.detalle ?? ''}').contains(t))
        .toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _texto,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: '¿A dónde vas? (solo Huamanga)',
            border: InputBorder.none,
          ),
          onChanged: _alEscribir,
          onSubmitted: (v) {
            _espera?.cancel();
            if (v.trim().length >= 3) _buscar(v);
          },
        ),
        actions: [
          if (_texto.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () {
                _texto.clear();
                _alEscribir('');
              },
            ),
        ],
        bottom: _buscando
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2))
            : null,
      ),
      body: ListView(
        children: [
          if (frecuentes.isNotEmpty) ...[
            const _Titulo('Lugares frecuentes'),
            for (final l in frecuentes)
              ListTile(
                leading: Icon(l.icono),
                title: Text(l.nombre),
                subtitle: l.detalle == null ? null : Text(l.detalle!),
                onTap: () => Navigator.pop(context,
                    ResultadoBusqueda(l.nombre, l.detalle ?? '', l.punto)),
              ),
          ],
          if (t.length >= 3) ...[
            const _Titulo('Resultados en Huamanga'),
            if (_error != null)
              ListTile(
                leading: const Icon(Icons.wifi_off),
                title: Text(_error!),
              )
            else if (!_buscando && _resultados.isEmpty)
              const ListTile(
                leading: Icon(Icons.search_off),
                title: Text('Sin resultados'),
                subtitle: Text(
                    'Prueba con otro nombre o toca el mapa para marcar tu destino.'),
              ),
            for (final r in _resultados)
              ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: Text(r.nombre),
                subtitle: r.detalle.isEmpty ? null : Text(r.detalle),
                onTap: () => Navigator.pop(context, r),
              ),
          ],
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Búsqueda: © colaboradores de OpenStreetMap',
                style: TextStyle(fontSize: 11, color: Colors.grey)),
          ),
        ],
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(texto,
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}
