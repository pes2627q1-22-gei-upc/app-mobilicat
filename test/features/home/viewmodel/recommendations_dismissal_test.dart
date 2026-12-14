import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/services/recommendation_dismissals_store.dart';
import 'package:app_mobilicat/features/home/viewmodel/recommendations_controller.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/recommendations_fakes.dart';
import '../widgets/recommendation_samples.dart';
import 'departure_advice_fakes.dart';

/// Descartar i «ja programada» de les recomanacions (US #30, #336).
void main() {
  late SessionService session;
  late FakeRecommendationsApi api;
  late FakeSettings settings;
  late ScheduledTripsService trips;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    session = await testSession();
    api = FakeRecommendationsApi()..result = [sampleRecommendation()];
    settings = FakeSettings();
    trips = emptyTrips(session);
  });

  RecommendationsController create({SessionService? withSession}) {
    final controller = RecommendationsController(
      api: api,
      session: withSession ?? session,
      settings: settings,
      now: FakeClock(sampleNow).call,
      scheduledTrips: trips,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  Future<RecommendationsController> started({
    SessionService? withSession,
  }) async {
    final controller = create(withSession: withSession)
      ..start()
      ..setVisible(visible: true);
    await pumpEventQueue();
    return controller;
  }

  ScheduledTrip trip({
    String origin = 'Casa',
    String destination = 'Campus Nord',
    ScheduledTripTimeMode mode = ScheduledTripTimeMode.departAt,
    int minute = 8 * 60 + 30,
  }) => ScheduledTrip(
    id: '',
    name: 'Feina',
    origin: ScheduledTripPlace(name: origin),
    destination: ScheduledTripPlace(name: destination),
    timeMode: mode,
    minuteOfDay: minute,
    startDate: DateTime(2026, 12, 14),
    recurrence: ScheduledTripRecurrence.weekly,
    weekdays: const {Weekday.monday},
  );

  test('descartada, s’amaga i es manté en tornar a carregar', () async {
    final controller = await started();
    expect(controller.current, isNotNull);

    await controller.dismiss('rec_42');
    expect(controller.current, isNull);

    await controller.refresh();
    expect(controller.current, isNull);
    expect(api.calls, 2);
  });

  test('es manté en tornar a obrir l’app (nou controlador)', () async {
    await (await started()).dismiss('rec_42');

    final reopened = await started();
    expect(reopened.current, isNull);

    // Una recomanació amb un altre id sí que es mostra.
    api.result = [sampleRecommendation(id: 'rec_43')];
    await reopened.refresh();
    expect(reopened.current!.id, 'rec_43');
  });

  test('cada compte té les seves descartades', () async {
    await (await started()).dismiss('rec_42');

    final other = await testSession(userId: 'u2');
    final controller = await started(withSession: other);
    expect(controller.current, isNotNull);
  });

  test('si el compte canvia, les descartades del nou són les seves', () async {
    final controller = await started();
    await controller.dismiss('rec_42');
    expect(controller.current, isNull);

    await session.signOut();
    await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'r');
    await pumpEventQueue();
    expect(controller.current, isNotNull);
  });

  test('només es recorden les últimes 50', () async {
    const store = RecommendationDismissalsStore();
    for (var i = 0; i < 60; i++) {
      await store.add('u1', 'rec_$i');
    }
    final ids = await store.load('u1');
    expect(ids, hasLength(RecommendationDismissalsStore.maxIds));
    expect(ids.first, 'rec_10');
    expect(ids.last, 'rec_59');

    // Tornar a descartar-ne una la mou al final, sense duplicar-la.
    await store.add('u1', 'rec_10');
    final again = await store.load('u1');
    expect(again, hasLength(50));
    expect(again.last, 'rec_10');
    expect(again.first, 'rec_11');
  });

  test('si ja hi ha el trajecte programat, no es mostra', () async {
    await trips.add(trip());
    final controller = await started();
    expect(controller.current, isNull);
  });

  test('i en programar-lo mentre es mostra, s’amaga', () async {
    final controller = await started();
    expect(controller.current, isNotNull);

    await trips.add(trip());
    expect(controller.current, isNull);
  });

  test('un trajecte diferent no la ve afectada', () async {
    for (final other in [
      trip(origin: 'Feina'),
      trip(destination: 'Biblioteca'),
      trip(minute: 9 * 60),
      trip(mode: ScheduledTripTimeMode.arriveBy),
    ]) {
      await trips.add(other);
    }
    final controller = await started();
    expect(controller.current, isNotNull);
  });

  test('els noms es comparen sense majúscules ni espais', () async {
    await trips.add(trip(origin: ' casa ', destination: 'CAMPUS NORD'));
    final controller = await started();
    expect(controller.current, isNull);
  });
}
