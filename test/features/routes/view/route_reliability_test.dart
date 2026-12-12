import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:app_mobilicat/features/routes/model/route_reliability.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/route_results_screen.dart';
import 'package:app_mobilicat/features/routes/widgets/route_reliability_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

const _reliability = RouteReliability(
  score: 77,
  level: ReliabilityLevel.medium,
  factors: [
    ReliabilityFactor(
      type: ReliabilityFactorType.transferMargin,
      value: 137,
      penalty: 10,
    ),
  ],
);

/// Fiabilitat a la llista d'itineraris i al detall (US #34).
void main() {
  final legs = sampleItinerary(DateTime(2026, 11, 18)).legs;
  final itinerary = Itinerary(legs: legs, reliability: _reliability);

  test('es llegeix de GET /routes i es conserva en posar noms', () {
    Map<String, dynamic> place(double lat) => {
      'name': null,
      'point': {
        'type': 'Point',
        'coordinates': [2.17, lat],
      },
    };
    final route = parseRoute({
      'reliability': {'score': 40, 'level': 'LOW', 'factors': <Object>[]},
      'stretches': [
        {
          'mode': 'PUBLIC_TRANSPORT',
          'transitMode': 'SUBWAY',
          'startTime': '2026-11-18T08:00:00Z',
          'endTime': '2026-11-18T08:10:00Z',
          'from': place(41.38),
          'to': place(41.39),
        },
      ],
    })!;
    expect(route.reliability?.level, ReliabilityLevel.low);
    final named = route.withEndpointNames(origin: 'A', destination: 'B');
    expect(named.reliability, same(route.reliability));
  });

  testWidgets('la llista mostra el nivell de cada opció', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RouteResultsScreen(
          itineraries: [
            itinerary,
            // Sense fiabilitat (p. ex. tot a peu) no hi ha etiqueta.
            Itinerary(legs: [legs.first]),
          ],
          originName: 'A',
          destinationName: 'B',
          userIncidents: const [],
        ),
      ),
    );
    expect(find.byType(ItineraryCard), findsNWidgets(2));
    expect(find.text('Fiabilitat mitjana'), findsOneWidget);
  });

  for (final (shown, reliability) in [(true, _reliability), (false, null)]) {
    testWidgets('el detall ${shown ? '' : 'no '}la mostra', (tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: RouteDetailScreen(
            itinerary: Itinerary(legs: legs, reliability: reliability),
            onSave: () {},
            showMapTiles: false,
            userIncidents: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(ReliabilityCard),
        shown ? findsOneWidget : findsNothing,
      );
      if (!shown) return;
      await tester.tap(find.text('77/100'));
      await tester.pumpAndSettle();
      expect(find.text('2 min de marge per fer transbord'), findsOneWidget);
      expect(find.text('−10'), findsOneWidget);
    });
  }
}
