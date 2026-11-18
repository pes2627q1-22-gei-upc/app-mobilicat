import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/route_results_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

void main() {
  final itinerary = sampleItinerary(DateTime(2026, 11, 18));

  testWidgets('la llista mostra cada itinerari i obre el detall', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RouteResultsScreen(
          itineraries: [itinerary],
          originName: 'Carrer de Balmes, 12',
          destinationName: 'Sagrada Família',
        ),
      ),
    );

    expect(find.text('Carrer de Balmes, 12 → Sagrada Família'), findsOneWidget);
    expect(find.text('09:00 – 09:26'), findsOneWidget);
    expect(find.text('26 min'), findsOneWidget);
    expect(find.text('1 transbord · 650 m a peu'), findsOneWidget);
    expect(find.text('L3'), findsOneWidget);
    expect(find.text('L5'), findsOneWidget);

    await tester.tap(find.byType(ItineraryCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(RouteDetailScreen), findsOneWidget);
  });

  testWidgets('sense itineraris: «No s’ha trobat cap ruta»', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RouteResultsScreen(
          itineraries: [],
          originName: 'A',
          destinationName: 'B',
        ),
      ),
    );

    expect(find.text('No s’ha trobat cap ruta'), findsOneWidget);
  });

  testWidgets('al planificador, el transport públic obre els itineraris', (
    tester,
  ) async {
    RouteOption? tapped;
    final transit = RouteOption(
      mode: TravelMode.transit,
      duration: itinerary.duration,
      itineraries: [itinerary],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RouteOptionsSheet(
            options: [
              transit,
              const RouteOption(
                mode: TravelMode.walk,
                duration: Duration(minutes: 40),
                isEstimate: true,
              ),
            ],
            isLoading: false,
            onOptionTap: (option) => tapped = option,
          ),
        ),
      ),
    );

    expect(find.text('26 min'), findsOneWidget);
    expect(find.textContaining('1 itinerari'), findsOneWidget);

    await tester.tap(find.text('Transport públic'));
    expect(tapped, same(transit));

    // A peu no té itineraris: no es pot tocar.
    tapped = null;
    await tester.tap(find.text('A peu'));
    expect(tapped, isNull);
  });
}
