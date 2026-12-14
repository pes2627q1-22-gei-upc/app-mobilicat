import 'package:app_mobilicat/features/home/widgets/recommendation_card.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/widgets/scheduled_trip_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../widgets/recommendation_samples.dart';
import 'recommendation_map_harness.dart';

/// «Programa'l» i «Ara no» de les recomanacions (US #30, #336).
void main() {
  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(RecommendationCard.scheduleKey));
    await tester.pumpAndSettle();
  }

  testWidgets('«Programa’l» obre el full prellenat', (tester) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester);
    await openSheet(tester);

    expect(find.byType(ScheduledTripSheet), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Campus Nord'), findsOneWidget);
    expect(find.text('Casa'), findsWidgets);
    final sheet = find.byType(ScheduledTripSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('08:30')),
      findsOneWidget,
    );
    final modes = tester.widget<SegmentedButton<ScheduledTripTimeMode>>(
      find.byType(SegmentedButton<ScheduledTripTimeMode>),
    );
    expect(modes.selected, {ScheduledTripTimeMode.departAt});
    final recurrence = tester.widget<SegmentedButton<ScheduledTripRecurrence>>(
      find.byType(SegmentedButton<ScheduledTripRecurrence>),
    );
    expect(recurrence.selected, {ScheduledTripRecurrence.weekly});
    final selected = {
      for (final chip in tester.widgetList<FilterChip>(find.byType(FilterChip)))
        if (chip.selected) (chip.label as Text).data,
    };
    expect(selected, {'Dl', 'Dt', 'Dc', 'Dj', 'Dv'});

    await harness.close(tester);
  });

  testWidgets('si l’hora és d’arribada, el full també', (tester) async {
    final harness = await RecommendationMapHarness.create(
      tester,
      result: [sampleRecommendation(timePreference: TimePreference.arriveBy)],
    );
    await harness.pumpMap(tester);
    await openSheet(tester);

    final modes = tester.widget<SegmentedButton<ScheduledTripTimeMode>>(
      find.byType(SegmentedButton<ScheduledTripTimeMode>),
    );
    expect(modes.selected, {ScheduledTripTimeMode.arriveBy});

    await harness.close(tester);
  });

  testWidgets('desar-lo programa el trajecte i amaga la recomanació', (
    tester,
  ) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester);
    await openSheet(tester);

    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();

    final trip = harness.trips.trips.single;
    expect(trip.name, 'Campus Nord');
    expect(trip.origin.name, 'Casa');
    expect(trip.destination.name, 'Campus Nord');
    expect(trip.destination.point, isNotNull);
    expect(trip.timeMode, ScheduledTripTimeMode.departAt);
    expect(trip.minuteOfDay, 8 * 60 + 30);
    expect(trip.recurrence, ScheduledTripRecurrence.weekly);
    expect(trip.weekdays, {
      Weekday.monday,
      Weekday.tuesday,
      Weekday.wednesday,
      Weekday.thursday,
      Weekday.friday,
    });
    expect(harness.tripsApi.data['u1'], hasLength(1));
    expect(find.text('Trajecte programat'), findsOneWidget);
    expect(find.byType(RecommendationCard), findsNothing);
    expect(harness.dismissals.data['u1'], ['rec_42']);

    await harness.close(tester);
  });

  testWidgets('si es tanca el full sense desar, la recomanació es queda', (
    tester,
  ) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester);
    await openSheet(tester);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(harness.trips.trips, isEmpty);
    expect(find.byType(RecommendationCard), findsOneWidget);
    expect(harness.dismissals.data, isEmpty);

    await harness.close(tester);
  });

  testWidgets('«Ara no» l’amaga i ho recorda', (tester) async {
    final harness = await RecommendationMapHarness.create(tester);
    await harness.pumpMap(tester);

    await tester.tap(find.byKey(RecommendationCard.dismissKey));
    await tester.pump();
    await tester.pump();

    expect(find.byType(RecommendationCard), findsNothing);
    expect(harness.dismissals.data['u1'], ['rec_42']);
    expect(harness.trips.trips, isEmpty);

    // Es manté en tornar a carregar: el backend la torna a donar.
    await harness.controller.refresh();
    await tester.pump();
    expect(find.byType(RecommendationCard), findsNothing);

    await harness.close(tester);
  });
}
