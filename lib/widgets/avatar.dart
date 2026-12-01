import 'package:flutter/material.dart';

/// Foto de perfil en círculo. Si no hay foto, muestra las iniciales.
class AvatarUsuario extends StatelessWidget {
  const AvatarUsuario(
      {super.key, required this.nombre, this.fotoUrl, this.radio = 20});
  final String nombre;
  final String? fotoUrl;
  final double radio;

  static String iniciales(String nombre) {
    final partes =
        nombre.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final letras = partes.take(2).map((p) => p[0].toUpperCase()).join();
    return letras.isEmpty ? '?' : letras;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final url = fotoUrl;
    final texto = Text(iniciales(nombre),
        style: TextStyle(
            fontSize: radio * 0.8,
            fontWeight: FontWeight.bold,
            color: cs.onPrimaryContainer));
    if (url == null || url.isEmpty) {
      return CircleAvatar(
          radius: radio, backgroundColor: cs.primaryContainer, child: texto);
    }
    return CircleAvatar(
      radius: radio,
      backgroundColor: cs.primaryContainer,
      child: ClipOval(
        child: Image.network(
          url,
          width: radio * 2,
          height: radio * 2,
          fit: BoxFit.cover,
          // Sin internet o foto borrada: vuelve a las iniciales.
          errorBuilder: (_, _, _) => Center(child: texto),
          loadingBuilder: (_, child, progreso) => progreso == null
              ? child
              : SizedBox(
                  width: radio,
                  height: radio,
                  child: const CircularProgressIndicator(strokeWidth: 2)),
        ),
      ),
    );
  }
}
