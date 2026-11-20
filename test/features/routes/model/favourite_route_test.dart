import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:flutter_test/flutter_test.dart';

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
          'locationId': 'TMB:1.111',
          'name': 'Catalunya',
          'geom': {
            'type': 'Point',
            'coordinates': [2.17, 41.38],
          },
        },
        'to': {
          'locationId': 'TMB:1.222',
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
          'locationId': 'loc-0',
          'name': 'Casa',
          'geom': {
            'type': 'Point',
            'coordinates': [2.16, 41.37],
          },
        },
        'to': {
          'locationId': 'TMB:1.111',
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
    expect(stretches[1].from.name, 'Catalunya');
    expect(stretches[1].to.name, isNull);
    // GeoJSON és [lon, lat].
    expect(stretches[1].from.point!.latitude, 41.38);
    expect(stretches[1].from.point!.longitude, 2.17);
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
