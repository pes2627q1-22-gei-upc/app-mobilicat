import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:app_mobilicat/features/routes/model/route_congestion.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/route_results_screen.dart';
import 'package:app_mobilicat/features/routes/widgets/route_congestion_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

Map<String, dynamic> _stretch(
  String from,
  String to, {
  Object? boarding,
  Object? alighting,
}) {
  Map<String, dynamic> place(String name) => {
    'name': name,
    'point': {
      'type': 'Point',
      'coordinates': [2.17, 41.38],
    },
  };
  return {
    'mode': 'PUBLIC_TRANSPORT',
    'transitMode': 'SUBWAY',
    'startTime': '2026-11-18T08:00:00Z',
    'endTime': '2026-11-18T08:10:00Z',
    'from': place(from),
    'to': place(to),
    'boardingCongestion': ?boarding,
    'alightingCongestion': ?alighting,
  };
}

Map<String, dynamic> _congestion(String level, int events) => {
  'level': level,
  'factor': 0.8,
  'eventsCount': events,
};

/// Avís d'aglomeració a les opcions d'itinerari (US #196, #302).
void main() {
  final legs = sampleItinerary(DateTime(2026, 11, 18)).legs;

  Itinerary parsed() => parseRoute({
    'congestionLevel': 'HIGH',
    'stretches': [
      _stretch(
        'Catalunya',
        'Diagonal',
        boarding: _congestion('LOW', 0),
        alighting: _congestion('MEDIUM', 1),
      ),
      _stretch(
        'Diagonal',
        'Collblanc',
        boarding: _congestion('MEDIUM', 1),
        alighting: _congestion('HIGH', 4),
      ),
    ],
  })!;

  test('es llegeix de GET /routes i es conserva en posar noms', () {
    final route = parsed().withEndpointNames(origin: 'A', destination: 'B');
    expect(route.congestionLevel, CongestionLevel.high);
    // Ni les parades tranquil·les ni el transbord repetit.
    expect(
      [for (final s in route.crowdedStops) (s.name, s.congestion.eventsCount)],
      [('Diagonal', 1), ('Collblanc', 4)],
    );
  });

  test('sense dades o amb dades desconegudes no hi ha avís', () {
    for (final level in [null, 'EXTREME', 3]) {
      final route = parseRoute({
        'congestionLevel': level,
        'stretches': [
          _stretch('A', 'B', boarding: {'level': level}, alighting: 'x'),
        ],
      })!;
      expect(route.congestionLevel, isNull);
      expect(route.crowdedStops, isEmpty);
    }
  });

  testWidgets('la llista avisa només a les opcions amb aglomeració', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RouteResultsScreen(
          itineraries: [
            for (final level in [...CongestionLevel.values, null])
              Itinerary(legs: legs, congestionLevel: level),
          ],
          originName: 'A',
          destinationName: 'B',
          userIncidents: const [],
        ),
      ),
    );
    expect(find.byType(ItineraryCard), findsNWidgets(4));
    expect(find.byType(CongestionChip), findsNWidgets(2));
    expect(find.text('Possible aglomeració'), findsOneWidget);
    expect(find.text('Aglomeració prevista'), findsOneWidget);
  });

  for (final level in [CongestionLevel.high, CongestionLevel.low, null]) {
    testWidgets('detall amb afluència ${level?.name}', (tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: RouteDetailScreen(
            itinerary: Itinerary(legs: parsed().legs, congestionLevel: level),
            onSave: () {},
            showMapTiles: false,
            userIncidents: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final matcher = level == CongestionLevel.high
          ? findsOneWidget
          : findsNothing;
      expect(find.text('Aglomeració prevista'), matcher);
      expect(find.text('Diagonal: 1 esdeveniment a prop'), matcher);
      expect(find.text('Collblanc: 4 esdeveniments a prop'), matcher);
    });
  }
}
