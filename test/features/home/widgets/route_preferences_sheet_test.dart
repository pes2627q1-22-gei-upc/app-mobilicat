import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/route_planner_panel.dart';
import 'package:app_mobilicat/features/home/widgets/route_preferences_sheet.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Un botó que obre el full i guarda el que retorna.
class _Opener extends StatelessWidget {
  const _Opener({required this.initial, required this.onResult});

  final RoutePreferences initial;
  final ValueChanged<RoutePreferences?> onResult;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () async =>
              onResult(await showRoutePreferencesSheet(context, initial)),
          child: const Text('obrir'),
        ),
      ),
    );
  }
}

void main() {
  /// Obre el full amb [initial] i retorna una funció per llegir el resultat.
  Future<RoutePreferences? Function()> openSheet(
    WidgetTester tester, {
    RoutePreferences initial = RoutePreferences.defaults,
  }) async {
    // Prou alt perquè hi càpiga tot el full sense desplaçar-lo.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.4;
    addTearDown(tester.view.reset);

    RoutePreferences? result;
    await tester.pumpWidget(
      MaterialApp(
        home: _Opener(initial: initial, onResult: (value) => result = value),
      ),
    );
    await tester.tap(find.text('obrir'));
    await tester.pumpAndSettle();
    return () => result;
  }

  Future<void> apply(WidgetTester tester) async {
    await tester.tap(find.byKey(RoutePreferencesSheet.applyButtonKey));
    await tester.pumpAndSettle();
  }

  group('RoutePreferencesSheet', () {
    testWidgets('mostra les tres prioritats, els mitjans i l’accessibilitat', (
      tester,
    ) async {
      await openSheet(tester);

      expect(find.text('Preferències de ruta'), findsOneWidget);
      expect(find.text('Més ràpida'), findsOneWidget);
      expect(find.text('Menys transbords'), findsOneWidget);
      expect(find.text('Menys caminar'), findsOneWidget);
      for (final mode in RoutePreferences.transitModes) {
        expect(find.byKey(RoutePreferencesSheet.modeKey(mode)), findsOneWidget);
      }
      expect(
        find.text('Rutes adaptades per a cadira de rodes'),
        findsOneWidget,
      );
      // El backend encara no filtra les rutes accessibles: s'avisa.
      expect(
        find.text(
          'Aviat disponible: de moment encara no canvia els resultats.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('«Aplicar» retorna les preferències triades', (tester) async {
      final result = await openSheet(tester);

      await tester.tap(
        find.byKey(
          RoutePreferencesSheet.priorityKey(RoutePriority.fewestTransfers),
        ),
      );
      await tester.tap(find.byKey(RoutePreferencesSheet.modeKey(LegMode.bus)));
      await tester.tap(find.byKey(RoutePreferencesSheet.wheelchairSwitchKey));
      await tester.pump();
      await apply(tester);

      expect(
        result(),
        RoutePreferences(
          priority: RoutePriority.fewestTransfers,
          allowedModes: RoutePreferences.transitModes.difference({LegMode.bus}),
          wheelchairAccessible: true,
        ),
      );
    });

    testWidgets('tancar-lo sense aplicar no retorna res', (tester) async {
      final result = await openSheet(tester);

      await tester.tap(
        find.byKey(
          RoutePreferencesSheet.priorityKey(RoutePriority.lessWalking),
        ),
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.text('Preferències de ruta'), findsNothing);
      expect(result(), isNull);
    });

    testWidgets('«Restablir» torna a les preferències per defecte', (
      tester,
    ) async {
      final result = await openSheet(
        tester,
        initial: const RoutePreferences(
          priority: RoutePriority.lessWalking,
          allowedModes: {LegMode.subway},
          wheelchairAccessible: true,
        ),
      );

      await tester.tap(find.byKey(RoutePreferencesSheet.resetButtonKey));
      await tester.pump();
      await apply(tester);

      expect(result(), RoutePreferences.defaults);
    });

    testWidgets('«Restablir» està desactivat amb les per defecte', (
      tester,
    ) async {
      await openSheet(tester);

      final reset = tester.widget<TextButton>(
        find.byKey(RoutePreferencesSheet.resetButtonKey),
      );
      expect(reset.onPressed, isNull);
    });

    testWidgets('el darrer mitjà permès no es pot treure', (tester) async {
      final result = await openSheet(
        tester,
        initial: const RoutePreferences(allowedModes: {LegMode.subway}),
      );

      expect(
        find.text('Cal permetre almenys un mitjà de transport.'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(RoutePreferencesSheet.modeKey(LegMode.subway)),
      );
      await tester.pump();
      await apply(tester);

      expect(result()!.allowedModes, {LegMode.subway});
    });
  });

  group('RoutePreferencesSheet.summary', () {
    test('buit amb les per defecte', () {
      expect(RoutePreferencesSheet.summary(RoutePreferences.defaults), '');
    });

    test('resumeix la prioritat, els mitjans i l’accessibilitat', () {
      expect(
        RoutePreferencesSheet.summary(
          const RoutePreferences(
            priority: RoutePriority.fewestTransfers,
            allowedModes: {LegMode.bus, LegMode.subway},
            wheelchairAccessible: true,
          ),
        ),
        'Menys transbords · Metro, Autobús · Accessible',
      );
    });
  });

  group('botó de preferències del planificador', () {
    Widget panel({VoidCallback? onOpenPreferences, int active = 0}) {
      return MaterialApp(
        home: Scaffold(
          body: RoutePlannerPanel(
            origin: null,
            destination: null,
            editingField: null,
            onBack: () {},
            onSwap: () {},
            onStartEditing: (_) {},
            onQueryChanged: (_) {},
            onOpenPreferences: onOpenPreferences,
            activePreferences: active,
          ),
        ),
      );
    }

    testWidgets('sense onOpenPreferences no es mostra', (tester) async {
      await tester.pumpWidget(panel());

      expect(find.byKey(RoutePlannerPanel.preferencesButtonKey), findsNothing);
    });

    testWidgets('en tocar-lo obre les preferències', (tester) async {
      var opened = 0;
      await tester.pumpWidget(panel(onOpenPreferences: () => opened++));

      await tester.tap(find.byKey(RoutePlannerPanel.preferencesButtonKey));

      expect(opened, 1);
    });

    testWidgets('mostra quantes preferències hi ha actives', (tester) async {
      await tester.pumpWidget(panel(onOpenPreferences: () {}, active: 2));

      expect(
        find.descendant(
          of: find.byKey(RoutePlannerPanel.preferencesButtonKey),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
    });
  });

  group('resum a les opcions del trajecte', () {
    const options = [
      RouteOption(mode: TravelMode.walk, duration: Duration(minutes: 20)),
    ];

    testWidgets('amb les per defecte no es mostra', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RouteOptionsSheet(options: options, isLoading: false),
          ),
        ),
      );

      expect(find.byKey(RouteOptionsSheet.preferencesSummaryKey), findsNothing);
    });

    testWidgets('amb preferències es mostra i en tocar-lo s’editen', (
      tester,
    ) async {
      var edits = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RouteOptionsSheet(
              options: options,
              isLoading: false,
              preferences: const RoutePreferences(
                priority: RoutePriority.lessWalking,
              ),
              onEditPreferences: () => edits++,
            ),
          ),
        ),
      );

      expect(find.text('Menys caminar'), findsOneWidget);
      await tester.tap(find.byKey(RouteOptionsSheet.preferencesSummaryKey));
      expect(edits, 1);
    });
  });
}
