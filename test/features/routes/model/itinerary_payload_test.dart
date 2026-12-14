import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

final DateTime _day = DateTime(2026, 11, 18);

/// El mateix tram amb uns altres identificadors d'OTP.
ItineraryLeg _withOtp(ItineraryLeg leg, OtpLegRef? otp) => ItineraryLeg(
  mode: leg.mode,
  from: leg.from,
  to: leg.to,
  startTime: leg.startTime,
  endTime: leg.endTime,
  otp: otp,
  line: leg.line,
);

void main() {
  group('Itinerary.toFavouritePayload', () {
    test('porta els ids d’OTP, el mode i les hores en mil·lisegons', () {
      final itinerary = sampleItinerary(_day, true);

      final payload = itinerary.toFavouritePayload()!;
      final legs = payload['legs'] as List;

      expect(legs, hasLength(5));

      final walk = legs.first as Map;
      expect(walk['mode'], 'WALK');
      expect(
        walk['startTime'],
        itinerary.legs.first.startTime.millisecondsSinceEpoch,
      );
      expect(walk['from'], {
        'lat': itinerary.origin.point.latitude,
        'lon': itinerary.origin.point.longitude,
      });
      expect(walk.containsKey('trip'), isFalse);

      final metro = legs[1] as Map;
      expect(metro['mode'], 'SUBWAY');
      expect(metro['trip'], {'gtfsId': 'TMB:trip-l3'});
      expect((metro['from'] as Map)['stop'], {'gtfsId': 'TMB:1.111'});
      expect((metro['to'] as Map)['stop'], {'gtfsId': 'TMB:1.112'});
    });

    test('és null si un tram de transport no té viatge', () {
      final itinerary = sampleItinerary(_day, true);
      final legs = [
        for (final leg in itinerary.legs)
          if (leg.mode.isTransit)
            _withOtp(leg, OtpLegRef(mode: leg.otp!.mode))
          else
            leg,
      ];

      expect(Itinerary(legs: legs).toFavouritePayload(), isNull);
    });

    test('és null si l’itinerari no porta ids d’OTP', () {
      expect(sampleItinerary(_day).toFavouritePayload(), isNull);
    });

    test('es pot construir després de posar nom a l’origen i el destí', () {
      // La pantalla de detall desa l'itinerari amb els noms del planificador:
      // el primer i l'últim tram han de conservar els ids d'OTP.
      final named = sampleItinerary(
        _day,
        true,
      ).withEndpointNames(origin: 'La meva ubicació', destination: 'Destí');

      expect(named.legs.first.otp, isNotNull);
      expect(named.legs.last.otp, isNotNull);
      expect(named.toFavouritePayload(), isNotNull);
    });

    test('és null amb més de 20 trams', () {
      final leg = sampleItinerary(_day, true).legs.first;
      final itinerary = Itinerary(legs: List.filled(21, leg));

      expect(itinerary.toFavouritePayload(), isNull);
    });
  });
}
