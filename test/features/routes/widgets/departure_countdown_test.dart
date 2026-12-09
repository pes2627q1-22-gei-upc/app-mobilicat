import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/routes/widgets/departure_countdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hora simulada dels tests: avança amb [_advance].
DateTime _now = DateTime(2026, 12, 9, 8);

LineArrival _departure(String line, Duration fromStart) => LineArrival(
  line: line,
  destination: 'Destí $line',
  scheduledTime: DateTime(2026, 12, 9, 8).add(fromStart),
);

/// Avança el rellotge i el temps dels temporitzadors alhora.
Future<void> _advance(WidgetTester tester, Duration duration) async {
  _now = _now.add(duration);
  await tester.pump(duration);
}

Future<void> _pump(WidgetTester tester, List<LineArrival> arrivals) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: UpcomingDepartures(
          arrivals: arrivals,
          clock: () => _now,
          empty: const Text('Cap sortida'),
          itemBuilder: (context, arrival, label) =>
              Text('${arrival.line}: $label'),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => _now = DateTime(2026, 12, 9, 8));

  group('text del compte enrere', () {
    final departure = DateTime(2026, 12, 9, 8, 10);

    test('minuts sencers que falten', () {
      expect(countdownLabel(departure, DateTime(2026, 12, 9, 8, 7)), '3 min');
      expect(
        countdownLabel(departure, DateTime(2026, 12, 9, 8, 8, 30)),
        '1 min',
      );
    });

    test('«Arribant» quan falta menys d’un minut', () {
      expect(
        countdownLabel(departure, DateTime(2026, 12, 9, 8, 9, 1)),
        'Arribant',
      );
      expect(countdownLabel(departure, departure), 'Arribant');
    });
  });

  testWidgets('el compte enrere baixa sol, sense dades noves', (tester) async {
    await _pump(tester, [_departure('L1', const Duration(minutes: 3))]);
    expect(find.text('L1: 3 min'), findsOneWidget);

    await _advance(tester, const Duration(minutes: 1));
    expect(find.text('L1: 2 min'), findsOneWidget);

    await _advance(tester, const Duration(minutes: 1));
    expect(find.text('L1: 1 min'), findsOneWidget);

    await _advance(tester, const Duration(seconds: 30));
    expect(find.text('L1: Arribant'), findsOneWidget);
  });

  testWidgets('s’actualitza cada pocs segons', (tester) async {
    await _pump(tester, [_departure('L1', const Duration(seconds: 65))]);
    expect(find.text('L1: 1 min'), findsOneWidget);

    // Al cap de 10 segons ja falta menys d'un minut.
    await _advance(tester, const Duration(seconds: 10));
    expect(find.text('L1: Arribant'), findsOneWidget);
  });

  testWidgets('les sortides que han passat desapareixen', (tester) async {
    await _pump(tester, [
      _departure('L1', const Duration(minutes: 1)),
      _departure('L2', const Duration(minutes: 5)),
    ]);
    expect(find.text('L1: 1 min'), findsOneWidget);
    expect(find.text('L2: 5 min'), findsOneWidget);

    await _advance(tester, const Duration(minutes: 2));
    expect(find.textContaining('L1'), findsNothing);
    expect(find.text('L2: 3 min'), findsOneWidget);

    await _advance(tester, const Duration(minutes: 4));
    expect(find.text('Cap sortida'), findsOneWidget);
  });
}
