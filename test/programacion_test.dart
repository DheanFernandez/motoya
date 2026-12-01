import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:motoya/screens/pasajero/programar.dart';
import 'package:motoya/services/programacion.dart';

void main() {
  final ahora = DateTime(2026, 12, 1, 10, 7); // martes

  test('Valida la anticipación mínima y máxima', () {
    expect(
      validarHoraProgramada(ahora.add(const Duration(minutes: 10)), ahora),
      isNotNull,
    );
    expect(
      validarHoraProgramada(ahora.add(const Duration(minutes: 15)), ahora),
      isNull,
    );
    expect(
      validarHoraProgramada(ahora.add(const Duration(days: 7)), ahora),
      isNull,
    );
    expect(
      validarHoraProgramada(
        ahora.add(const Duration(days: 7, minutes: 1)),
        ahora,
      ),
      isNotNull,
    );
  });

  test('La hora sugerida es válida y redondeada a 5 min', () {
    final h = horaSugerida(ahora);
    expect(h, DateTime(2026, 12, 1, 10, 40));
    expect(validarHoraProgramada(h, ahora), isNull);
    expect(
      horaSugerida(DateTime(2026, 12, 1, 23, 50)),
      DateTime(2026, 12, 2, 0, 20),
    );
  });

  test('Describe la hora en palabras', () {
    expect(describirHora(DateTime(2026, 12, 1, 16, 0), ahora), 'hoy 16:00');
    expect(describirHora(DateTime(2026, 12, 2, 7, 5), ahora), 'mañana 07:05');
    expect(
      describirHora(DateTime(2026, 12, 5, 16, 0), ahora),
      'sáb 05/12 16:00',
    );
  });

  testWidgets('La hoja para programar se abre y devuelve una hora válida',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 690 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    DateTime? elegida;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => elegida = await elegirHoraProgramada(c),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('hoy'), findsOneWidget);
    expect(find.text('mañana'), findsOneWidget);
    await tester.tap(find.text('mañana'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Programar MotoYa'));
    await tester.pumpAndSettle();
    expect(elegida, isNotNull);
    expect(validarHoraProgramada(elegida!, DateTime.now()), isNull);
  });
}
