import 'package:app_mobilicat/features/home/model/expected_delay.dart';
import 'package:app_mobilicat/features/home/widgets/expected_delay_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Retard previst (US #33).
void main() {
  test('es llegeix de l’API, o res si no n’hi ha', () {
    expect(
      ExpectedDelay.tryParse({
        'seconds': 150,
        'sampleSize': 30,
        'basis': 'TIME',
      }),
      const ExpectedDelay(seconds: 150, sampleSize: 30),
    );
    for (final bad in [
      null,
      'x',
      <String, Object>{},
      {'seconds': '3'},
    ]) {
      expect(ExpectedDelay.tryParse(bad), isNull);
    }
  });

  for (final (seconds, text) in [
    (180, 'Retard previst: ~3 min'),
    (31, 'Retard previst: ~1 min'),
    (20, 'Sol ser puntual'),
    (-25, 'Sol ser puntual'),
    (-120, 'Sol avançar-se ~2 min'),
  ]) {
    test('$seconds segons: $text', () {
      expect(
        expectedDelayText(ExpectedDelay(seconds: seconds, sampleSize: 10)),
        text,
      );
    });
  }

  testWidgets('en tocar-lo explica d’on surt', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: ExpectedDelayChip(
              delay: ExpectedDelay(seconds: 180, sampleSize: 24),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Retard previst: ~3 min'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(
      find.text(
        'Calculat amb les últimes 24 sortides d’aquesta línia en aquesta '
        'parada. No és temps real.',
      ),
      findsOneWidget,
    );
  });
}
