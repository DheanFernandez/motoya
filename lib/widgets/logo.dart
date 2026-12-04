import 'package:flutter/material.dart';

/// Azul de fondo del logo de MotoYa.
const kAzulMotoYa = Color(0xFF1B2940);

/// Logo de MotoYa (mototaxi + texto) sobre su fondo azul con esquinas
/// redondeadas, igual que en la presentación del equipo.
class LogoMotoYa extends StatelessWidget {
  const LogoMotoYa({super.key, this.alto = 140, this.conFondo = true});

  /// Alto del logo en píxeles lógicos.
  final double alto;

  /// Si es false se dibuja sin el recuadro azul (PNG transparente).
  final bool conFondo;

  @override
  Widget build(BuildContext context) {
    final imagen = Image.asset(
      conFondo
          ? 'assets/logo/motoya_logo_fondo.png'
          : 'assets/logo/motoya_logo.png',
      height: alto,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'MotoYa',
    );
    if (!conFondo) return imagen;
    return Center(
      child: Container(
        padding: EdgeInsets.all(alto * 0.08),
        decoration: BoxDecoration(
          color: kAzulMotoYa,
          borderRadius: BorderRadius.circular(alto * 0.16),
        ),
        child: imagen,
      ),
    );
  }
}
