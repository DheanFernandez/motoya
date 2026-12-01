import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/widgets/avatar.dart';
import 'package:motoya/widgets/menu_lateral.dart';

void main() {
  test('iniciales del avatar', () {
    expect(AvatarUsuario.iniciales('juan pérez quispe'), 'JP');
    expect(AvatarUsuario.iniciales('  Ana '), 'A');
    expect(AvatarUsuario.iniciales(''), '?');
  });

  test('texto de calificación', () {
    expect(calificacion(null), 'Nuevo');
    expect(
        calificacion({'total_calificaciones': 3, 'calificacion_promedio': 4.666}),
        '4.7 (3)');
  });

  Future<void> abrirMenu(WidgetTester t, Map<String, dynamic> perfil,
      {Map<String, dynamic>? conductor, bool puede = true}) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: AppBar(),
        drawer: MenuLateral(
          perfil: perfil,
          conductor: conductor,
          puedeCerrarSesion: puede,
          onVolver: () {},
          onCerrarSesion: () async {},
        ),
      ),
    ));
    await t.tap(find.byTooltip('Open navigation menu'));
    await t.pumpAndSettle();
  }

  testWidgets('menú del pasajero tiene Seguridad', (t) async {
    await abrirMenu(t, {'nombre': 'Ana Torres', 'rol': 'pasajero'});
    expect(find.text('AT'), findsOneWidget);
    expect(find.text('Mi perfil'), findsOneWidget);
    expect(find.text('Historial de viajes'), findsOneWidget);
    expect(find.text('Seguridad'), findsOneWidget);
    expect(find.text('Cerrar sesión'), findsOneWidget);
  });

  testWidgets('menú del conductor: sin Seguridad, con placa y calificación',
      (t) async {
    await abrirMenu(t, {'nombre': 'Luis Rojas', 'rol': 'conductor'},
        conductor: {
          'placa': 'AB-123',
          'total_calificaciones': 2,
          'calificacion_promedio': 5
        },
        puede: false);
    expect(find.text('Seguridad'), findsNothing);
    expect(find.text('AB-123'), findsOneWidget);
    expect(find.text('5.0 (2)'), findsOneWidget);
    expect(find.text('Termina tu viaje primero'), findsOneWidget);
  });
}
