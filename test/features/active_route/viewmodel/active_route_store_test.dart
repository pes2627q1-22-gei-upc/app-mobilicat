import 'package:app_mobilicat/features/active_route/services/active_route_api_service.dart';
import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/active_route_fixture.dart';

void main() {
  late SessionService session;
  late FakeActiveRouteBackend backend;
  late ActiveRouteStore store;

  Future<ActiveRouteStore> open() async {
    final store = backend.store(session);
    addTearDown(store.dispose);
    await store.init();
    return store;
  }

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    session = await testSession();
    backend = FakeActiveRouteBackend();
    store = await open();
  });

  test('envia només els trams de transport públic, amb els seus ids', () async {
    final itinerary = l3AndL5();
    await store.start(itinerary);

    expect(backend.lastBody?['destinationName'], 'Clínic');
    final stretches = backend.lastBody?['stretches'] as List;
    expect(stretches, hasLength(2));
    expect(stretches.first, {
      'sequence': 1,
      'lineName': 'L3',
      'routeId': 'route-L3',
      'fromStopId': 'stop-Sants',
      'toStopId': 'stop-Diagonal',
      'intermediateStopIds': ['stop-Mig'],
      'scheduledStartTime': itinerary.legs[1].scheduledStartTime!
          .toUtc()
          .toIso8601String(),
      'endTime': itinerary.legs[1].endTime.toUtc().toIso8601String(),
    });
    expect(store.isActive(itinerary), isTrue);
    expect(store.isActive(l3AndL5(line: 'L1')), isFalse);
  });

  test('desa el trajecte per a les recomanacions, si s’inicia', () async {
    final itinerary = l3AndL5();
    await store.start(itinerary);
    expect(backend.recorded, [itinerary]);

    backend.status = 503;
    await expectLater(
      store.start(l3AndL5(line: 'L1')),
      throwsA(isA<ActiveRouteException>()),
    );
    expect(backend.recorded, hasLength(1));
  });

  test('en tornar a obrir l’app, recupera l’itinerari', () async {
    final itinerary = l3AndL5();
    await store.start(itinerary);
    backend.affectations = [affectationJson()];

    final reopened = await open();
    expect(reopened.isActive(itinerary), isTrue);
    expect(reopened.route?.affectations, hasLength(1));
  });

  test('iniciada en un altre dispositiu, no en té l’itinerari', () async {
    await store.start(l3AndL5());
    SharedPreferences.setMockInitialValues({});
    final other = await open();
    expect(other.route, isNotNull);
    expect(other.route?.itinerary, isNull);
  });

  test('si el backend l’ha donat per acabada, la treu', () async {
    await store.start(l3AndL5());
    backend.id = null;
    await store.refresh();
    expect(store.route, isNull);
  });

  test('sense connexió es queda com estava, i els errors avisen', () async {
    await store.start(l3AndL5());
    backend.status = 500;
    await store.refresh();
    expect(store.route, isNotNull);
    await expectLater(store.finish(), throwsA(isA<ActiveRouteException>()));
    expect(store.route, isNotNull);

    backend.status = 200;
    await store.finish();
    expect(store.route, isNull);
  });

  test('una resposta d’abans de finalitzar no la torna a posar', () async {
    await store.start(l3AndL5());
    final late = store.refresh();
    await store.finish();
    await late;
    expect(store.route, isNull);
  });

  test(
    'busca una alternativa quan canvien els avisos o passa estona',
    () async {
      var now = DateTime(2026, 12, 14, 10);
      store = backend.store(session, clock: () => now);
      addTearDown(store.dispose);
      await store.start(l3AndL5());
      expect(backend.searches, 0);

      backend
        ..alternative = l3AndL5(line: 'L1')
        ..affectations = [affectationJson()];
      await store.refresh();
      await store.refresh();
      await pumpEventQueue();
      expect(backend.searches, 1);
      expect(store.alternative, same(backend.alternative));

      now = now.add(ActiveRouteStore.alternativeLifetime);
      await store.refresh();
      expect(backend.searches, 2);

      backend.affectations = [];
      await store.refresh();
      expect(store.alternative, isNull);
    },
  );

  test('en tancar la sessió s’oblida', () async {
    await store.start(l3AndL5());
    await session.signOut();
    expect(store.route, isNull);
    final calls = backend.calls.length;
    await store.refresh();
    expect(backend.calls, hasLength(calls));
  });

  testWidgets('consulta cada minut, i en tornar del segon pla', (tester) async {
    await store.start(l3AndL5());
    backend.calls.clear();
    await tester.pump(ActiveRouteStore.refreshInterval);
    expect(backend.calls, ['GET']);

    store.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(ActiveRouteStore.refreshInterval * 3);
    expect(backend.calls, ['GET']);

    store.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(backend.calls, ['GET', 'GET']);
    await store.finish();
  });
}
