import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/saved_places_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const store = LocalSavedPlacesStore();
  final sagrada = PlannerPlace.address(
    label: 'la Sagrada Família, Barcelona',
    point: const LatLng(41.4036, 2.1744),
    description: 'Barri · Barcelonès',
  );
  final mapPoint = PlannerPlace.mapPoint(const LatLng(41.39, 2.17));

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('LocalSavedPlacesStore', () {
    test('starts empty', () async {
      expect(await store.loadRecents(), isEmpty);
      expect(await store.loadFavourites(), isEmpty);
    });

    test('recents survive a roundtrip in order', () async {
      await store.saveRecents([sagrada, mapPoint]);

      expect(await store.loadRecents(), [sagrada, mapPoint]);
    });

    test('favourites survive a roundtrip', () async {
      await store.saveFavourites({
        FavouriteSlot.home: sagrada,
        FavouriteSlot.work: mapPoint,
      });

      expect(await store.loadFavourites(), {
        FavouriteSlot.home: sagrada,
        FavouriteSlot.work: mapPoint,
      });
    });

    test('corrupted data is read as empty', () async {
      SharedPreferences.setMockInitialValues({
        LocalSavedPlacesStore.recentsKey: '{no és json',
        LocalSavedPlacesStore.favouritesKey: '[1, 2]',
      });

      expect(await store.loadRecents(), isEmpty);
      expect(await store.loadFavourites(), isEmpty);
    });

    test('invalid entries are skipped', () async {
      SharedPreferences.setMockInitialValues({
        LocalSavedPlacesStore.recentsKey:
            '[{"label":"Bo","lat":41.0,"lon":2.0},{"label":"","lat":1},3]',
        LocalSavedPlacesStore.favouritesKey:
            '{"home":{"label":"Bo","lat":41.0,"lon":2.0},"altre":{}}',
      });

      expect(await store.loadRecents(), hasLength(1));
      expect(await store.loadFavourites(), hasLength(1));
    });
  });
}
