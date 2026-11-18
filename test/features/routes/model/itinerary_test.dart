import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

void main() {
  final itinerary = sampleItinerary(DateTime(2026, 11, 18));

  test('calcula la durada, els transbords i la distància a peu', () {
    expect(itinerary.duration, const Duration(minutes: 26));
    expect(itinerary.transfers, 1);
    expect(itinerary.walkDistanceMeters, 650);
    expect(itinerary.transitLegs.map((leg) => leg.line!.shortName), [
      'L3',
      'L5',
    ]);
  });

  test('el retard només es calcula amb temps real', () {
    final l3 = itinerary.transitLegs.first;
    final l5 = itinerary.transitLegs.last;

    expect(l3.isRealtime, isTrue);
    expect(l3.delayMinutes, 2);
    expect(l5.delayMinutes, isNull);
  });

  test('recull les incidències de tots els trams', () {
    expect(itinerary.alerts, hasLength(1));
  });

  test('LegMode llegeix els modes d’OTP', () {
    expect(LegMode.fromApi('WALK'), LegMode.walk);
    expect(LegMode.fromApi('SUBWAY'), LegMode.subway);
    expect(LegMode.fromApi('BUS'), LegMode.bus);
    expect(LegMode.fromApi('RAIL'), LegMode.rail);
    expect(LegMode.fromApi('TRAM'), LegMode.tram);
    expect(LegMode.fromApi(null), LegMode.walk);
    expect(LegMode.walk.isTransit, isFalse);
    expect(LegMode.subway.isTransit, isTrue);
  });
}
