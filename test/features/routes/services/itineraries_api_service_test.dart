import 'dart:convert';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/route_options_service.dart';
import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const _catalunya = LatLng(41.3870, 2.1700);
const _sagradaFamilia = LatLng(41.4036, 2.1744);

Map<String, dynamic> _point(double lat, double lon) => {
  'type': 'Point',
  'coordinates': [lon, lat],
};

Map<String, dynamic> _place(String? name, double lat, double lon) => {
  'name': name,
  'point': _point(lat, lon),
  'stopId': null,
  'stationId': null,
};

Map<String, dynamic> _line(List<List<double>> latLons) => {
  'type': 'LineString',
  'coordinates': [
    for (final [lat, lon] in latLons) [lon, lat],
  ],
};

/// Ruta de `GET /routes` com les que retorna el backend: a peu, L3 en temps
/// real amb 2 min de retard i una incidència, i a peu fins al destí.
Map<String, dynamic> _route({
  String start = '2026-11-22T12:00:00Z',
  String end = '2026-11-22T12:20:00Z',
}) => {
  'startTime': start,
  'endTime': end,
  'durationSeconds': 1200,
  'distanceMeters': 3100,
  'walkDistanceMeters': 600,
  'transfers': 0,
  'stretches': [
    {
      'sequence': 0,
      'mode': 'WALK',
      'startTime': start,
      'endTime': '2026-11-22T12:04:00Z',
      'durationSeconds': 240,
      'distanceMeters': 300,
      'from': _place(null, 41.3870, 2.1700),
      'to': _place('Catalunya', 41.3864, 2.1686),
      'geometry': _line([
        [41.3870, 2.1700],
        [41.3864, 2.1686],
      ]),
    },
    {
      'sequence': 1,
      'mode': 'PUBLIC_TRANSPORT',
      'transitMode': 'SUBWAY',
      'startTime': '2026-11-22T12:06:00Z',
      'endTime': '2026-11-22T12:15:00Z',
      'scheduledStartTime': '2026-11-22T12:04:00Z',
      'scheduledEndTime': '2026-11-22T12:13:00Z',
      'realtime': true,
      'durationSeconds': 540,
      'distanceMeters': 2500,
      'from': _place('Catalunya', 41.3864, 2.1686),
      'to': _place('Diagonal', 41.3960, 2.1613),
      'geometry': _line([
        [41.3864, 2.1686],
        [41.3916, 2.1650],
        [41.3960, 2.1613],
      ]),
      'agencyId': null,
      'agencyName': 'TMB',
      'routeId': null,
      'lineShortName': 'L3',
      'lineLongName': 'Zona Universitària - Trinitat Nova',
      'color': '#1EB53A',
      'textColor': '#FFFFFF',
      'headsign': 'Trinitat Nova',
      'tripId': null,
      'journeyId': null,
      'fromStopSequence': 10,
      'toStopSequence': 12,
      'numStops': 2,
      'intermediateStops': [
        {
          'stopId': 's1',
          'name': 'Passeig de Gràcia',
          'point': _point(41.3916, 2.1650),
          'stopSequence': 11,
        },
      ],
      'alerts': [
        {
          'id': 'tmb:ASC-1',
          'effect': 'ACCESSIBILITY_ISSUE',
          'cause': 'TECHNICAL_PROBLEM',
          'severity': 'WARNING',
          'header': 'Ascensor fora de servei a Diagonal',
          'description': 'Fes servir l’accés de Rambla de Catalunya.',
          'language': 'ca',
          'url': null,
          'activeFrom': null,
          'activeUntil': null,
          'routeIds': <String>[],
          'stopIds': <String>[],
        },
      ],
    },
    {
      'sequence': 2,
      'mode': 'WALK',
      'startTime': '2026-11-22T12:15:00Z',
      'endTime': end,
      'durationSeconds': 300,
      'distanceMeters': 300,
      'from': _place('Diagonal', 41.3960, 2.1613),
      'to': _place(null, 41.4036, 2.1744),
      'geometry': _line([
        [41.3960, 2.1613],
        [41.4036, 2.1744],
      ]),
    },
  ],
};

/// Resposta JSON en UTF-8, com les del backend.
http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

ItinerariesApiService _service(MockClientHandler handler) =>
    ItinerariesApiService(client: MockClient(handler));

