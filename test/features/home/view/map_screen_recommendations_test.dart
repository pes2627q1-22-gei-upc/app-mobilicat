import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/widgets/departure_advice_card.dart';
import 'package:app_mobilicat/features/home/widgets/recommendation_card.dart';
import 'package:app_mobilicat/features/home/widgets/route_planner_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recommendation_map_harness.dart';

/// Recomanacions a la pantalla principal (US #30, #335).
void main() {
  testWidgets('la targeta surt amb una recomanació', (tester) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester);

    expect(find.byType(RecommendationCard), findsOneWidget);
    expect(find.text('Cap a la feina?'), findsOneWidget);
    expect(find.text('Surt en 10 min'), findsOneWidget);
    expect(harness.api.calls, 1);

    await harness.close(tester);
  });

  testWidgets('sense recomanacions no hi ha targeta', (tester) async {
    final harness = await RecommendationMapHarness.create(tester, result: []);
    await harness.pumpMap(tester);

    expect(find.byType(RecommendationCard), findsNothing);

    await harness.close(tester);
  });

  testWidgets('amb l’opció desactivada s’amaga, i en reactivar-la torna', (
    tester,
  ) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester);
    expect(find.byType(RecommendationCard), findsOneWidget);

    harness.settings.setRecommendations(enabled: false);
    await tester.pump();
    expect(find.byType(RecommendationCard), findsNothing);

    harness.settings.setRecommendations(enabled: true);
    await tester.pump();
    await tester.pump();
    expect(find.byType(RecommendationCard), findsOneWidget);

    await harness.close(tester);
  });

  testWidgets('amb l’opció desactivada de bon principi, ni es demana', (
    tester,
  ) async {
    final harness = await RecommendationMapHarness.create(tester);
    harness.settings.setRecommendations(enabled: false);
    await harness.pumpMap(tester);

    expect(find.byType(RecommendationCard), findsNothing);
    expect(harness.api.calls, 0);

    await harness.close(tester);
  });

  testWidgets('cedeix el lloc a «Surt en X min» i hi torna en tancar-la', (
    tester,
  ) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester);
    expect(find.byType(RecommendationCard), findsOneWidget);

    // Amb ubicació i un lloc freqüent, surt la targeta de sortida i la
    // recomanació se'n va (no s'apilen).
    await harness.locateUser(tester);
    expect(find.byType(DepartureAdviceCard), findsOneWidget);
    expect(find.byType(RecommendationCard), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(DepartureAdviceCard),
        matching: find.byTooltip('Tancar'),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(DepartureAdviceCard), findsNothing);
    expect(find.byType(RecommendationCard), findsOneWidget);

    await harness.close(tester);
  });

  testWidgets('tocar la targeta obre el planificador amb la ruta', (
    tester,
  ) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester);

    await tester.tap(find.byKey(const Key('recommendation_open')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final panel = tester.widget<RoutePlannerPanel>(
      find.byType(RoutePlannerPanel),
    );
    expect(panel.origin!.label, 'Casa');
    expect(panel.destination!.label, 'Campus Nord');
    expect(panel.origin!.kind, PlaceKind.address);
    // El planificador ocupa la pantalla: la targeta ja no hi és.
    expect(find.byType(RecommendationCard), findsNothing);

    await harness.close(tester);
  });

  testWidgets('el mapa amagat no demana, i en tornar-hi sí', (tester) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester, visible: false);
    expect(harness.api.calls, 0);

    await tester.pumpWidget(MaterialApp(home: harness.mapWidget()));
    await tester.pump();
    await tester.pump();
    expect(harness.api.calls, 1);

    await harness.close(tester);
  });
}
