import 'package:app_mobilicat/features/home/widgets/expected_delay_chip.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:app_mobilicat/features/routes/widgets/itinerary_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _stretch({required bool realtime}) => {
  'mode': 'PUBLIC_TRANSPORT',
  'transitMode': 'SUBWAY',
  'startTime': '2026-12-14T07:30:00Z',
  'scheduledStartTime': '2026-12-14T07:30:00Z',
  'endTime': '2026-12-14T07:40:00Z',
  'realtime': realtime,
  'lineShortName': 'L3',
  'expectedDelay': {'seconds': 130, 'sampleSize': 30, 'basis': 'TIME'},
  for (final place in ['from', 'to'])
    place: {
      'name': null,
      'point': {
        'type': 'Point',
        'coordinates': [2.17, 41.38],
      },
    },
};

/// Retard previst als trams de l'itinerari (US #33).
void main() {
  Future<void> pump(WidgetTester tester, {required bool realtime}) {
    final itinerary = Itinerary(
      legs: [parseStretch(_stretch(realtime: realtime))!],
      // També es conserva en posar nom als extrems
    ).withEndpointNames(origin: 'Casa', destination: 'Feina');
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ItineraryTimeline(itinerary: itinerary),
          ),
        ),
      ),
    );
  }

  testWidgets('surt al tram sense temps real', (tester) async {
    await pump(tester, realtime: false);
    expect(find.text('Retard previst: ~2 min'), findsOneWidget);
  });

  testWidgets('amb temps real, no', (tester) async {
    await pump(tester, realtime: true);
    expect(find.byType(ExpectedDelayChip), findsNothing);
  });
}
