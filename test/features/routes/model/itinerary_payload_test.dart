import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

// Resposta d'OTP reduïda: un tram a peu i un d'autobús.
Map<String, dynamic> _otpItinerary({bool withTrip = true}) => {
  'legs': [
    {
      'mode': 'WALK',
      'startTime': 1795000000000,
      'endTime': 1795000240000,
      'from': {'name': 'Origen', 'lat': 41.3858, 'lon': 2.1654},
      'to': {
        'name': 'Plaça Catalunya',
        'lat': 41.3870,
        'lon': 2.1700,
        'stop': {'gtfsId': 'TMB:1.111'},
      },
      'distance': 300.0,
    },
    {
      'mode': 'BUS',
      'startTime': 1795000300000,
      'endTime': 1795000900000,
      'from': {
        'name': 'Plaça Catalunya',
        'lat': 41.3870,
        'lon': 2.1700,
        'stop': {'gtfsId': 'TMB:1.111'},
      },
      'to': {
        'name': 'Sagrada Família',
        'lat': 41.4036,
        'lon': 2.1744,
        'stop': {'gtfsId': 'TMB:1.222'},
      },
      'route': {'shortName': 'V15', 'color': 'E02B28'},
      if (withTrip) 'trip': {'gtfsId': 'TMB:trip-42'},
    },
    {
      'mode': 'BICYCLE',
      'startTime': 1795000900000,
      'endTime': 1795001200000,
      'from': {
        'name': 'Estació bicing',
        'lat': 41.4036,
        'lon': 2.1744,
        'vehicleRentalStation': {'stationId': 'bicing:77'},
      },
      'to': {'name': 'Destí', 'lat': 41.41, 'lon': 2.18},
    },
  ],
};

void main() {
  group('Itinerary.toFavouritePayload', () {
    test('porta els ids d’OTP, el mode i les hores en mil·lisegons', () {
      final itinerary = parseItinerary(_otpItinerary())!;

      final payload = itinerary.toFavouritePayload()!;
      final legs = payload['legs'] as List;

      expect(legs, hasLength(3));

      expect(legs[0], {
        'mode': 'WALK',
        'startTime': 1795000000000,
        'endTime': 1795000240000,
        'from': {'lat': 41.3858, 'lon': 2.1654},
        'to': {
          'lat': 41.3870,
          'lon': 2.1700,
          'stop': {'gtfsId': 'TMB:1.111'},
        },
      });

      final bus = legs[1] as Map;
      expect(bus['mode'], 'BUS');
      expect(bus['trip'], {'gtfsId': 'TMB:trip-42'});
      expect((bus['from'] as Map)['stop'], {'gtfsId': 'TMB:1.111'});
      expect((bus['to'] as Map)['stop'], {'gtfsId': 'TMB:1.222'});

      final bike = legs[2] as Map;
      expect(bike['mode'], 'BICYCLE');
      expect(bike.containsKey('trip'), isFalse);
      expect((bike['from'] as Map)['vehicleRentalStation'], {
        'stationId': 'bicing:77',
      });
    });

    test('és null si un tram de transport no té viatge', () {
      final itinerary = parseItinerary(_otpItinerary(withTrip: false))!;

      expect(itinerary.toFavouritePayload(), isNull);
    });

    test('és null si l’itinerari no ve de l’API', () {
      expect(
        sampleItinerary(DateTime(2026, 11, 18)).toFavouritePayload(),
        isNull,
      );
    });

    test('un itinerari de prova amb ids es pot desar', () {
      final payload = sampleItinerary(
        DateTime(2026, 11, 18),
        true,
      ).toFavouritePayload()!;

      expect(payload['legs'] as List, hasLength(5));
    });

    test('és null amb més de 20 trams', () {
      final leg = parseLeg(
        (_otpItinerary()['legs'] as List).first as Map<String, dynamic>,
      )!;
      final itinerary = Itinerary(legs: List.filled(21, leg));

      expect(itinerary.toFavouritePayload(), isNull);
    });
  });

  test('parseLeg llegeix els ids d’OTP', () {
    final leg = parseLeg(
      (_otpItinerary()['legs'] as List)[1] as Map<String, dynamic>,
    )!;

    expect(leg.mode, LegMode.bus);
    expect(leg.otp!.mode, 'BUS');
    expect(leg.otp!.fromStopId, 'TMB:1.111');
    expect(leg.otp!.toStopId, 'TMB:1.222');
    expect(leg.otp!.tripId, 'TMB:trip-42');
  });
}
