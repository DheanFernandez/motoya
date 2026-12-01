import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supa.dart';
import '../widgets/avatar.dart';
import '../widgets/comunes.dart';
import '../widgets/menu_lateral.dart' show calificacion;

/// Mi perfil: ver mis datos y editar nombre, foto y (conductor) placa.
/// Celular y rol no se cambian: son la identidad de la cuenta.
class PerfilScreen extends StatefulWidget {
  const PerfilScreen({super.key});

  @override
  State<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends State<PerfilScreen> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _placa = TextEditingController();

  Map<String, dynamic>? _perfil;
  Map<String, dynamic>? _conductor;
  Object? _error;
  bool _guardando = false;
  bool _subiendoFoto = false;

  bool get _esConductor => _perfil?['rol'] == 'conductor';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _placa.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final p = await cargarMiPerfil();
      Map<String, dynamic>? c;
      if (p['rol'] == 'conductor') {
        c = await supa.from('conductores').select().eq('id', miId).single();
      }
      if (!mounted) return;
      setState(() {
        _perfil = p;
        _conductor = c;
        _error = null;
        _nombre.text = p['nombre'] as String? ?? '';
        _placa.text = c?['placa'] as String? ?? '';
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _guardando = true);
    try {
      await supa.rpc('actualizar_perfil', params: {
        'p_nombre': _nombre.text.trim(),
        // Se envía el contacto actual para no borrarlo.
        'p_contacto_nombre': _perfil?['contacto_emergencia_nombre'],
        'p_contacto_telefono': _perfil?['contacto_emergencia_telefono'],
        'p_placa': _esConductor ? _placa.text.trim() : null,
      });
      await _cargar();
      if (mounted) mostrarMensaje(context, 'Datos guardados');
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  // ---------------- Foto ----------------
  Future<void> _opcionesFoto() async {
    final tieneFoto = (_perfil?['foto_url'] as String?)?.isNotEmpty == true;
    final opcion = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(context, 'galeria'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Tomar una foto'),
            onTap: () => Navigator.pop(context, 'camara'),
          ),
          if (tieneFoto)
            ListTile(
              leading: Icon(Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error),
              title: const Text('Quitar foto'),
              onTap: () => Navigator.pop(context, 'quitar'),
            ),
        ]),
      ),
    );
    if (opcion == null) return;
    if (opcion == 'quitar') return _quitarFoto();
    await _subirFoto(
        opcion == 'camara' ? ImageSource.camera : ImageSource.gallery);
  }

  Future<void> _subirFoto(ImageSource origen) async {
    final XFile? img;
    try {
      // Reducida y comprimida: unos 50-150 KB en lugar de varios MB.
      img = await ImagePicker().pickImage(
        source: origen,
        maxWidth: 600,
        maxHeight: 600,
        imageQuality: 80,
        preferredCameraDevice: CameraDevice.front,
      );
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo abrir: $e');
      return;
    }
    if (img == null) return; // canceló
    setState(() => _subiendoFoto = true);
    try {
      final bytes = await img.readAsBytes();
      final nombre = img.name.toLowerCase();
      final ext = nombre.endsWith('.png')
          ? 'png'
          : nombre.endsWith('.webp')
              ? 'webp'
              : 'jpg';
      final tipo = ext == 'jpg' ? 'image/jpeg' : 'image/$ext';
      final ruta = '$miId/avatar.$ext';
      final bucket = supa.storage.from('avatares');
      await bucket.uploadBinary(ruta, bytes,
          fileOptions: FileOptions(upsert: true, contentType: tipo));
      // El parámetro ?v= evita que se vea la foto anterior guardada en caché.
      final url =
          '${bucket.getPublicUrl(ruta)}?v=${DateTime.now().millisecondsSinceEpoch}';
      await supa.rpc('actualizar_foto', params: {'p_url': url});
      await _cargar();
      if (mounted) mostrarMensaje(context, 'Foto actualizada');
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo subir la foto: ${mensajeError(e)}');
    } finally {
      if (mounted) setState(() => _subiendoFoto = false);
    }
  }

  Future<void> _quitarFoto() async {
    setState(() => _subiendoFoto = true);
    try {
      await supa.rpc('actualizar_foto', params: {'p_url': null});
      await _cargar();
    } catch (e) {
      if (mounted) mostrarMensaje(context, mensajeError(e));
    } finally {
      if (mounted) setState(() => _subiendoFoto = false);
    }
  }

  // ---------------- Interfaz ----------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mi perfil')),
      body: _perfil == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('No se pudo cargar tu perfil.\n${mensajeError(_error!)}',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                            onPressed: _cargar, child: const Text('Reintentar')),
                      ]),
                    ))
          : _contenido(),
    );
  }

  Widget _contenido() {
    final p = _perfil!;
    final cs = Theme.of(context).colorScheme;
    final creado = DateTime.tryParse(p['creado_en'] as String? ?? '')?.toLocal();
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Stack(children: [
              AvatarUsuario(
                  nombre: p['nombre'] as String? ?? '',
                  fotoUrl: p['foto_url'] as String?,
                  radio: 56),
              if (_subiendoFoto)
                const Positioned.fill(
                    child: Center(child: CircularProgressIndicator())),
              Positioned(
                right: 0,
                bottom: 0,
                child: IconButton.filled(
                  tooltip: 'Cambiar foto',
                  icon: const Icon(Icons.photo_camera, size: 20),
                  onPressed: _subiendoFoto ? null : _opcionesFoto,
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
                _esConductor
                    ? 'Tu foto la verá el pasajero que recojas'
                    : 'Tu foto la verá el conductor que te recoja',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ),
          const SizedBox(height: 24),
          const _Titulo('Datos personales'),
          TextFormField(
            controller: _nombre,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Nombre completo',
                prefixIcon: Icon(Icons.person_outline)),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'El nombre es obligatorio' : null,
          ),
          const SizedBox(height: 12),
          _SoloLectura(
              icono: Icons.phone_android,
              etiqueta: 'Celular',
              valor: p['telefono'] as String? ?? '-'),
          _SoloLectura(
              icono: _esConductor ? Icons.two_wheeler : Icons.person,
              etiqueta: 'Tipo de cuenta',
              valor: _esConductor ? 'Conductor' : 'Pasajero'),
          if (creado != null)
            _SoloLectura(
                icono: Icons.calendar_today_outlined,
                etiqueta: 'En MotoYa desde',
                valor:
                    '${creado.day.toString().padLeft(2, '0')}/${creado.month.toString().padLeft(2, '0')}/${creado.year}'),
          if (_esConductor) ...[
            const SizedBox(height: 16),
            const _Titulo('Mi mototaxi'),
            TextFormField(
              controller: _placa,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                  labelText: 'Placa', prefixIcon: Icon(Icons.badge_outlined)),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'La placa es obligatoria' : null,
            ),
            const SizedBox(height: 12),
            _SoloLectura(
                icono: Icons.verified_outlined,
                etiqueta: 'N.º de autorización municipal',
                valor: _conductor?['n_autorizacion'] as String? ?? '-'),
            _SoloLectura(
                icono: Icons.star_outline,
                etiqueta: 'Calificación',
                valor: calificacion(_conductor)),
          ],
          const SizedBox(height: 8),
          Text(
              'El celular y el tipo de cuenta no se pueden cambiar porque '
              'identifican tu cuenta.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _guardando ? null : _guardar,
            icon: const Icon(Icons.save_outlined),
            label: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_guardando ? 'Guardando…' : 'Guardar cambios'),
            ),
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
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(texto,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

class _SoloLectura extends StatelessWidget {
  const _SoloLectura(
      {required this.icono, required this.etiqueta, required this.valor});
  final IconData icono;
  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(icono),
      title: Text(etiqueta, style: const TextStyle(fontSize: 12)),
      subtitle: Text(valor,
          style: Theme.of(context).textTheme.bodyLarge),
      trailing: const Icon(Icons.lock_outline, size: 16),
    );
  }
}
