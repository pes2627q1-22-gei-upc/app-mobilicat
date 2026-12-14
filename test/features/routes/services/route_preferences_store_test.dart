import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/route_preferences_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const store = LocalRoutePreferencesStore();

  group('LocalRoutePreferencesStore', () {
    test('sense res desat, les per defecte', () async {
      SharedPreferences.setMockInitialValues({});

      expect(await store.load(), RoutePreferences.defaults);
    });

    test('desa les preferències i les torna a llegir', () async {
      SharedPreferences.setMockInitialValues({});
      const preferences = RoutePreferences(
        priority: RoutePriority.fewestTransfers,
        allowedModes: {LegMode.subway, LegMode.rail},
        wheelchairAccessible: true,
      );

      await store.save(preferences);

      expect(await store.load(), preferences);
    });

    test('dades malmeses: les per defecte', () async {
      SharedPreferences.setMockInitialValues({
        LocalRoutePreferencesStore.storageKey: '{no és json',
      });

      expect(await store.load(), RoutePreferences.defaults);
    });
  });
}
