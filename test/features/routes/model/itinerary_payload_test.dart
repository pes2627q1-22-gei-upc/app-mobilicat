import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

final DateTime _day = DateTime(2026, 11, 18);

/// L'itinerari d'exemple amb la línia i les parades de cada tram de metro,
/// com les dona `GET /routes`.
Itinerary _withIds(Itinerary itinerary) {
  var index = 0;
  return Itinerary(
    legs: [
      for (final leg in itinerary.legs)
        if (leg.mode.isTransit)
          leg.withTransitIds(
            TransitIds(
              routeId: 'line-${index++}',
              fromStopId: 'stop-${leg.from.name}',
              toStopId: 'stop-${leg.to.name}',
            ),
          )
        else
          leg,
    ],
  );
}

void main() {
  group('Itinerary.toFavouritePayload', () {
    test('porta el mitjà, les hores i els ids de la base de dades', () {
      final itinerary = _withIds(sampleItinerary(_day));

      final payload = itinerary.toFavouritePayload()!;
      final legs = payload['legs'] as List;

      expect(legs, hasLength(itinerary.legs.length));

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
      expect(walk.containsKey('routeId'), isFalse);

      final metroLeg = itinerary.legs[1];
      final metro = legs[1] as Map;
      expect(metro['mode'], 'PUBLIC_TRANSPORT');
      expect(metro['routeId'], 'line-0');
      expect(metro['from'], {
        'lat': metroLeg.from.point.latitude,
        'lon': metroLeg.from.point.longitude,
        'stopId': 'stop-${metroLeg.from.name}',
      });
      expect((metro['to'] as Map)['stopId'], 'stop-${metroLeg.to.name}');
      // El viatge d'aquell dia no es desa
      expect(metro.containsKey('trip'), isFalse);
    });

    test('porta l’estació de les bicis compartides', () {
      final leg = sampleItinerary(_day).legs.first;
      final bike = ItineraryLeg(
        mode: LegMode.bikeShare,
        from: ItineraryPlace(
          name: 'Bicing',
          point: leg.from.point,
          stationId: 'station-1',
        ),
        to: leg.to,
        startTime: leg.startTime,
        endTime: leg.endTime,
      );

      final payload = Itinerary(legs: [bike]).toFavouritePayload()!;
      final sent = (payload['legs'] as List).single as Map;

      expect(sent['mode'], 'BIKE_SHARE');
      expect((sent['from'] as Map)['stationId'], 'station-1');
    });

    test('és null si un tram de transport no té línia ni parades', () {
      expect(sampleItinerary(_day).toFavouritePayload(), isNull);
    });

    test('es pot construir després de posar nom a l’origen i el destí', () {
      final named = _withIds(sampleItinerary(_day))
          .withEndpointNames(origin: 'La meva ubicació', destination: 'Destí');

      expect(named.toFavouritePayload(), isNotNull);
    });

    test('és null amb més de 20 trams', () {
      final leg = sampleItinerary(_day).legs.first;
      final itinerary = Itinerary(legs: List.filled(21, leg));

      expect(itinerary.toFavouritePayload(), isNull);
    });
  });
}
