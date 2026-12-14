import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/api_geocoder_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const _attribution = '© Institut Cartogràfic i Geològic de Catalunya (ICGC)';

/// Un resultat amb el format de `GeocodingResultDto`.
Map<String, Object?> _result({
  String type = 'ADDRESS',
  String name = 'Carrer de Mallorca 401',
  String label = 'Carrer de Mallorca 401, Barcelona',
  String? municipality = 'Barcelona',
  List<num> coordinates = const [2.1744, 41.4036],
  int? distance,
}) => {
  'id': 'icgc:$name',
  'type': type,
  'name': name,
  'label': label,
  'municipality': municipality,
  'postalCode': '08013',
  'geom': {'type': 'Point', 'coordinates': coordinates},
  'distance': ?distance,
};

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response _ok([List<Object?> results = const []]) =>
    _json({'results': results, 'attribution': _attribution});

Future<(ApiGeocoderService, List<http.Request>)> _service(
  Future<http.Response> Function(http.Request) handler, {
  Duration timeout = ApiGeocoderService.defaultTimeout,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  final requests = <http.Request>[];
  final client = MockClient((request) {
    requests.add(request);
    return handler(request);
  });
  final session = SessionService(client: client);
  await session.signIn(accessToken: 'tok', refreshToken: 'ref');
  return (
    ApiGeocoderService(client: client, session: session, timeout: timeout),
    requests,
  );
}

void main() {
  group('petició', () {
    test('envia el text, el punt, el límit i el token', () async {
      final (service, requests) = await _service((_) async => _ok());

      await service.autocomplete(
        '  sagrada \n  família ',
        near: const LatLng(41.3851234, 2.1734),
      );

      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.url.path, '/geocoding/autocomplete');
      expect(request.url.queryParameters, {
        'q': 'sagrada família',
        'lat': '41.38512',
        'lon': '2.17340',
        'limit': '${ApiGeocoderService.maxResults}',
      });
      expect(request.headers['Authorization'], 'Bearer tok');
    });

    test(
      'sense punt, o amb un de fora de la zona, no envia lat ni lon',
      () async {
        final (service, requests) = await _service((_) async => _ok());

        await service.autocomplete('sants');
        // Madrid.
        await service.autocomplete(
          'sants',
          near: const LatLng(40.4168, -3.7038),
        );

        for (final request in requests) {
          expect(request.url.queryParameters.keys, ['q', 'limit']);
        }
      },
    );

    test('la zona de servei és la del backend, vores incloses', () {
      expect(
        ApiGeocoderService.isInServiceArea(const LatLng(40.3, -0.05)),
        isTrue,
      );
      expect(
        ApiGeocoderService.isInServiceArea(const LatLng(43.1, 3.55)),
        isTrue,
      );
      expect(
        ApiGeocoderService.isInServiceArea(const LatLng(43.11, 2)),
        isFalse,
      );
      expect(
        ApiGeocoderService.isInServiceArea(const LatLng(41.4, 3.56)),
        isFalse,
      );
    });

    test('accepta els textos de 3 a 100 caràcters, sense els espais', () {
      expect(ApiGeocoderService.acceptsText(' Ur '), isFalse);
      expect(ApiGeocoderService.acceptsText('a   b'), isTrue);
      expect(ApiGeocoderService.acceptsText('Vic'), isTrue);
      expect(ApiGeocoderService.acceptsText('a' * 100), isTrue);
      expect(ApiGeocoderService.acceptsText('a' * 101), isFalse);
    });
  });

  group('resposta', () {
    test('llegeix els llocs, la distància i la font', () async {
      final (service, _) = await _service(
        (_) async => _ok([
          _result(distance: 350),
          _result(
            type: 'LOCALITY',
            name: 'la Sagrada Família',
            label: 'la Sagrada Família, Barcelona',
            coordinates: [2.1736, 41.4054],
          ),
        ]),
      );

      final result = await service.autocomplete('mallorca 401');

      expect(result.attribution, _attribution);
      expect(result.places, [
        PlannerPlace.address(
          label: 'Carrer de Mallorca 401, Barcelona',
          point: const LatLng(41.4036, 2.1744),
          description: 'Adreça',
          distanceMeters: 350,
        ),
        PlannerPlace.address(
          label: 'la Sagrada Família, Barcelona',
          point: const LatLng(41.4054, 2.1736),
          description: 'Població o barri',
        ),
      ]);
    });

    test('afegeix el municipi si el text no el diu', () {
      final places = ApiGeocoderService.parseResponse({
        'results': [
          _result(type: 'PLACE', name: 'Can Sants', label: 'Can Sants'),
          _result(
            type: 'ROAD_KM',
            name: 'C-25 143.0',
            label: 'C-25 143.0',
            municipality: null,
          ),
          _result(type: 'ALGUN_DE_NOU', municipality: null),
        ],
        'attribution': _attribution,
      }).places;

      expect(places.map((place) => place.description), [
        'Lloc · Barcelona',
        'Punt quilomètric',
        null,
      ]);
    });

    test('descarta els resultats repetits o que no es poden llegir', () {
      final result = ApiGeocoderService.parseResponse({
        'results': [
          _result(),
          _result(),
          null,
          {'label': 'Sense punt'},
          _result(coordinates: [2.17]),
          _result(name: '', label: ' '),
        ],
      });

      expect(result.places, hasLength(1));
      expect(result.attribution, isNull);
    });

    test('una resposta sense llista de resultats és un error', () {
      expect(
        () => ApiGeocoderService.parseResponse({'message': 'hola'}),
        throwsFormatException,
      );
      expect(
        () => ApiGeocoderService.parseResponse(null),
        throwsFormatException,
      );
    });

    for (final status in [400, 404, 429, 503]) {
      test('un $status és un error', () async {
        final (service, _) = await _service((_) async => _json({}, status));

        await expectLater(
          service.autocomplete('sants'),
          throwsA(
            isA<ApiGeocoderException>().having(
              (error) => error.statusCode,
              'statusCode',
              status,
            ),
          ),
        );
      });
    }

    test('no espera més del temps màxim', () async {
      final (service, _) = await _service(
        (_) => Completer<http.Response>().future,
        timeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        service.autocomplete('sants'),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}
