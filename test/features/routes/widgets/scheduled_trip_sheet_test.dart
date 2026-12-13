import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/widgets/scheduled_trip_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../scheduled_trip_samples.dart';

const _origin = ScheduledTripPlace(name: 'Plaça Catalunya');
const _destination = ScheduledTripPlace(name: 'Campus Nord');

/// Obre el full des d'un botó i desa el que retorna.
class _Host {
  Object? result = 'pendent';
}

Future<_Host> _open(
  WidgetTester tester, {
  ScheduledTrip? initial,
  bool googleConnected = true,
  ValueChanged<ScheduledTrip>? onDelete,
  VoidCallback? onPickOrigin,
  Brightness brightness = Brightness.light,
}) async {
  final host = _Host();
  // Pantalla alta: el full no ha de fer scroll.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              host.result = await showModalBottomSheet<ScheduledTrip>(
                context: context,
                isScrollControlled: true,
                builder: (_) => ScheduledTripSheet(
                  today: sampleToday,
                  initial: initial,
                  origin: initial == null ? _origin : null,
                  destination: initial == null ? _destination : null,
                  suggestedName: 'Plaça Catalunya → Campus Nord',
                  favouriteRouteId: 'fr_9',
                  googleConnected: googleConnected,
                  onDelete: onDelete,
                  onPickOrigin: onPickOrigin,
                ),
              );
            },
            child: const Text('obre'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('obre'));
  await tester.pumpAndSettle();
  return host;
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Full per programar o editar un trajecte (US #269, #270).
void main() {
  testWidgets('un trajecte nou torna el que s’ha triat', (tester) async {
    final host = await _open(tester);
    expect(find.text('Programa un trajecte'), findsOneWidget);
    expect(find.text('Esborra'), findsNothing);
    expect(find.text('Plaça Catalunya'), findsOneWidget);
    expect(find.text('Campus Nord'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Feina');
    await _tapVisible(tester, find.text('Es repeteix'));
    await _tapVisible(tester, find.text('Dv'));
    await _tapVisible(tester, find.text('10 min'));
    await _tapVisible(tester, find.byType(Switch));
    await _tapVisible(tester, find.text('Desa'));

    final trip = host.result! as ScheduledTrip;
    expect(trip.isNew, isTrue);
    expect(trip.name, 'Feina');
    expect(trip.origin, _origin);
    expect(trip.destination, _destination);
    expect(trip.timeMode, ScheduledTripTimeMode.arriveBy);
    expect(trip.minuteOfDay, 9 * 60);
    expect(trip.startDate, sampleToday);
    expect(trip.recurrence, ScheduledTripRecurrence.weekly);
    expect(trip.weekdays, {
      Weekday.monday,
      Weekday.tuesday,
      Weekday.wednesday,
      Weekday.thursday,
    });
    expect(trip.alertMinutesBefore, 10);
    expect(trip.syncToGoogle, isTrue);
    expect(trip.favouriteRouteId, 'fr_9');
  });

  testWidgets('el nom és obligatori', (tester) async {
    final host = await _open(tester);
    await tester.enterText(find.byType(TextField), '  ');
    expect(find.text('Posa un nom al trajecte.'), findsNothing);
    await _tapVisible(tester, find.text('Desa'));
    expect(find.text('Posa un nom al trajecte.'), findsOneWidget);
    expect(host.result, 'pendent');

    await tester.enterText(find.byType(TextField), 'Feina');
    await tester.pump();
    expect(find.text('Posa un nom al trajecte.'), findsNothing);
    await _tapVisible(tester, find.text('Desa'));
    expect(host.result, isA<ScheduledTrip>());
  });

  testWidgets('repetir exigeix almenys un dia', (tester) async {
    final host = await _open(tester);
    await tester.enterText(find.byType(TextField), 'Feina');
    await _tapVisible(tester, find.text('Es repeteix'));
    for (final day in ['Dl', 'Dt', 'Dc', 'Dj', 'Dv']) {
      await _tapVisible(tester, find.text(day));
    }
    expect(find.text('Tria almenys un dia.'), findsNothing);
    await _tapVisible(tester, find.text('Desa'));
    expect(find.text('Tria almenys un dia.'), findsOneWidget);
    expect(host.result, 'pendent');

    await _tapVisible(tester, find.text('Ds'));
    expect(find.text('Tria almenys un dia.'), findsNothing);
    await _tapVisible(tester, find.text('Desa'));
    expect((host.result! as ScheduledTrip).weekdays, {Weekday.saturday});
  });

  testWidgets('els dies només surten en repetir-se', (tester) async {
    await _open(tester);
    expect(find.text('Dl'), findsNothing);
    expect(find.text('14/12/2026'), findsOneWidget);
    await _tapVisible(tester, find.text('Es repeteix'));
    expect(find.text('Dl'), findsOneWidget);
    expect(find.text('14/12/2026'), findsNothing);
    await _tapVisible(tester, find.text('Un sol cop'));
    expect(find.text('Dl'), findsNothing);
  });

  testWidgets('es pot triar entre arribar i sortir', (tester) async {
    final host = await _open(tester);
    await tester.enterText(find.byType(TextField), 'Metge');
    await _tapVisible(tester, find.text('Sortir a les'));
    await _tapVisible(tester, find.text('Desa'));
    final trip = host.result! as ScheduledTrip;
    expect(trip.timeMode, ScheduledTripTimeMode.departAt);
    expect(trip.recurrence, ScheduledTripRecurrence.once);
    expect(trip.weekdays, isEmpty);
    expect(trip.alertMinutesBefore, isNull);
    expect(trip.syncToGoogle, isFalse);
  });

  testWidgets('sense compte de Google no es pot sincronitzar', (tester) async {
    await _open(tester, googleConnected: false);
    expect(
      find.text('Connecta un compte de Google per sincronitzar-lo'),
      findsOneWidget,
    );
    await _tapVisible(tester, find.byType(Switch));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('en editar es veu el trajecte i es pot esborrar', (tester) async {
    ScheduledTrip? deleted;
    final feina = sampleScheduledTrips().first;
    final host = await _open(
      tester,
      initial: feina,
      onDelete: (t) => deleted = t,
    );
    expect(find.text('Edita el trajecte'), findsOneWidget);
    expect(find.text('Feina'), findsOneWidget);
    expect(find.text('Dl'), findsOneWidget);
    expect(find.text('Esborra'), findsOneWidget);

    // Cancel·lar la confirmació no esborra res.
    await _tapVisible(tester, find.text('Esborra'));
    expect(find.text('Vols esborrar aquest trajecte?'), findsOneWidget);
    await tester.tap(find.text('Cancel·la'));
    await tester.pumpAndSettle();
    expect(deleted, isNull);

    await _tapVisible(tester, find.text('Esborra'));
    await tester.tap(find.text('Esborra').last);
    await tester.pumpAndSettle();
    expect(deleted, feina);
    expect(host.result, isNull);
  });

  testWidgets('desar una edició manté l’id i canvia el que s’ha tocat', (
    tester,
  ) async {
    final feina = sampleScheduledTrips().first;
    final host = await _open(tester, initial: feina);
    await _tapVisible(tester, find.text('Sense avís'));
    await _tapVisible(tester, find.text('Desa'));
    final trip = host.result! as ScheduledTrip;
    expect(trip.id, feina.id);
    expect(trip.alertMinutesBefore, isNull);
    expect(trip.copyWith(alertMinutesBefore: () => 10), feina);
  });

  testWidgets('tocar l’origen avisa si es pot canviar', (tester) async {
    var picked = false;
    await _open(tester, onPickOrigin: () => picked = true);
    await tester.tap(find.text('Plaça Catalunya'));
    expect(picked, isTrue);
  });

  for (final brightness in Brightness.values) {
    testWidgets('es pinta en mode $brightness', (tester) async {
      await _open(tester, brightness: brightness);
      expect(tester.takeException(), isNull);
    });
  }
}
