import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/services/favourite_routes_api_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../fixtures/sample_itinerary.dart';

const Map<String, dynamic> _itinerary = {
  'legs': [
    {
      'mode': 'WALK',
      'startTime': 1,
      'endTime': 2,
      'from': {'lat': 41.0, 'lon': 2.0},
      'to': {'lat': 41.1, 'lon': 2.1},
    },
  ],
};

Map<String, dynamic> _responseJson() => {
  'favouriteRouteId': 'fav-1',
  'personalizedRouteId': 'pr-1',
  'name': 'Casa',
  'weekdays': ['monday', 'tuesday'],
  'targetTime': '08:00',
  'timePreference': 'DEPART_AT',
  'route': {
    'startTime': '08:00:00',
    'endTime': '08:10:00',
    'medianOffset': 0,
    'stretches': <Object>[],
  },
};

Future<FavouriteRoutesApiService> _service(MockClientHandler handler) async {
  final client = MockClient(handler);
  final session = SessionService(client: client);
  await session.restore();
  return FavouriteRoutesApiService(client: client, session: session);
}

Future<FavouriteRoutesErrorKind> _createError(
  FavouriteRoutesApiService service,
) async {
  try {
    await service.create(
      name: 'Casa',
      itinerary: _itinerary,
      weekdays: {Weekday.monday},
      targetTime: '08:00',
      timePreference: TimePreference.departAt,
    );
  } on FavouriteRoutesException catch (error) {
    return error.kind;
  }
  fail('S’esperava una FavouriteRoutesException');
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'tok',
      'refresh_token': 'ref',
    });
  });

  test('create fa POST amb el token i el cos del contracte', () async {
    late http.Request request;
    final service = await _service((req) async {
      request = req;
      return http.Response(jsonEncode(_responseJson()), 201);
    });

    final route = await service.create(
      name: 'Casa',
      itinerary: _itinerary,
      // Desordenats a propòsit: s'envien en ordre de setmana.
      weekdays: {Weekday.friday, Weekday.monday},
      targetTime: '08:00',
      timePreference: TimePreference.arriveBy,
    );

    expect(request.method, 'POST');
    expect(request.url.path, '/me/favourite-routes');
    expect(request.headers['Authorization'], 'Bearer tok');
    expect(jsonDecode(request.body), {
      'name': 'Casa',
      'itinerary': _itinerary,
      'weekdays': ['monday', 'friday'],
      'targetTime': '08:00',
      'timePreference': 'ARRIVE_BY',
    });
    expect(route.favouriteRouteId, 'fav-1');
  });

  test('fetchAll fa GET i llegeix la llista', () async {
    late http.Request request;
    final service = await _service((req) async {
      request = req;
      return http.Response(jsonEncode([_responseJson()]), 200);
    });

    final routes = await service.fetchAll();

    expect(request.method, 'GET');
    expect(request.url.path, '/me/favourite-routes');
    expect(request.headers['Authorization'], 'Bearer tok');
    expect(routes.single.name, 'Casa');
  });

  test('update fa PATCH només amb els camps indicats', () async {
    late http.Request request;
    final service = await _service((req) async {
      request = req;
      return http.Response(jsonEncode(_responseJson()), 200);
    });

    await service.update('fav-1', name: 'Feina', weekdays: {Weekday.sunday});

    expect(request.method, 'PATCH');
    expect(request.url.path, '/me/favourite-routes/fav-1');
    expect(jsonDecode(request.body), {
      'name': 'Feina',
      'weekdays': ['sunday'],
    });
  });

  test('delete fa DELETE i accepta el 204', () async {
    late http.Request request;
    final service = await _service((req) async {
      request = req;
      return http.Response('', 204);
    });

    await service.delete('fav-1');

    expect(request.method, 'DELETE');
    expect(request.url.path, '/me/favourite-routes/fav-1');
    expect(request.headers['Authorization'], 'Bearer tok');
  });

  test('sense sessió no fa cap petició: sessió caducada', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var calls = 0;
    final service = await _service((req) async {
      calls++;
      return http.Response('', 200);
    });

    expect(
      await _createError(service),
      FavouriteRoutesErrorKind.sessionExpired,
    );
    expect(calls, 0);
  });

  test('401 (i no es pot renovar) és sessió caducada', () async {
    final service = await _service((req) async {
      if (req.url.path == '/auth/refresh') return http.Response('', 401);
      return http.Response('', 401);
    });

    final kind = await _createError(service);

    expect(kind, FavouriteRoutesErrorKind.sessionExpired);
    expect(
      const FavouriteRoutesException(FavouriteRoutesErrorKind.sessionExpired)
          .message,
      'La sessió ha caducat. Torna a iniciar sessió.',
    );
  });

  test('404 sense missatge és «no disponible»', () async {
    final service = await _service(
      (req) async => http.Response(jsonEncode({'statusCode': 404}), 404),
    );

    final kind = await _createError(service);

    expect(kind, FavouriteRoutesErrorKind.notAvailable);
    expect(
      const FavouriteRoutesException(FavouriteRoutesErrorKind.notAvailable)
          .message,
      'Desar rutes encara no està disponible.',
    );
  });

  test('404 amb cos HTML també és «no disponible»', () async {
    final service = await _service(
      (req) async => http.Response('<html>Not found</html>', 404),
    );

    expect(await _createError(service), FavouriteRoutesErrorKind.notAvailable);
  });

  test('404 que parla d’un viatge o parada és un error concret', () async {
    final service = await _service(
      (req) async => http.Response(
        jsonEncode({'message': 'Trip TMB:trip-42 not found'}),
        404,
      ),
    );

    expect(
      await _createError(service),
      FavouriteRoutesErrorKind.unknownTripOrStop,
    );
  });

  test('400 és «no s’ha pogut desar aquesta ruta»', () async {
    final service = await _service((req) async => http.Response('{}', 400));

    final kind = await _createError(service);

    expect(kind, FavouriteRoutesErrorKind.invalidRequest);
    expect(
      const FavouriteRoutesException(FavouriteRoutesErrorKind.invalidRequest)
          .message,
      'No s’ha pogut desar aquesta ruta.',
    );
  });

  test('500 és error del servidor', () async {
    final service = await _service((req) async => http.Response('', 500));

    expect(await _createError(service), FavouriteRoutesErrorKind.server);
  });

  test('errors de connexió i de temps d’espera', () async {
    final offline = await _service(
      (req) async => throw http.ClientException('sense xarxa'),
    );
    expect(await _createError(offline), FavouriteRoutesErrorKind.connection);

    final slow = await _service(
      (req) async => throw TimeoutException('massa lent'),
    );
    expect(await _createError(slow), FavouriteRoutesErrorKind.connection);
  });

  test('PATCH i DELETE 404 són «la ruta no existeix»', () async {
    final service = await _service((req) async => http.Response('', 404));

    await expectLater(
      service.delete('x'),
      throwsA(
        isA<FavouriteRoutesException>().having(
          (e) => e.kind,
          'kind',
          FavouriteRoutesErrorKind.notFound,
        ),
      ),
    );
  });

  group('rutes desades al dispositiu', () {
    tearDown(FavouriteRoutesApiService.clearLocal);

    FavouriteRoute local(String name) => FavouriteRoute.local(
      itinerary: sampleItinerary(DateTime(2026, 11, 22)),
      name: name,
      weekdays: const [Weekday.monday],
      targetTime: '09:00',
      timePreference: TimePreference.departAt,
    );

    test('es mostren primer, amb les del backend', () async {
      final service = await _service(
        (_) async => http.Response(jsonEncode([_responseJson()]), 200),
      );
      FavouriteRoutesApiService.saveLocally(local('Feina'));

      final routes = await service.fetchAll();

      expect(routes.map((route) => route.name), ['Feina', 'Casa']);
      expect(routes.first.isLocal, isTrue);
      expect(routes.last.isLocal, isFalse);
    });

    test('si el backend falla, es mostren igualment', () async {
      final service = await _service((_) async => http.Response('', 500));
      FavouriteRoutesApiService.saveLocally(local('Feina'));

      final routes = await service.fetchAll();

      expect(routes.single.name, 'Feina');
    });

    test('canviar-los el nom o esborrar-les no crida el backend', () async {
      var calls = 0;
      final service = await _service((_) async {
        calls++;
        return http.Response('', 500);
      });
      final route = local('Feina');
      FavouriteRoutesApiService.saveLocally(route);

      final renamed = await service.update(
        route.favouriteRouteId,
        name: 'Oficina',
      );
      expect(renamed.name, 'Oficina');
      expect(FavouriteRoutesApiService.localRoutes.single.name, 'Oficina');

      await service.delete(route.favouriteRouteId);
      expect(FavouriteRoutesApiService.localRoutes, isEmpty);
      expect(calls, 0);
    });

    test('la ruta local copia els trams de l’itinerari', () {
      final route = local('Feina');

      expect(route.route.stretches, hasLength(5));
      expect(route.route.startTime, '09:00:00');
      expect(route.route.stretches[1].mode, TransportMode.publicTransport);
      expect(route.route.stretches[1].from.name, 'Catalunya');
    });

    test('isSameRoute compara les línies i les parades', () {
      final itinerary = sampleItinerary(DateTime(2026, 11, 22));
      expect(isSameRoute(local('Feina'), itinerary), isTrue);

      final other = FavouriteRoute.fromJson(_responseJson());
      expect(isSameRoute(other, itinerary), isFalse);
    });
  });
}
