import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Parada desada com la retorna el backend.
Map<String, dynamic> _station(String id, String name) => {
  'stationId': id,
  'type': 'stop',
  'name': name,
  'color': 0x2B3A67FF,
  'stationName': 'Pl. Catalunya - Bergara',
  'agencyId': 'tmb',
  'geom': {
    'type': 'Point',
    'coordinates': [2.1692, 41.3868],
  },
};

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Backend fals de `/me/favourite-stations`, amb sessió iniciada.
Future<(FavouriteStationsApiService, SessionService, List<http.Request>)>
_signedIn(Future<http.Response> Function(http.Request) handler) async {
  FlutterSecureStorage.setMockInitialValues({});
  final requests = <http.Request>[];
  final client = MockClient((request) {
    requests.add(request);
    return handler(request);
  });
  final session = SessionService(client: client);
  await session.signIn(accessToken: 'tok', refreshToken: 'ref');
  return (
    FavouriteStationsApiService(client: client, session: session),
    session,
    requests,
  );
}

void main() {
  group('FavouriteStationsApiService', () {
    test('GET llegeix les parades desades', () async {
      final (service, _, requests) = await _signedIn(
        (_) async => _json([_station('s1', 'Casa')]),
      );

      final stations = await service.fetchAll();

      expect(requests.single.url.path, '/me/favourite-stations');
      expect(requests.single.headers['Authorization'], 'Bearer tok');
      final station = stations.single;
      expect(station.stationId, 's1');
      expect(station.name, 'Casa');
      expect(station.stationName, 'Pl. Catalunya - Bergara');
      expect(station.isBikeStation, isFalse);
      expect(station.point!.latitude, closeTo(41.3868, 1e-6));
    });

    test('POST envia la parada, el nom (màx. 50) i el color', () async {
      final (service, _, requests) = await _signedIn(
        (_) async => _json(_station('s1', 'Casa'), 201),
      );

      await service.create(stationId: 's1', name: '${'x' * 60}  ');

      final request = requests.single;
      expect(request.method, 'POST');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['stationId'], 's1');
      expect(body['name'], 'x' * 50);
      expect(body['color'], FavouriteStationsApiService.defaultColor);
    });

    test('DELETE amb l’id de la parada', () async {
      final (service, _, requests) = await _signedIn(
        (_) async => http.Response('', 204),
      );

      await service.delete('s1');

      expect(requests.single.method, 'DELETE');
      expect(requests.single.url.path, '/me/favourite-stations/s1');
    });

    test('sense sessió no fa cap petició', () async {
      FlutterSecureStorage.setMockInitialValues({});
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('[]', 200);
      });
      final service = FavouriteStationsApiService(
        client: client,
        session: SessionService(client: client),
      );

      await expectLater(
        service.fetchAll(),
        throwsA(
          isA<FavouriteStationsException>().having(
            (e) => e.sessionExpired,
            'sessionExpired',
            isTrue,
          ),
        ),
      );
      expect(calls, 0);
    });
  });

  group('FavouriteStationsStore', () {
    test('el punt de llibre desa la parada i la torna a treure', () async {
      final saved = <Map<String, dynamic>>[];
      final (service, session, _) = await _signedIn((request) async {
        if (request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final station = _station(
            body['stationId'] as String,
            body['name'] as String,
          );
          saved.add(station);
          return _json(station, 201);
        }
        if (request.method == 'DELETE') {
          saved.clear();
          return http.Response('', 204);
        }
        return _json(saved);
      });
      final store = FavouriteStationsStore(service: service, session: session);
      addTearDown(store.dispose);

      expect(
        await store.toggle(stationId: 's1', name: 'Bergara'),
        'Parada desada. La trobaràs a Rutes.',
      );
      expect(store.isFavourite('s1'), isTrue);
      expect(store.stations.single.name, 'Bergara');

      expect(
        await store.toggle(stationId: 's1', name: 'Bergara'),
        'Parada treta de les desades.',
      );
      expect(store.isFavourite('s1'), isFalse);
      expect(store.stations, isEmpty);
    });

    test('sense sessió demana iniciar-la', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final client = MockClient((_) async => http.Response('[]', 200));
      final session = SessionService(client: client);
      final store = FavouriteStationsStore(
        service: FavouriteStationsApiService(client: client, session: session),
        session: session,
      );
      addTearDown(store.dispose);

      expect(
        await store.toggle(stationId: 's1', name: 'Bergara'),
        'Inicia sessió per desar parades.',
      );
    });
  });
}
