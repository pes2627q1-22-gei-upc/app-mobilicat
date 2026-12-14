import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_api_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/scheduled_trips_fixture.dart';
import '../fixtures/session_fixture.dart';
import '../scheduled_trip_samples.dart';

class _FailingStore implements ScheduledTripsStore {
  @override
  Future<List<ScheduledTrip>> load(String userId) async =>
      throw StateError('no');

  @override
  Future<void> save(String userId, List<ScheduledTrip> trips) async =>
      throw StateError('no');
}

ScheduledTrip _newTrip({String name = 'Nou'}) => ScheduledTrip(
  id: '',
  name: name,
  origin: const ScheduledTripPlace(name: 'A'),
  destination: const ScheduledTripPlace(name: 'B'),
  timeMode: ScheduledTripTimeMode.departAt,
  minuteOfDay: 8 * 60,
  startDate: DateTime(2026, 12, 15),
);

Matcher _throwsKind(ScheduledTripsErrorKind kind) =>
    throwsA(isA<ScheduledTripsException>().having((e) => e.kind, 'kind', kind));

void main() {
  late SessionService session;
  late FakeScheduledTripsApi api;
  late MemoryScheduledTripsStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    session = await testSession();
    api = FakeScheduledTripsApi(session);
    store = MemoryScheduledTripsStore();
  });

  ScheduledTripsService create({ScheduledTripsStore? copy}) {
    final service = ScheduledTripsService(
      session: session,
      api: api,
      store: copy ?? store,
    );
    addTearDown(service.dispose);
    return service;
  }

  List<String> names(ScheduledTripsService service) => [
    for (final trip in service.trips) trip.name,
  ];

  test('init mostra els trajectes del backend i en desa una còpia', () async {
    api.data['u1'] = sampleScheduledTrips();
    final service = create();
    await service.init();

    expect(names(service), ['Feina', 'Metge']);
    expect(store.data['u1'], hasLength(2));
  });

  test('sense connexió mostra la còpia del dispositiu', () async {
    store.data['u1'] = sampleScheduledTrips();
    api.error = ScheduledTripsErrorKind.connection;
    final service = create();
    await service.init();

    expect(names(service), ['Feina', 'Metge']);
    await expectLater(
      service.refresh(),
      _throwsKind(ScheduledTripsErrorKind.connection),
    );
    expect(service.trips, hasLength(2));
  });

  test('la còpia es desa de debò al dispositiu', () async {
    final first = create(copy: const LocalScheduledTripsStore());
    await first.init();
    await first.add(_newTrip());

    api.error = ScheduledTripsErrorKind.connection;
    final reopened = create(copy: const LocalScheduledTripsStore());
    await reopened.init();

    expect(names(reopened), ['Nou']);
  });

  test('add desa el trajecte amb l’id del backend', () async {
    final service = create();
    await service.init();

    final saved = await service.add(_newTrip());

    expect(saved!.id, 'srv_1');
    expect(service.trips.single.id, 'srv_1');
    expect(store.data['u1']!.single.id, 'srv_1');
  });

  test('update i remove canvien el trajecte', () async {
    final service = create();
    await service.init();
    final saved = (await service.add(_newTrip()))!;

    await service.update(saved.copyWith(name: 'Canviat'));
    expect(names(service), ['Canviat']);
    expect(api.data['u1']!.single.name, 'Canviat');

    await service.remove(saved.id);
    expect(service.trips, isEmpty);
    expect(api.data['u1'], isEmpty);
    expect(store.data['u1'], isEmpty);
  });

  test('un trajecte desconegut no s’envia', () async {
    final service = create();
    await service.init();

    await service.update(sampleScheduledTrips().first);
    await service.remove('st_1');

    expect(api.calls, ['GET']);
  });

  test('si el backend falla, llança l’error i no canvia res', () async {
    api.data['u1'] = sampleScheduledTrips();
    final service = create();
    await service.init();
    final trip = service.trips.first;
    api.error = ScheduledTripsErrorKind.server;

    final fails = _throwsKind(ScheduledTripsErrorKind.server);
    await expectLater(service.add(_newTrip()), fails);
    await expectLater(service.update(trip.copyWith(name: 'X')), fails);
    await expectLater(service.remove(trip.id), fails);
    expect(names(service), ['Feina', 'Metge']);

    // Un error no atura les peticions següents.
    api.error = null;
    await service.remove(trip.id);
    expect(names(service), ['Metge']);
  });

  test('un trajecte esborrat des d’un altre dispositiu desapareix', () async {
    api.data['u1'] = sampleScheduledTrips();
    final service = create();
    await service.init();
    final [first, second] = service.trips;
    api.data['u1'] = [];

    await expectLater(
      service.update(first),
      _throwsKind(ScheduledTripsErrorKind.notFound),
    );
    expect(names(service), ['Metge']);

    await service.remove(second.id);
    expect(service.trips, isEmpty);
  });

  test('en canviar de compte mostra els trajectes del nou', () async {
    final service = create();
    await service.init();
    await service.add(_newTrip());

    await session.signOut();
    await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'ref');
    await pumpEventQueue();
    expect(service.trips, isEmpty);
    await service.add(_newTrip(name: 'De u2'));

    await session.signOut();
    await session.signIn(accessToken: fakeJwt('u1'), refreshToken: 'ref');
    await pumpEventQueue();
    expect(names(service), ['Nou']);
    expect(store.data['u2']!.single.name, 'De u2');
  });

  test('sense sessió no hi ha trajectes ni peticions', () async {
    store.data['u1'] = sampleScheduledTrips();
    session = await testSession(signedIn: false);
    api = FakeScheduledTripsApi(session);
    final service = create();
    await service.init();

    expect(service.trips, isEmpty);
    expect(service.canSave, isFalse);
    expect(await service.add(_newTrip()), isNull);
    expect(api.calls, isEmpty);
  });

  test('en tancar la sessió els trajectes desapareixen', () async {
    api.data['u1'] = sampleScheduledTrips();
    final service = create();
    await service.init();
    expect(service.trips, hasLength(2));

    await session.signOut();
    await pumpEventQueue();

    expect(service.trips, isEmpty);
    expect(store.data['u1'], hasLength(2));
  });

  test('avisa els oients a cada canvi', () async {
    final service = create();
    await service.init();
    var notified = 0;
    service.addListener(() => notified++);

    final saved = (await service.add(_newTrip()))!;
    await service.update(saved.copyWith(name: 'X'));
    await service.remove(saved.id);

    expect(notified, 3);
  });

  test('els canvis simultanis van d’un en un i no se’n perd cap', () async {
    final service = create();
    await service.init();

    await Future.wait([
      service.add(_newTrip(name: 'A')),
      service.refresh(),
      service.add(_newTrip(name: 'B')),
    ]);

    expect(api.calls, ['GET', 'POST', 'GET', 'POST']);
    expect(names(service), ['A', 'B']);
  });

  test('si la còpia falla, el servei continua funcionant', () async {
    final service = create(copy: _FailingStore());
    await service.init();

    expect(await service.add(_newTrip()), isNotNull);
    expect(service.trips, hasLength(1));
  });
}
