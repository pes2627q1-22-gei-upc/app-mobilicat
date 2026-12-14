import 'dart:convert';

import 'package:app_mobilicat/features/routes/services/scheduled_trips_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../scheduled_trip_samples.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const store = LocalScheduledTripsStore();

  test('sense dades desades retorna una llista buida', () async {
    expect(await store.load('u1'), isEmpty);
  });

  test('desa i recupera els trajectes tal com eren', () async {
    final trips = sampleScheduledTrips();
    await store.save('u1', trips);

    expect(await store.load('u1'), trips);
  });

  test('desa el JSON proposat per al backend a la clau del compte', () async {
    await store.save('u1', sampleScheduledTrips());

    final prefs = await SharedPreferences.getInstance();
    expect(
      LocalScheduledTripsStore.keyFor('u1'),
      'routes.scheduled_trips.v1.u1',
    );
    final raw = jsonDecode(prefs.getString('routes.scheduled_trips.v1.u1')!);
    expect(raw, isA<List<Object?>>());
    expect((raw as List).first, containsPair('timeMode', 'ARRIVE_BY'));
  });

  test('cada compte té els seus trajectes', () async {
    await store.save('u1', sampleScheduledTrips());
    await store.save('u2', [sampleScheduledTrips().last]);

    expect(await store.load('u1'), hasLength(2));
    expect(await store.load('u2'), hasLength(1));
    expect(await store.load('u3'), isEmpty);
  });

  test('desar una llista buida els esborra', () async {
    await store.save('u1', sampleScheduledTrips());
    await store.save('u1', []);

    expect(await store.load('u1'), isEmpty);
  });

  test('ignora les dades malmeses', () async {
    SharedPreferences.setMockInitialValues({
      'routes.scheduled_trips.v1.u1': '{no és json',
      'routes.scheduled_trips.v1.u2': '{"a": 1}',
    });

    expect(await store.load('u1'), isEmpty);
    expect(await store.load('u2'), isEmpty);
  });

  test('ignora només els trajectes que no es poden llegir', () async {
    final good = sampleScheduledTrips().first.toJson();
    SharedPreferences.setMockInitialValues({
      'routes.scheduled_trips.v1.u1': jsonEncode([
        good,
        {'id': 'x'},
        'res',
      ]),
    });

    final loaded = await store.load('u1');
    expect(loaded.map((t) => t.id), ['st_1']);
  });
}
