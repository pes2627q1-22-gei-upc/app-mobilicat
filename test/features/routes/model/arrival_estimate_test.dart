import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

/// «Arribaré a temps?» (US #29).
void main() {
  const json = {
    'level': 'AT_RISK',
    'estimatedArrival': '2026-11-22T12:20:00Z',
    'marginSeconds': 600,
    'transferRisk': 'TIGHT',
  };

  test('es llegeix de la resposta del backend', () {
    final estimate = ArrivalEstimate.tryParse(json)!;
    expect(estimate.level, ArrivalLevel.atRisk);
    expect(estimate.transferRisk, TransferRisk.tight);
    expect(estimate.margin, const Duration(minutes: 10));
    expect(
      estimate.estimatedArrival,
      DateTime.utc(2026, 11, 22, 12, 20).toLocal(),
    );
    expect(estimate.target, DateTime.utc(2026, 11, 22, 12, 30).toLocal());
    expect(estimate.estimatedArrival.isUtc, isFalse);
  });

  test('sense dades o amb un nivell desconegut no hi és', () {
    for (final value in [
      null,
      'ON_TIME',
      {...json, 'level': 'MAYBE'},
      {...json, 'estimatedArrival': 'aviat'},
      {...json, 'marginSeconds': null},
    ]) {
      expect(ArrivalEstimate.tryParse(value), isNull, reason: '$value');
    }
    // El risc és un detall: si no s'entén, la resta es mostra igualment.
    expect(
      ArrivalEstimate.tryParse({...json, 'transferRisk': '?'})?.transferRisk,
      TransferRisk.none,
    );
  });

  for (final (seconds, level) in [
    (300, ArrivalLevel.onTime),
    (299, ArrivalLevel.atRisk),
    (0, ArrivalLevel.atRisk),
    (-1, ArrivalLevel.late),
  ]) {
    test('una estimació local amb $seconds s de marge: ${level.name}', () {
      final arrival = DateTime(2026, 11, 22, 9);
      final estimate = ArrivalEstimate.direct(
        arrival: arrival,
        target: arrival.add(Duration(seconds: seconds)),
      );
      expect(estimate.level, level);
      expect(estimate.margin.inSeconds, seconds);
      expect(estimate.transferRisk, TransferRisk.none);
    });
  }

  test('es conserva en posar nom a l’origen i al destí', () {
    final itinerary = Itinerary(
      legs: sampleItinerary(DateTime(2026, 11, 22)).legs,
      arrivalEstimate: ArrivalEstimate.tryParse(json),
    );
    expect(
      itinerary
          .withEndpointNames(origin: 'A', destination: 'B')
          .arrivalEstimate,
      same(itinerary.arrivalEstimate),
    );
  });
}
