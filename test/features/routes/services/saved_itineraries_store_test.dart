import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/services/saved_itineraries_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/favourite_route_fixture.dart';
import '../fixtures/sample_itinerary.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const store = SavedItinerariesStore();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('recupera les línies, les parades i els ids per iniciar-lo', () async {
    final original = sampleItinerary(DateTime(2026, 12, 14), true);
    final itinerary = original.withLegs([
      for (final leg in original.legs)
        if (leg.mode.isTransit)
          leg.withTransitIds(
            const TransitIds(
              routeId: 'r',
              fromStopId: 'a',
              toStopId: 'b',
              intermediateStopIds: ['x'],
            ),
          )
        else
          leg,
    ]);
    final route = sampleFavourite();

    await store.save(route, itinerary);
    final loaded = (await store.load(route))!;

    expect(
      [for (final leg in loaded.legs) leg.line?.shortName],
      [for (final leg in itinerary.legs) leg.line?.shortName],
    );
    expect(loaded.startTime, itinerary.startTime);
    final ids = loaded.transitLegs.first.transitIds!;
    expect(ids.routeId, 'r');
    expect(ids.intermediateStopIds, ['x']);
    expect(loaded.legs.first.transitIds, isNull);

    await store.remove(route.favouriteRouteId);
    expect(await store.load(route), isNull);
  });

  test('unes dades malmeses són com si no hi fossin', () async {
    final route = sampleFavourite();
    for (final raw in ['no és json', '{"itinerary":"zzz"}', '[]']) {
      SharedPreferences.setMockInitialValues({
        SavedItinerariesStore.keyFor(route.favouriteRouteId): raw,
      });
      expect(await store.load(route), isNull, reason: raw);
    }
  });

  group('itineraryOnNextDay', () {
    // Dilluns 14 de desembre de 2026, de 9:00 a 9:26.
    final itinerary = sampleItinerary(DateTime(2026, 12, 14));

    DateTime startOn(Iterable<Weekday> days, DateTime now) =>
        itineraryOnNextDay(itinerary, days, now: now).startTime;

    test('avui si encara no s’ha acabat, i si no el proper dia', () {
      const weekdays = [Weekday.monday, Weekday.friday];
      expect(
        startOn(weekdays, DateTime(2026, 12, 21, 9, 10)),
        DateTime(2026, 12, 21, 9),
      );
      expect(
        startOn(weekdays, DateTime(2026, 12, 21, 10)),
        DateTime(2026, 12, 25, 9),
      );
      expect(
        startOn([Weekday.monday], DateTime(2026, 12, 21, 10)),
        DateTime(2026, 12, 28, 9),
      );
    });

    test('conserva l’hora encara que canviï l’horari d’estiu', () {
      expect(
        startOn(Weekday.values, DateTime(2027, 4, 5, 8)),
        DateTime(2027, 4, 5, 9),
      );
    });

    test('conserva la durada de tots els trams', () {
      final next = itineraryOnNextDay(
        itinerary,
        Weekday.values,
        now: DateTime(2026, 12, 20, 8),
      );
      expect(next.duration, itinerary.duration);
      expect(next.legs.length, itinerary.legs.length);
    });
  });
}
