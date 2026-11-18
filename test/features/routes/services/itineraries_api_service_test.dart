import 'dart:convert';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/route_options_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const _catalunya = LatLng(41.3870, 2.1700);
const _sants = LatLng(41.3792, 2.1404);

/// Itinerari amb el format proposat per al nostre backend (#149):
/// hores ISO, colors 0xRRGGBBAA i geometria GeoJSON.
Map<String, dynamic> _backendItinerary({
  String start = '2026-11-18T08:00:00Z',
  String end = '2026-11-18T08:16:00Z',
}) => {
  'startTime': start,
  'endTime': end,
  'legs': [
    {
      'mode': 'WALK',
      'from': {'name': 'Plaça de Catalunya', 'lat': 41.3870, 'lon': 2.1700},
      'to': {'name': 'Catalunya', 'lat': 41.3864, 'lon': 2.1686},
      'startTime': start,
      'endTime': '2026-11-18T08:03:00Z',
      'distanceMeters': 150,
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          [2.1700, 41.3870],
          [2.1686, 41.3864],
        ],
      },
    },
    {
      'mode': 'SUBWAY',
      'from': {'name': 'Catalunya', 'lat': 41.3864, 'lon': 2.1686},
      'to': {'name': 'Sants Estació', 'lat': 41.3792, 'lon': 2.1404},
      'startTime': '2026-11-18T08:05:00Z',
      'scheduledStartTime': '2026-11-18T08:04:00Z',
      'endTime': end,
      'realtime': true,
      'route': {'shortName': 'L3', 'color': 0x339933FF, 'textColor': -1},
      'headsign': 'Zona Universitària',
      'intermediateStops': [
        {
          'name': 'Universitat',
          'lat': 41.3855,
          'lon': 2.1640,
          'arrival': '2026-11-18T08:07:00Z',
        },
      ],
      'alerts': [
        {'header': 'Obres a Sants', 'description': 'Sortida tancada'},
      ],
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
    test('crida GET /itineraries amb origen, destí i modes', () async {
      late Uri requested;
      final service = _service((request) async {
        requested = request.url;
        return _json({'itineraries': <Object>[]});
      });

      await service.fetchItineraries(
        origin: _catalunya,
        destination: _sants,
        at: DateTime(2026, 11, 18, 9, 5),
      );

      expect(requested.path, '/itineraries');
      expect(requested.queryParameters, {
        'fromLat': '41.387',
        'fromLon': '2.17',
        'toLat': '41.3792',
        'toLon': '2.1404',
        'arriveBy': 'false',
        'modes': 'TRANSIT,WALK',
        'date': '2026-11-18',
        'time': '09:05',
      });
    });

    test('llegeix els itineraris i els seus trams', () async {
      final service = _service(
        (_) async => _json({
          'itineraries': [_backendItinerary()],
        }),
      );

      final itineraries = await service.fetchItineraries(
        origin: _catalunya,
        destination: _sants,
      );

      final itinerary = itineraries.single;
      expect(itinerary.duration, const Duration(minutes: 16));
      expect(itinerary.legs.map((leg) => leg.mode), [
        LegMode.walk,
        LegMode.subway,
      ]);

      final metro = itinerary.legs[1];
      expect(metro.line!.shortName, 'L3');
      expect(metro.line!.color, const Color(0xFF339933));
      expect(metro.line!.headsign, 'Zona Universitària');
      expect(metro.isRealtime, isTrue);
      expect(metro.delayMinutes, 1);
      expect(metro.intermediateStops.single.name, 'Universitat');
      expect(metro.alerts.single.title, 'Obres a Sants');
      expect(itinerary.legs.first.points, hasLength(2));
      expect(itinerary.walkDistanceMeters, 150);
    });

    test('sense cap ruta retorna una llista buida', () async {
      final service = _service((_) async => _json({'itineraries': <Object>[]}));

      expect(
        await service.fetchItineraries(origin: _catalunya, destination: _sants),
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
          service.fetchItineraries(origin: _catalunya, destination: _sants),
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
        service.fetchItineraries(origin: _catalunya, destination: _sants),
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

  group('Lectura del format d’OTP', () {
    test('hores en mil·lisegons, color hexadecimal i polilínia', () {
      final start = DateTime.utc(2026, 11, 18, 8, 5);
      final itinerary = parseItinerary({
        'legs': [
          {
            'mode': 'BUS',
            'from': {'name': 'A', 'lat': 41.38, 'lon': 2.16},
            'to': {'name': 'B', 'lat': 41.39, 'lon': 2.17},
            'startTime': start.millisecondsSinceEpoch,
            'endTime': start
                .add(const Duration(minutes: 10))
                .millisecondsSinceEpoch,
            'departureDelay': 120,
            'realTime': true,
            'routeShortName': 'V15',
            'routeColor': 'E0812A',
            'tripHeadsign': 'Barceloneta',
            'legGeometry': {'points': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
          },
        ],
      })!;

      final leg = itinerary.legs.single;
      expect(leg.mode, LegMode.bus);
      expect(leg.line!.shortName, 'V15');
      expect(leg.line!.color, const Color(0xFFE0812A));
      expect(leg.line!.headsign, 'Barceloneta');
      expect(leg.isRealtime, isTrue);
      expect(leg.delayMinutes, 2);
      expect(leg.duration, const Duration(minutes: 10));
      expect(leg.points, hasLength(3));
    });

    test('descodifica una polilínia de Google/OTP', () {
      final points = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
      expect(points.first.latitude, closeTo(38.5, 1e-5));
      expect(points.first.longitude, closeTo(-120.2, 1e-5));
      expect(points.last.latitude, closeTo(43.252, 1e-5));
      expect(points.last.longitude, closeTo(-126.453, 1e-5));
    });

    test('descarta els itineraris sense trams vàlids', () {
      expect(
        parseItineraries({
          'itineraries': [
            {'legs': <Object>[]},
            {
              'legs': [
                {'mode': 'WALK'},
              ],
            },
          ],
        }),
        isEmpty,
      );
    });
  });

  group('BackendRouteOptionsService', () {
    BackendRouteOptionsService options(MockClientHandler handler) =>
        BackendRouteOptionsService(itinerariesApi: _service(handler));

    test('el transport públic mostra la durada real del backend', () async {
      final service = options(
        (_) async => _json({
          'itineraries': [
            _backendItinerary(end: '2026-11-18T08:25:00Z'),
            _backendItinerary(),
          ],
        }),
      );

      final result = await service.fetchOptions(
        origin: _catalunya,
        destination: _sants,
      );

      final transit = result.firstWhere((o) => o.mode == TravelMode.transit);
      // El que arriba abans va primer: 16 min.
      expect(transit.duration, const Duration(minutes: 16));
      expect(transit.isEstimate, isFalse);
      expect(transit.itineraries, hasLength(2));

      // A peu i en bicicleta continuen estimats.
      expect(result.map((o) => o.mode), [
        TravelMode.transit,
        TravelMode.walk,
        TravelMode.bike,
      ]);
      expect(
        result
            .where((o) => o.mode != TravelMode.transit)
            .every((o) => o.isEstimate),
        isTrue,
      );
    });

    test('sense cap ruta: «No s’ha trobat cap ruta»', () async {
      final service = options((_) async => _json({'itineraries': <Object>[]}));

      final transit = (await service.fetchOptions(
        origin: _catalunya,
        destination: _sants,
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
        destination: _sants,
      );

      expect(
        result.first.unavailableReason,
        const ItinerariesException(ItinerariesErrorKind.connection).message,
      );
      expect(result.skip(1).every((o) => o.isAvailable), isTrue);
    });

    test('endpoint encara no disponible', () async {
      final service = options((_) async => http.Response('', 404));

      final transit = (await service.fetchOptions(
        origin: _catalunya,
        destination: _sants,
      )).first;

      expect(
        transit.unavailableReason,
        'Les rutes en transport públic encara no estan disponibles.',
      );
    });
  });
}
