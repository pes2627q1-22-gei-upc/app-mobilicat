import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/widgets/scheduled_trip_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../scheduled_trip_samples.dart';

const _origin = ScheduledTripPlace(name: 'A');
const _destination = ScheduledTripPlace(name: 'B');

var _permissionRequests = 0;

Future<void> _open(
  WidgetTester tester, {
  int? durationMinutes,
  bool enabled = true,
  bool granted = true,
}) async {
  _permissionRequests = 0;
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ScheduledTripSheet(
          today: sampleToday,
          origin: _origin,
          destination: _destination,
          durationMinutes: durationMinutes,
          showGoogleSync: false,
          notificationsEnabled: () => enabled,
          requestNotificationPermission: () async {
            _permissionRequests++;
            return granted;
          },
        ),
      ),
    ),
  );
}

Future<void> _chooseTenMinutes(WidgetTester tester) async {
  await tester.ensureVisible(find.text('10 min'));
  await tester.tap(find.text('10 min'));
  await tester.pumpAndSettle();
}

void main() {
  const noDuration =
      'Sense la durada del trajecte no podem calcular quan has de sortir.';
  const off =
      'Tens les notificacions desactivades a Preferències. Activa-les per '
      'rebre l’avís.';
  const denied =
      'Permet les notificacions al navegador o al dispositiu per rebre '
      'l’avís.';

  testWidgets('triar un avís demana permís i no diu res si es concedeix', (
    tester,
  ) async {
    await _open(tester, durationMinutes: 30);
    await _chooseTenMinutes(tester);

    expect(_permissionRequests, 1);
    expect(find.text(denied), findsNothing);
    expect(find.text(off), findsNothing);
    expect(find.text(noDuration), findsNothing);
  });

  testWidgets('si es denega el permís ho explica', (tester) async {
    await _open(tester, durationMinutes: 30, granted: false);
    await _chooseTenMinutes(tester);

    expect(find.text(denied), findsOneWidget);
  });

  testWidgets('amb les notificacions apagades a Preferències ho diu', (
    tester,
  ) async {
    await _open(tester, durationMinutes: 30, enabled: false);
    await _chooseTenMinutes(tester);

    expect(_permissionRequests, 0);
    expect(find.text(off), findsOneWidget);
  });

  testWidgets('d’arribada, amb avís i sense durada, avisa que no es pot', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text(noDuration), findsNothing);

    await _chooseTenMinutes(tester);
    expect(find.text(noDuration), findsOneWidget);

    await tester.tap(find.text('Sortir a les'));
    await tester.pumpAndSettle();
    expect(find.text(noDuration), findsNothing);
  });
}
