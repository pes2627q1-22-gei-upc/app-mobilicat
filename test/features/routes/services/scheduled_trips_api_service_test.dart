import 'dart:convert';

import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import '../fixtures/session_fixture.dart';

const _id = '11111111-1111-4111-8111-111111111111';
const _routeId = '22222222-2222-4222-8222-222222222222';

/// Tal com respon el backend: els opcionals buits són `null`.
const Map<String, Object?> _json = {
  'id': _id,
  'name': 'Feina',
  'origin': {'name': 'Plaça Catalunya', 'lat': 41.387, 'lon': 2.17},
  'destination': {'name': 'Campus Nord', 'lat': null, 'lon': null},
  'timeMode': 'ARRIVE_BY',
  'time': '09:00',
  'startDate': '2026-12-14',
  'recurrence': 'WEEKLY',
  'weekdays': ['monday', 'wednesday'],
  'favouriteRouteId': null,
  'alertMinutesBefore': null,
  'durationMinutes': 35,
};

ScheduledTrip _trip({
  String id = '',
  String? favouriteRouteId,
  ScheduledTripRecurrence recurrence = ScheduledTripRecurrence.weekly,
}) => ScheduledTrip(
  id: id,
  name: 'Feina',
  origin: const ScheduledTripPlace(
    name: 'Plaça Catalunya',
    point: LatLng(41.387, 2.17),
  ),
  destination: const ScheduledTripPlace(name: 'Campus Nord'),
  timeMode: ScheduledTripTimeMode.arriveBy,
  minuteOfDay: 9 * 60,
  startDate: DateTime(2026, 12, 14),
  recurrence: recurrence,
  weekdays: const {Weekday.wednesday, Weekday.monday},
  favouriteRouteId: favouriteRouteId,
  durationMinutes: 35,
);

http.Response _respond(Object? body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late http.Request sent;

  Future<ScheduledTripsApiService> api(
    http.Response Function() respond, {
    bool signedIn = true,
  }) async => ScheduledTripsApiService(
    session: await testSession(signedIn: signedIn),
    client: MockClient((request) async {
      sent = request;
      return respond();
    }),
  );

  Object? body() => jsonDecode(sent.body);

  test('fetchAll llegeix els trajectes amb la sessió', () async {
    final service = await api(() => _respond([_json]));

    final trip = (await service.fetchAll()).single;

    expect(sent.method, 'GET');
    expect(sent.url.path, endsWith('/me/scheduled-trips'));
    expect(sent.headers['Authorization'], startsWith('Bearer '));
    expect(trip, _trip(id: _id));
  });

  test('create envia el que demana el backend', () async {
    final service = await api(() => _respond(_json, 201));

    final saved = await service.create(_trip(favouriteRouteId: _routeId));

    expect(saved.id, _id);
    expect(sent.method, 'POST');
    expect(body(), {
      'name': 'Feina',
      'origin': {'name': 'Plaça Catalunya', 'lat': 41.387, 'lon': 2.17},
      'destination': {'name': 'Campus Nord'},
      'timeMode': 'ARRIVE_BY',
      'time': '09:00',
      'startDate': '2026-12-14',
      'recurrence': 'WEEKLY',
      'weekdays': ['monday', 'wednesday'],
      'alertMinutesBefore': null,
      'durationMinutes': 35,
      'syncToGoogle': false,
      'favouriteRouteId': _routeId,
    });
  });

  test('create no envia l’id d’una ruta desada només al dispositiu', () async {
    final service = await api(() => _respond(_json, 201));

    await service.create(_trip(favouriteRouteId: 'local-1'));

    expect(body(), isNot(contains('favouriteRouteId')));
  });

  test('update envia null per treure l’avís, i no la ruta', () async {
    final service = await api(() => _respond(_json));

    await service.update(
      _trip(
        id: _id,
        favouriteRouteId: _routeId,
        recurrence: ScheduledTripRecurrence.once,
      ),
    );

    expect(sent.method, 'PATCH');
    expect(sent.url.path, endsWith('/me/scheduled-trips/$_id'));
    expect(body(), containsPair('alertMinutesBefore', null));
    expect(body(), containsPair('weekdays', isEmpty));
    expect(body(), isNot(contains('favouriteRouteId')));
  });

  test('delete esborra el trajecte', () async {
    final service = await api(() => http.Response('', 204));

    await service.delete(_id);

    expect(sent.method, 'DELETE');
    expect(sent.url.path, endsWith('/me/scheduled-trips/$_id'));
  });

  Matcher throwsKind(ScheduledTripsErrorKind kind) => throwsA(
    isA<ScheduledTripsException>()
        .having((e) => e.kind, 'kind', kind)
        .having((e) => e.toString(), 'message', isNotEmpty),
  );

  for (final (status, kind) in [
    (400, ScheduledTripsErrorKind.invalidRequest),
    (404, ScheduledTripsErrorKind.notFound),
    (500, ScheduledTripsErrorKind.server),
  ]) {
    test('un $status és $kind', () async {
      final service = await api(() => _respond({'message': 'x'}, status));
      await expectLater(service.create(_trip()), throwsKind(kind));
    });
  }

  test('una resposta il·legible és un error del servidor', () async {
    final service = await api(() => http.Response('<html>', 200));
    final fails = throwsKind(ScheduledTripsErrorKind.server);

    await expectLater(service.fetchAll(), fails);
    await expectLater(service.create(_trip()), fails);
  });

  test('sense xarxa és un error de connexió', () async {
    final service = await api(() => throw http.ClientException('no'));
    await expectLater(
      service.fetchAll(),
      throwsKind(ScheduledTripsErrorKind.connection),
    );
  });

  test('sense sessió no fa cap petició', () async {
    final service = await api(
      () => fail('No hi ha d’haver cap petició'),
      signedIn: false,
    );
    await expectLater(
      service.fetchAll(),
      throwsKind(ScheduledTripsErrorKind.sessionExpired),
    );
  });
}
