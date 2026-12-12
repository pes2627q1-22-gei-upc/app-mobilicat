import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

Map<String, dynamic> _json() => {
  'favouriteRouteId': 'fav-1',
  'personalizedRouteId': 'pr-1',
  'name': 'Casa → Feina',
  'weekdays': ['monday', 'friday'],
  'targetTime': '08:00',
  'timePreference': 'ARRIVE_BY',
  'route': {
    'startTime': '08:00:00',
    'endTime': '08:27:00',
    'medianOffset': 90,
    'stretches': [
      {
        'sequence': 2,
        'mode': 'PUBLIC_TRANSPORT',
        'startTime': '08:05:00',
        'endTime': '08:25:00',
        'medianTime': 1200,
        'fiability': 0.85,
        'from': {
          'type': 'STOP',
          'id': 'stop-111',
          'name': 'Catalunya',
          'geom': {
            'type': 'Point',
            'coordinates': [2.17, 41.38],
          },
        },
        'to': {
          'type': 'STOP',
          'id': 'stop-222',
          'name': null,
          'geom': {
            'type': 'Point',
            'coordinates': [2.18, 41.4],
          },
        },
        'tripId': 'TMB:trip-42',
      },
      {
        'sequence': 1,
        'mode': 'WALK',
        'startTime': '08:00:00',
        'endTime': '08:05:00',
        'medianTime': 300,
        'fiability': 1,
        'from': {
          'type': 'LOCATION',
          'id': null,
          'name': null,
          'geom': {
            'type': 'Point',
            'coordinates': [2.16, 41.37],
          },
        },
        'to': {
          'type': 'STOP',
          'id': 'stop-111',
          'name': 'Catalunya',
          'geom': {
            'type': 'Point',
            'coordinates': [2.17, 41.38],
          },
        },
        'tripId': null,
      },
    ],
  },
};

void main() {
  test('FavouriteRoute.fromJson llegeix la ruta i els trams', () {
    final route = FavouriteRoute.fromJson(_json());

    expect(route.favouriteRouteId, 'fav-1');
    expect(route.personalizedRouteId, 'pr-1');
    expect(route.name, 'Casa → Feina');
    expect(route.weekdays, [Weekday.monday, Weekday.friday]);
    expect(route.targetTime, '08:00');
    expect(route.timePreference, TimePreference.arriveBy);

    expect(route.route.startTime, '08:00:00');
    expect(route.route.endTime, '08:27:00');
    expect(route.route.medianOffsetSeconds, 90);

    // Ordenats per `sequence`.
    final stretches = route.route.stretches;
    expect(stretches.map((s) => s.sequence), [1, 2]);
    expect(stretches[0].mode, TransportMode.walk);
    expect(stretches[0].tripId, isNull);
    expect(stretches[1].mode, TransportMode.publicTransport);
    expect(stretches[1].medianTimeSeconds, 1200);
    expect(stretches[1].fiability, 0.85);
    expect(stretches[1].tripId, 'TMB:trip-42');
    expect(stretches[0].from.type, PlaceType.location);
    expect(stretches[0].from.id, isNull);
    expect(stretches[1].from.type, PlaceType.stop);
    expect(stretches[1].from.id, 'stop-111');
    expect(stretches[1].from.name, 'Catalunya');
    expect(stretches[1].to.name, isNull);
    // GeoJSON és [lon, lat].
    expect(stretches[1].from.point!.latitude, 41.38);
    expect(stretches[1].from.point!.longitude, 2.17);
  });

  group('StretchLocation.fromJson', () {
    Map<String, dynamic> place(Object? type, String? id, String? name) => {
      'type': ?type,
      'id': id,
      'name': name,
      'geom': {
        'type': 'Point',
        'coordinates': [2.17, 41.38],
      },
    };

    test('llegeix una parada', () {
      final location = StretchLocation.fromJson(
        place('STOP', 'stop-1', 'Catalunya'),
      );
      expect(location.type, PlaceType.stop);
      expect(location.id, 'stop-1');
      expect(location.name, 'Catalunya');
      expect(location.point!.latitude, 41.38);
      expect(location.point!.longitude, 2.17);
    });

    test('llegeix una estació de bicicleta amb el seu nom', () {
      final location = StretchLocation.fromJson(
        place('STATION', 'station-1', 'Pl. Catalunya'),
      );
      expect(location.type, PlaceType.station);
      expect(location.id, 'station-1');
      expect(location.name, 'Pl. Catalunya');
    });

    test('llegeix un aparcament sense id', () {
      final location = StretchLocation.fromJson(place('PARKING', null, null));
      expect(location.type, PlaceType.parking);
      expect(location.id, isNull);
    });

    test('llegeix un punt del mapa sense id ni nom', () {
      final location = StretchLocation.fromJson(place('LOCATION', null, null));
      expect(location.type, PlaceType.location);
      expect(location.id, isNull);
      expect(location.name, isNull);
      expect(location.point, isNotNull);
    });

    test('un tipus desconegut o absent és un punt del mapa', () {
      expect(
        StretchLocation.fromJson(place('BOAT', null, null)).type,
        PlaceType.location,
      );
      expect(
        StretchLocation.fromJson(place(null, null, null)).type,
        PlaceType.location,
      );
    });
  });

  test('FavouriteRoute.local posa el tipus de cada extrem, sense ids', () {
    final route = FavouriteRoute.local(
      itinerary: sampleItinerary(DateTime(2026, 11, 22)),
      name: 'Feina',
      weekdays: const [Weekday.monday],
      targetTime: '09:00',
      timePreference: TimePreference.departAt,
    );

    final stretches = route.route.stretches;
    expect(stretches[0].mode, TransportMode.walk);
    expect(stretches[0].from.type, PlaceType.location);
    expect(stretches[1].mode, TransportMode.publicTransport);
    expect(stretches[1].from.type, PlaceType.stop);
    expect(stretches[1].to.type, PlaceType.stop);
    expect(stretches.expand((s) => [s.from.id, s.to.id]), everyElement(isNull));
  });

  test('els enums tenen les etiquetes en català', () {
    expect(Weekday.values.map((d) => d.label), [
      'Dl',
      'Dt',
      'Dc',
      'Dj',
      'Dv',
      'Ds',
      'Dg',
    ]);
    expect(TimePreference.departAt.label, 'Sortida a les');
    expect(TimePreference.arriveBy.label, 'Arribada a les');
    expect(TimePreference.departAt.apiValue, 'DEPART_AT');
  });
}
