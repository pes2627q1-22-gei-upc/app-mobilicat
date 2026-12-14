import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/view/scheduled_trips_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../scheduled_trip_samples.dart';

Widget _app({
  List<ScheduledTrip>? trips,
  Brightness brightness = Brightness.light,
  ValueChanged<DateTime>? onAdd,
  ValueChanged<ScheduledTrip>? onTapTrip,
  ValueChanged<bool>? onToggle,
  bool syncEnabled = false,
  String? account,
}) => MaterialApp(
  theme: ThemeData(brightness: brightness),
  home: ScheduledTripsScreen(
    trips: trips ?? sampleScheduledTrips(),
    today: sampleToday,
    onAdd: onAdd ?? (_) {},
    onTapTrip: onTapTrip ?? (_) {},
    onToggleGoogleSync: onToggle ?? (_) {},
    googleSyncEnabled: syncEnabled,
    googleAccount: account,
  ),
);

/// Pantalla alta: la pantalla fa scroll i els tests no han de perseguir-hi
/// els elements.
Future<void> _pump(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
}

Finder _day(String iso) => find.byKey(Key('day-$iso'));
Finder _dot(String iso) => find.byKey(Key('dot-$iso'));

/// Calendari de trajectes programats (US #269, #270).
void main() {
  testWidgets('el mes comença en dilluns i avui és el dia triat', (
    tester,
  ) async {
    await _pump(tester, _app());
    expect(find.text('Desembre 2026'), findsOneWidget);
    final headers = ['Dl', 'Dt', 'Dc', 'Dj', 'Dv', 'Ds', 'Dg'];
    final xs = [
      for (final h in headers) tester.getCenter(find.text(h).first).dx,
    ];
    expect(xs, orderedEquals([...xs]..sort()));
    // L'1 de desembre de 2026 és dimarts: cau a la segona columna.
    expect(
      tester.getCenter(_day('2026-12-01')).dx,
      closeTo(tester.getCenter(find.text('Dt').first).dx, 2),
    );
    expect(
      tester.getCenter(_day('2026-12-14')).dx,
      closeTo(tester.getCenter(find.text('Dl').first).dx, 2),
    );
    expect(find.text('Trajectes d’avui'), findsOneWidget);
  });

  testWidgets('avui té contorn i els dies amb trajectes, un punt', (
    tester,
  ) async {
    await _pump(tester, _app());
    final today = tester.widget<Container>(
      find.descendant(of: _day('2026-12-14'), matching: find.byType(Container)),
    );
    expect((today.decoration! as BoxDecoration).border, isNotNull);
    final other = tester.widget<Container>(
      find.descendant(of: _day('2026-12-15'), matching: find.byType(Container)),
    );
    expect((other.decoration! as BoxDecoration).border, isNull);

    // Feiners des de l'1; el Metge, només el 14.
    expect(_dot('2026-12-14'), findsOneWidget);
    expect(_dot('2026-12-15'), findsOneWidget);
    expect(_dot('2026-12-19'), findsNothing);
    expect(_dot('2026-12-20'), findsNothing);
    expect(_dot('2026-12-01'), findsOneWidget);
  });

  testWidgets('el dia triat llista els trajectes ordenats per hora', (
    tester,
  ) async {
    await _pump(tester, _app());
    // Dilluns 14: Metge (sortida 08:15) abans que Feina (arribada 09:00).
    expect(find.text('Sortida 08:15'), findsOneWidget);
    expect(find.text('Arribada 09:00'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Metge')).dy,
      lessThan(tester.getTopLeft(find.text('Feina')).dy),
    );
    expect(find.text('Sants Estació → Hospital Clínic'), findsOneWidget);
    expect(find.text('Feiners'), findsOneWidget);
    expect(find.text('Només aquest dia'), findsOneWidget);
    expect(find.text('Avís 10 min abans'), findsOneWidget);
    expect(find.byIcon(Icons.event_available_rounded), findsNWidgets(2));

    await tester.tap(_day('2026-12-15'));
    await tester.pump();
    expect(find.text('Trajectes del 15/12/2026'), findsOneWidget);
    expect(find.text('Feina'), findsOneWidget);
    expect(find.text('Metge'), findsNothing);
  });

  testWidgets('un dia sense trajectes mostra com programar-ne un', (
    tester,
  ) async {
    DateTime? added;
    await _pump(tester, _app(onAdd: (day) => added = day));
    await tester.tap(_day('2026-12-19'));
    await tester.pump();
    expect(find.text('Cap trajecte programat aquest dia'), findsOneWidget);
    // El botó flotant i el del dia buit.
    expect(find.text('Programa un trajecte'), findsNWidgets(2));
    await tester.tap(find.text('Programa un trajecte').last);
    expect(added, DateTime(2026, 12, 19));
    await tester.tap(find.byType(FloatingActionButton));
    expect(added, DateTime(2026, 12, 19));
  });

  testWidgets('tocar un trajecte l’obre', (tester) async {
    ScheduledTrip? tapped;
    await _pump(tester, _app(onTapTrip: (trip) => tapped = trip));
    await tester.tap(find.text('Metge'));
    expect(tapped?.id, 'st_2');
  });

  testWidgets('es pot canviar de mes', (tester) async {
    await _pump(tester, _app());
    await tester.tap(find.byTooltip('Mes següent'));
    await tester.pump();
    expect(find.text('Gener 2027'), findsOneWidget);
    // L'1 de gener de 2027 és divendres: la cinquena columna.
    expect(
      tester.getCenter(_day('2027-01-01')).dx,
      closeTo(tester.getCenter(find.text('Dv').first).dx, 2),
    );
    expect(_dot('2027-01-04'), findsOneWidget);
    await tester.tap(find.byTooltip('Mes anterior'));
    await tester.tap(find.byTooltip('Mes anterior'));
    await tester.pump();
    expect(find.text('Novembre 2026'), findsOneWidget);
    // La feina comença l'1 de desembre.
    expect(_dot('2026-11-30'), findsNothing);
  });

  testWidgets('l’interruptor de Google avisa i mostra el compte', (
    tester,
  ) async {
    bool? toggled;
    await _pump(tester, _app(onToggle: (value) => toggled = value));
    expect(
      find.text('No hi ha cap compte de Google connectat'),
      findsOneWidget,
    );
    await tester.tap(find.byType(Switch));
    expect(toggled, isTrue);

    await _pump(tester, _app(syncEnabled: true, account: 'a@b.cat'));
    expect(find.text('Connectat com a a@b.cat'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    // Google no n'ha dit el correu.
    await _pump(tester, _app(syncEnabled: true));
    expect(find.text('Connectat'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('es pinta en mode $brightness, amb i sense trajectes', (
      tester,
    ) async {
      await _pump(tester, _app(brightness: brightness));
      expect(tester.takeException(), isNull);
      await _pump(tester, _app(brightness: brightness, trips: const []));
      expect(find.text('Cap trajecte programat aquest dia'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
