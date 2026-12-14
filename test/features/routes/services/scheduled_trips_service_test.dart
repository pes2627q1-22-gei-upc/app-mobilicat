import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/session_fixture.dart';
import '../scheduled_trip_samples.dart';

/// Magatzem en memòria que apunta cada escriptura.
class _MemoryStore implements ScheduledTripsStore {
  final data = <String, List<ScheduledTrip>>{};
  final saves = <(String, int)>[];

  @override
  Future<List<ScheduledTrip>> load(String userId) async =>
      List.of(data[userId] ?? const []);

  @override
  Future<void> save(String userId, List<ScheduledTrip> trips) async {
    saves.add((userId, trips.length));
    data[userId] = List.of(trips);
  }
}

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

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('add assigna un id local als trajectes nous i els desa', () async {
    final store = _MemoryStore();
    final service = ScheduledTripsService(
      session: await testSession(),
      store: store,
      clock: () => DateTime.fromMillisecondsSinceEpoch(1000),
    );
    await service.init();

    final first = await service.add(_newTrip());
    final second = await service.add(_newTrip(name: 'Altre'));

    expect(first!.id, 'local_1000_0');
    expect(second!.id, 'local_1000_1');
    expect(service.trips.map((t) => t.name), ['Nou', 'Altre']);
    expect(store.data['u1'], hasLength(2));
  });

  test('add respecta l’id si ja en té i fa servir el generador', () async {
    final service = ScheduledTripsService(
      session: await testSession(),
      store: _MemoryStore(),
      idGenerator: () => 'gen_1',
    );
    await service.init();

    final generated = await service.add(_newTrip());
    final kept = await service.add(sampleScheduledTrips().first);

    expect(generated!.id, 'gen_1');
    expect(kept!.id, 'st_1');
  });

  test('update substitueix el trajecte i remove l’esborra', () async {
    final store = _MemoryStore();
    final service = ScheduledTripsService(
      session: await testSession(),
      store: store,
    );
    await service.init();
    final saved = (await service.add(_newTrip()))!;

    await service.update(saved.copyWith(name: 'Canviat'));
    expect(service.trips.single.name, 'Canviat');
    expect(store.data['u1']!.single.name, 'Canviat');

    await service.update(_newTrip().copyWith(name: 'Desconegut'));
    expect(service.trips, hasLength(1));

    await service.remove(saved.id);
    expect(service.trips, isEmpty);
    expect(store.data['u1'], isEmpty);
  });

  test('els trajectes es conserven en tornar a crear el servei', () async {
    final store = _MemoryStore();
    final session = await testSession();
    final service = ScheduledTripsService(session: session, store: store);
    await service.init();
    await service.add(_newTrip());

    final reopened = ScheduledTripsService(session: session, store: store);
    await reopened.init();

    expect(reopened.trips.map((t) => t.name), ['Nou']);
  });

  test('persisteix de debò amb el magatzem local', () async {
    final session = await testSession();
    final first = ScheduledTripsService(session: session);
    await first.init();
    await first.add(_newTrip());

    final reopened = ScheduledTripsService(session: session);
    await reopened.init();
    expect(reopened.trips.single.name, 'Nou');
  });

  test('en canviar de compte mostra els trajectes del nou', () async {
    final store = _MemoryStore();
    final session = await testSession();
    final service = ScheduledTripsService(session: session, store: store);
    await service.init();
    await service.add(_newTrip());

    await session.signOut();
    await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'ref');
    await Future<void>.delayed(Duration.zero);
    expect(service.trips, isEmpty);
    await service.add(_newTrip(name: 'De u2'));

    await session.signOut();
    await session.signIn(accessToken: fakeJwt('u1'), refreshToken: 'ref');
    await Future<void>.delayed(Duration.zero);
    expect(service.trips.map((t) => t.name), ['Nou']);
    expect(store.data['u2']!.single.name, 'De u2');
  });

  test('sense sessió no hi ha trajectes i no es pot desar res', () async {
    final store = _MemoryStore()..data['u1'] = sampleScheduledTrips();
    final session = await testSession(signedIn: false);
    final service = ScheduledTripsService(session: session, store: store);
    await service.init();

    expect(service.trips, isEmpty);
    expect(service.canSave, isFalse);
    expect(await service.add(_newTrip()), isNull);
    expect(store.saves, isEmpty);
  });

  test('en tancar la sessió els trajectes desapareixen', () async {
    final store = _MemoryStore()..data['u1'] = sampleScheduledTrips();
    final session = await testSession();
    final service = ScheduledTripsService(session: session, store: store);
    await service.init();
    expect(service.trips, hasLength(2));

    await session.signOut();
    await Future<void>.delayed(Duration.zero);

    expect(service.trips, isEmpty);
    expect(store.data['u1'], hasLength(2));
  });

  test('avisa els oients a cada canvi', () async {
    final service = ScheduledTripsService(
      session: await testSession(),
      store: _MemoryStore(),
    );
    await service.init();
    var notified = 0;
    service.addListener(() => notified++);

    final saved = (await service.add(_newTrip()))!;
    await service.update(saved.copyWith(name: 'X'));
    await service.remove(saved.id);

    expect(notified, 3);
  });

  test('les escriptures van d’una en una i en ordre', () async {
    final store = _MemoryStore();
    final service = ScheduledTripsService(
      session: await testSession(),
      store: store,
    );
    await service.init();

    await Future.wait([
      service.add(_newTrip()),
      service.add(_newTrip(name: 'B')),
      service.add(_newTrip(name: 'C')),
    ]);

    expect(store.saves.map((s) => s.$2), [1, 2, 3]);
  });

  test('si el magatzem falla, el servei continua funcionant', () async {
    final service = ScheduledTripsService(
      session: await testSession(),
      store: _FailingStore(),
    );
    await service.init();

    final saved = await service.add(_newTrip());

    expect(saved, isNotNull);
    expect(service.trips, hasLength(1));
  });
}