void main() {
  group('ItinerariesApiService', () {
    test('crida GET /routes amb origen, destí, modes i hora', () async {
      late Uri requested;
      final service = _service((request) async {
        requested = request.url;
        return _json({'routes': <Object>[]});
      });

      await service.fetchItineraries(
        origin: _catalunya,
        destination: _sagradaFamilia,
        at: DateTime.utc(2026, 11, 22, 8, 5),
      );

      expect(requested.path, '/routes');
      expect(requested.queryParameters, {
        'from': '41.387,2.17',
        'to': '41.4036,2.1744',
        // La bici compartida va activada per defecte.
        'modes': 'WALK,PUBLIC_TRANSPORT,BIKE_SHARE',
        'timePreference': 'DEPART_AT',
        'limit': '5',
        'time': '2026-11-22T08:05:00.000Z',
      });
    });

    test(
      'amb modes propis només envia l’accessibilitat i el temps límit',
      () async {
        late Uri requested;
        final service = _service((request) async {
          requested = request.url;
          return _json({'routes': <Object>[]});
        });

        await service.fetchItineraries(
          origin: _catalunya,
          destination: _sagradaFamilia,
          modes: 'BIKE',
          preferences: const RoutePreferences(
            priority: RoutePriority.lessWalking,
            allowedModes: {LegMode.subway},
            wheelchairAccessible: true,
          ),
        );

        expect(requested.queryParameters['modes'], 'BIKE');
        expect(requested.queryParameters['wheelchair'], 'true');
        expect(requested.queryParameters.containsKey('transitModes'), isFalse);
        expect(
          requested.queryParameters.containsKey('routingPreference'),
          isFalse,
        );

        // El temps límit propi talla una resposta lenta.
        final slow = _service((request) async {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          return _json({'routes': <Object>[]});
        });
        await expectLater(
          slow.fetchItineraries(
            origin: _catalunya,
            destination: _sagradaFamilia,
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(
            isA<ItinerariesException>().having(
              (e) => e.kind,
              'kind',
              ItinerariesErrorKind.connection,
            ),
          ),
        );
      },
    );

    test('envia les preferències de ruta (US #24)', () async {
      late Uri requested;
      final service = _service((request) async {
        requested = request.url;
        return _json({'routes': <Object>[]});
      });

      await service.fetchItineraries(
        origin: _catalunya,
        destination: _sagradaFamilia,
        preferences: const RoutePreferences(
          priority: RoutePriority.lessWalking,
          allowedModes: {LegMode.subway, LegMode.tram},
          wheelchairAccessible: true,
        ),
      );

      expect(requested.queryParameters['routingPreference'], 'LESS_WALKING');
      expect(requested.queryParameters['transitModes'], 'SUBWAY,TRAM');
      expect(requested.queryParameters['wheelchair'], 'true');
      // Els paràmetres de sempre no canvien.
      expect(
        requested.queryParameters['modes'],
        'WALK,PUBLIC_TRANSPORT,BIKE_SHARE',
      );
    });

    test('arriveBy demana ARRIVE_BY; sense hora no envia time', () async {
      late Uri requested;
      final service = _service((request) async {
        requested = request.url;
        return _json({'routes': <Object>[]});
      });

      await service.fetchItineraries(
        origin: _catalunya,
        destination: _sagradaFamilia,
        arriveBy: true,
      );

      expect(requested.queryParameters['timePreference'], 'ARRIVE_BY');
      expect(requested.queryParameters.containsKey('time'), isFalse);
    });

    test('llegeix les rutes i els seus trams', () async {
      final service = _service(
        (_) async => _json({
          'routes': [_route()],
        }),
      );

      final itineraries = await service.fetchItineraries(
        origin: _catalunya,
        destination: _sagradaFamilia,
      );

      final itinerary = itineraries.single;
      expect(itinerary.duration, const Duration(minutes: 20));
      expect(itinerary.transfers, 0);
      expect(itinerary.walkDistanceMeters, 600);
      expect(itinerary.legs.map((leg) => leg.mode), [
        LegMode.walk,
        LegMode.subway,
        LegMode.walk,
      ]);

      final metro = itinerary.legs[1];
      expect(metro.from.name, 'Catalunya');
      expect(metro.to.name, 'Diagonal');
      expect(metro.line!.shortName, 'L3');
      expect(metro.line!.color, const Color(0xFF1EB53A));
      expect(metro.line!.textColor, const Color(0xFFFFFFFF));
      expect(metro.line!.headsign, 'Trinitat Nova');
      expect(metro.isRealtime, isTrue);
      expect(metro.delayMinutes, 2);
      expect(metro.points, hasLength(3));
      expect(metro.points.first, const LatLng(41.3864, 2.1686));
      expect(metro.intermediateStops.single.name, 'Passeig de Gràcia');
      expect(metro.alerts.single.title, 'Ascensor fora de servei a Diagonal');
      expect(
        metro.alerts.single.description,
        'Fes servir l’accés de Rambla de Catalunya.',
      );

      // Els trams a peu no tenen línia ni temps real.
      expect(itinerary.legs.first.line, isNull);
      expect(itinerary.legs.first.isRealtime, isFalse);
    });

    test('sense cap ruta retorna una llista buida', () async {
      final service = _service((_) async => _json({'routes': <Object>[]}));

      expect(
        await service.fetchItineraries(
          origin: _catalunya,
          destination: _sagradaFamilia,
        ),
        isEmpty,
      );
    });

    const errors = {
      404: ItinerariesErrorKind.notAvailable,
      501: ItinerariesErrorKind.notAvailable,
      400: ItinerariesErrorKind.invalidRequest,
      503: ItinerariesErrorKind.serviceUnavailable,
      500: ItinerariesErrorKind.serviceUnavailable,
    };
    for (final MapEntry(key: status, value: kind) in errors.entries) {
      test('HTTP $status es tradueix a $kind', () async {
        final service = _service((_) async => http.Response('', status));

        await expectLater(
          service.fetchItineraries(
            origin: _catalunya,
            destination: _sagradaFamilia,
          ),
          throwsA(
            isA<ItinerariesException>().having((e) => e.kind, 'kind', kind),
          ),
        );
      });
    }

    test('sense connexió és un error de connexió', () async {
      final service = _service(
        (_) async => throw http.ClientException('offline'),
      );

      await expectLater(
        service.fetchItineraries(
          origin: _catalunya,
          destination: _sagradaFamilia,
        ),
        throwsA(
          isA<ItinerariesException>().having(
            (e) => e.kind,
            'kind',
            ItinerariesErrorKind.connection,
          ),
        ),
      );
    });
  });

  group('Lectura de GET /routes', () {
    test('l’origen i el destí sense nom prenen els del planificador', () {
      final itinerary = parseRoute(_route())!;
      expect(itinerary.origin.name, isEmpty);

      final named = itinerary.withEndpointNames(
        origin: 'La meva ubicació',
        destination: 'Sagrada Família',
      );

      expect(named.origin.name, 'La meva ubicació');
      expect(named.destination.name, 'Sagrada Família');
      // Els noms que ja venen de l'API no es toquen.
      expect(named.legs[1].from.name, 'Catalunya');
    });

    test('tipus de línia de l’API', () {
      LegMode modeOf(String transitMode) => parseStretch({
        ...(_route()['stretches'] as List)[1] as Map<String, dynamic>,
        'transitMode': transitMode,
      })!.mode;

      expect(modeOf('BUS'), LegMode.bus);
      expect(modeOf('RAIL'), LegMode.rail);
      expect(modeOf('TRAM'), LegMode.tram);
      expect(modeOf('FUNICULAR'), LegMode.funicular);
      expect(modeOf('FERRY'), LegMode.ferry);
      // Un tipus desconegut continua sent transport públic.
      expect(modeOf('HOVERCRAFT'), LegMode.bus);
    });

    test('línia sense color ni nom curt', () {
      final leg = parseStretch({
        ...(_route()['stretches'] as List)[1] as Map<String, dynamic>,
        'lineShortName': null,
        'lineLongName': 'Barcelona - Vic',
        'color': null,
        'realtime': false,
      })!;

      expect(leg.line!.shortName, 'Barcelona - Vic');
      expect(leg.line!.color, const Color(0xFF5A6072));
      expect(leg.delayMinutes, isNull);
    });

    test('parseHexColor', () {
      expect(parseHexColor('#93248F'), const Color(0xFF93248F));
      expect(parseHexColor('#FFF'), isNull);
      expect(parseHexColor(null), isNull);
    });

    test('descarta les rutes sense trams vàlids', () {
      expect(
        parseRoutes({
          'routes': [
            {'stretches': <Object>[]},
            {
              'stretches': [
                {'mode': 'WALK'},
              ],
            },
          ],
        }),
        isEmpty,
      );
      expect(parseRoutes(null), isEmpty);
    });
  });

  group('BackendRouteOptionsService', () {
    BackendRouteOptionsService options(MockClientHandler handler) =>
        BackendRouteOptionsService(itinerariesApi: _service(handler));

    test('el transport públic mostra la durada real del backend', () async {
      final service = options(
        (_) async => _json({
          'routes': [_route(end: '2026-11-22T12:28:00Z'), _route()],
        }),
      );

      final result = await service.fetchOptions(
        origin: _catalunya,
        destination: _sagradaFamilia,
      );

      final transit = result.firstWhere((o) => o.mode == TravelMode.transit);
      // El que arriba abans va primer: 20 min.
      expect(transit.duration, const Duration(minutes: 20));
      expect(transit.itineraries, hasLength(2));

      // A peu i en bicicleta es demanen a part: sense rutes, no disponibles.
      expect(result.map((o) => o.mode), [
        TravelMode.transit,
        TravelMode.bikeShare,
        TravelMode.walk,
        TravelMode.bike,
      ]);
      expect(
        result
            .where(
              (o) => o.mode == TravelMode.walk || o.mode == TravelMode.bike,
            )
            .every((o) => !o.isAvailable),
        isTrue,
      );
    });

    test('envia l’hora d’arribada i en mostra el resultat', () async {
      final target = DateTime.utc(2026, 11, 22, 12, 30);
      late Uri requested;
      final service = options((request) async {
        requested = request.url;
        return _json({
          'routes': [
            {
              ..._route(),
              'arrivalEstimate': {
                'level': 'ON_TIME',
                'estimatedArrival': '2026-11-22T12:20:00Z',
                'marginSeconds': 600,
                'transferRisk': 'NONE',
              },
            },
          ],
        });
      });

      final result = await service.fetchOptions(
        origin: _catalunya,
        destination: _sagradaFamilia,
        targetArrival: target.toLocal(),
      );

      expect(
        requested.queryParameters['targetArrival'],
        '2026-11-22T12:30:00.000Z',
      );
      // És per saber si s'hi arriba sortint ara, no per buscar més tard.
      expect(requested.queryParameters['timePreference'], 'DEPART_AT');
      expect(requested.queryParameters, isNot(contains('time')));
      expect(result.first.arrivalEstimate?.level, ArrivalLevel.onTime);
      expect(result.first.arrivalEstimate?.target, target.toLocal());

      await service.fetchOptions(
        origin: _catalunya,
        destination: _sagradaFamilia,
      );
      expect(requested.queryParameters, isNot(contains('targetArrival')));
    });

    test('aplica les preferències encara que el backend les ignori', () async {
      final requests = <Uri>[];
      final service = options((request) async {
        requests.add(request.url);
        // El backend encara retorna rutes amb metro (la L3).
        return _json({
          'routes': [_route()],
        });
      });

      final transit = (await service.fetchOptions(
        origin: _catalunya,
        destination: _sagradaFamilia,
        preferences: const RoutePreferences(allowedModes: {LegMode.bus}),
      )).first;

      final main = requests.singleWhere(
        (url) => url.queryParameters['modes']!.contains('PUBLIC_TRANSPORT'),
      );
      expect(main.queryParameters['transitModes'], 'BUS');
      expect(transit.isAvailable, isFalse);
      expect(
        transit.unavailableReason,
        BackendRouteOptionsService.noRouteWithPreferencesReason,
      );
    });

    test('sense cap ruta: «No s’ha trobat cap ruta»', () async {
      final service = options((_) async => _json({'routes': <Object>[]}));

      final transit = (await service.fetchOptions(
        origin: _catalunya,
        destination: _sagradaFamilia,
      )).first;

      expect(transit.isAvailable, isFalse);
      expect(
        transit.unavailableReason,
        BackendRouteOptionsService.noRouteReason,
      );
    });

    test('error de connexió: ho indica i manté les altres opcions', () async {
      final service = options(
        (_) async => throw http.ClientException('offline'),
      );

      final result = await service.fetchOptions(
        origin: _catalunya,
        destination: _sagradaFamilia,
      );

      expect(
        result.first.unavailableReason,
        const ItinerariesException(ItinerariesErrorKind.connection).message,
      );
      // A peu i en bici fallen per la mateixa causa: no disponibles.
      expect(
        result.skip(1).map((o) => o.unavailableReason),
        everyElement(
          const ItinerariesException(ItinerariesErrorKind.connection).message,
        ),
      );
    });
  });
}
