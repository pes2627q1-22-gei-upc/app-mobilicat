import 'dart:async';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/route_options_service.dart';
import 'package:app_mobilicat/features/home/services/saved_places_store.dart';
import 'package:app_mobilicat/features/home/services/trip_history_service.dart';
import 'package:app_mobilicat/features/home/viewmodel/route_planner_viewmodel.dart';
import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/route_preferences_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _FakeOptionsService implements RouteOptionsService {
  final calls = <(LatLng, LatLng)>[];
  final preferencesUsed = <RoutePreferences>[];
  final targetsUsed = <DateTime?>[];
  Completer<List<RouteOption>>? pending;
  Exception? error;

  @override
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
    RoutePreferences preferences = RoutePreferences.defaults,
    DateTime? targetArrival,
  }) async {
    calls.add((origin, destination));
    preferencesUsed.add(preferences);
    targetsUsed.add(targetArrival);
    if (error != null) throw error!;
    if (pending != null) return await pending!.future;
    return const [
      RouteOption(mode: TravelMode.walk, duration: Duration(minutes: 5)),
    ];
  }
}

class _FakeTripHistory extends Fake implements TripHistoryService {
  final searches = <(String, String, DateTime?)>[];

  @override
  Future<void> recordSearch(
    PlannerPlace origin,
    PlannerPlace destination, {
    DateTime? arriveBy,
  }) async => searches.add((origin.label, destination.label, arriveBy));
}

class _FakeGeocoder implements GeocoderService {
  final queries = <String>[];
  final nearUsed = <LatLng?>[];
  final results = <String, List<PlannerPlace>>{};
  final pending = <String, Completer<List<PlannerPlace>>>{};
  Exception? error;

  @override
  Future<PlaceSearchResult> autocomplete(String text, {LatLng? near}) async {
    queries.add(text);
    nearUsed.add(near);
    if (error != null) throw error!;
    final places = pending[text] != null
        ? await pending[text]!.future
        : results[text] ?? const [];
    return PlaceSearchResult(places, attribution: '© ICGC');
  }

  @override
  void dispose() {}
}

class _FakeSavedPlacesStore implements SavedPlacesStore {
  List<PlannerPlace> recents = [];
  Map<FavouriteSlot, PlannerPlace> favourites = {};
  int recentsSaves = 0;
  int favouritesSaves = 0;

  @override
  Future<List<PlannerPlace>> loadRecents() async => recents;

  @override
  Future<void> saveRecents(List<PlannerPlace> places) async {
    recents = places;
    recentsSaves++;
  }

  @override
  Future<Map<FavouriteSlot, PlannerPlace>> loadFavourites() async => favourites;

  @override
  Future<void> saveFavourites(Map<FavouriteSlot, PlannerPlace> value) async {
    favourites = value;
    favouritesSaves++;
  }
}

class _FakePreferencesStore implements RoutePreferencesStore {
  RoutePreferences saved = RoutePreferences.defaults;
  Completer<RoutePreferences>? pending;
  int saves = 0;

  /// Preferències que arriben del compte.
  final account = StreamController<RoutePreferences>.broadcast();

  @override
  Stream<RoutePreferences> get changes => account.stream;

  @override
  Future<RoutePreferences> load() async {
    if (pending != null) return await pending!.future;
    return saved;
  }

  @override
  Future<void> save(RoutePreferences preferences) async {
    saved = preferences;
    saves++;
  }
}

/// Deixa passar l'espera entre tecles i la resposta del geocodificador.
Future<void> _waitForSearch() {
  return Future<void>.delayed(
    RoutePlannerViewModel.placeSearchDelay + const Duration(milliseconds: 50),
  );
}

Stop _stop(String id, String name, {List<String> lines = const []}) {
  return Stop(
    id: id,
    name: name,
    latitude: 41.39,
    longitude: 2.17,
    lines: lines,
  );
}

void main() {
  const here = LatLng(41.3870, 2.1700);
  const there = LatLng(41.4036, 2.1744);
  final stopPlace = PlannerPlace.stop(_stop('1', 'Diagonal'));

  final sagrada = PlannerPlace.address(
    label: 'la Sagrada Família, Barcelona',
    point: there,
    description: 'Barri · Barcelonès',
  );

  late _FakeOptionsService service;
  late _FakeGeocoder geocoder;
  late _FakeSavedPlacesStore store;
  late _FakePreferencesStore preferencesStore;
  late _FakeTripHistory history;
  late RoutePlannerViewModel planner;

  setUp(() {
    history = _FakeTripHistory();
    service = _FakeOptionsService();
    geocoder = _FakeGeocoder();
    store = _FakeSavedPlacesStore();
    preferencesStore = _FakePreferencesStore();
    planner = RoutePlannerViewModel(
      optionsService: service,
      geocoder: geocoder,
      savedPlaces: store,
      preferencesStore: preferencesStore,
      tripHistory: history,
    );
  });

  tearDown(() => planner.dispose());

  group('RoutePlannerViewModel', () {
    test('open uses the current location as origin and edits destination', () {
      planner.open(currentLocation: here);

      expect(planner.isOpen, isTrue);
      expect(planner.origin, PlannerPlace.currentLocation(here));
      expect(planner.origin!.label, 'La teva ubicació');
      expect(planner.destination, isNull);
      expect(planner.editingField, PlannerField.destination);
      expect(planner.showsOptions, isFalse);
    });

    test('origin arrives later when the GPS position was unknown', () {
      planner
        ..open()
        ..updateCurrentLocation(here);

      expect(planner.origin, PlannerPlace.currentLocation(here));
    });

    test('a GPS update does not replace an origin the user chose', () {
      planner
        ..open(currentLocation: here)
        ..startEditing(PlannerField.origin)
        ..selectPlace(stopPlace)
        ..updateCurrentLocation(there);

      expect(planner.origin, stopPlace);
    });

    test('records the search once it has its options', () async {
      planner.open(currentLocation: here);
      await pumpEventQueue();
      expect(history.searches, isEmpty);

      planner.selectPlace(stopPlace);
      await pumpEventQueue();
      expect(history.searches, [('La teva ubicació', 'Diagonal', null)]);

      final target = DateTime(2026, 12, 14, 9);
      planner.setTargetArrival(target);
      await pumpEventQueue();
      expect(history.searches.last.$3, target);
    });

    test('does not record a search that failed', () async {
      service.error = Exception('sense connexió');
      planner
        ..open(currentLocation: here)
        ..selectPlace(stopPlace);
      await pumpEventQueue();

      expect(history.searches, isEmpty);
    });

    test('choosing a destination shows the options automatically', () async {
      planner
        ..open(currentLocation: here)
        ..selectPlace(stopPlace);
      await pumpEventQueue();

      expect(planner.destination, stopPlace);
      expect(planner.editingField, isNull);
      expect(planner.showsOptions, isTrue);
      expect(planner.isLoadingOptions, isFalse);
      expect(planner.options, hasLength(1));
      expect(service.calls.single, (here, stopPlace.point));
    });

    test('the origin can be edited after the options are shown', () async {
      planner
        ..open(currentLocation: here)
        ..selectPlace(stopPlace)
        ..startEditing(PlannerField.origin);

      expect(planner.showsOptions, isFalse);

      planner.selectPlace(PlannerPlace.mapPoint(there));
      await pumpEventQueue();

      expect(planner.origin!.kind, PlaceKind.mapPoint);
      expect(planner.destination, stopPlace);
      expect(planner.showsOptions, isTrue);
      expect(service.calls.last, (there, stopPlace.point));
    });

    test('pick on map sets the field being edited', () async {
      planner
        ..open(currentLocation: here)
        ..startEditing(PlannerField.origin)
        ..startPickingOnMap();

      expect(planner.isPickingOnMap, isTrue);
      expect(planner.pickingField, PlannerField.origin);
      expect(planner.editingField, isNull);
      expect(planner.showsOptions, isFalse);

      planner.confirmMapPick(there);
      await pumpEventQueue();

      expect(planner.isPickingOnMap, isFalse);
      expect(planner.origin, PlannerPlace.mapPoint(there));
    });

    test('after choosing one end, it asks for the missing one', () async {
      planner
        ..open()
        ..startPickingOnMap(PlannerField.origin)
        ..confirmMapPick(here);

      // Falta el destí: s'hi posa el cursor automàticament.
      expect(planner.editingField, PlannerField.destination);
      expect(planner.showsOptions, isFalse);

      planner
        ..close()
        ..open()
        ..selectPlace(stopPlace);

      // Sense GPS, després del destí es demana l'origen.
      expect(planner.editingField, PlannerField.origin);

      planner.selectPlace(PlannerPlace.mapPoint(there));
      await pumpEventQueue();

      expect(planner.editingField, isNull);
      expect(planner.showsOptions, isTrue);
    });

    test('cancelling a map pick keeps the previous places', () {
      planner
        ..open(currentLocation: here)
        ..startPickingOnMap(PlannerField.origin)
        ..cancelMapPick();

      expect(planner.isPickingOnMap, isFalse);
      expect(planner.origin, PlannerPlace.currentLocation(here));
    });

    test('openWithDestination goes straight to the options', () async {
      planner.openWithDestination(
        PlannerPlace.mapPoint(there),
        currentLocation: here,
      );
      await pumpEventQueue();

      expect(planner.showsOptions, isTrue);
      expect(planner.options, isNotEmpty);
    });

    test('openWithRoute opens with both ends and calculates options', () async {
      final origin = PlannerPlace.address(label: 'Casa', point: here);
      final destination = PlannerPlace.address(label: 'Feina', point: there);

      planner.openWithRoute(origin, destination);
      await pumpEventQueue();

      expect(planner.isOpen, isTrue);
      expect(planner.origin, origin);
      expect(planner.destination, destination);
      expect(planner.editingField, isNull);
      expect(planner.showsOptions, isTrue);
      expect(planner.options, isNotEmpty);
      expect(service.calls.last, (here, there));
    });

    test('swap exchanges origin and destination', () async {
      planner
        ..open(currentLocation: here)
        ..selectPlace(stopPlace)
        ..swap();
      await pumpEventQueue();

      expect(planner.origin, stopPlace);
      expect(planner.destination, PlannerPlace.currentLocation(here));
      expect(service.calls.last, (stopPlace.point, here));
    });

    test('swapAndWait dona les opcions del trajecte girat', () async {
      planner
        ..open(currentLocation: here)
        ..selectPlace(stopPlace);
      await pumpEventQueue();

      final slow = Completer<List<RouteOption>>();
      service.pending = slow;
      final swapped = planner.swapAndWait();
      slow.complete(const [
        RouteOption(mode: TravelMode.bike, duration: Duration(minutes: 1)),
      ]);

      expect((await swapped).single.mode, TravelMode.bike);
      expect(service.calls.last, (stopPlace.point, here));
      expect(planner.origin, stopPlace);
    });

    test('close forgets everything', () async {
      planner
        ..open(currentLocation: here)
        ..selectPlace(stopPlace);
      await pumpEventQueue();
      planner.close();

      expect(planner.isOpen, isFalse);
      expect(planner.origin, isNull);
      expect(planner.destination, isNull);
      expect(planner.options, isEmpty);
    });

    test('a slow, outdated answer does not overwrite a newer one', () async {
      final slow = Completer<List<RouteOption>>();
      service.pending = slow;
      planner
        ..open(currentLocation: here)
        ..selectPlace(stopPlace);

      service.pending = null;
      planner.swap();
      await pumpEventQueue();
      expect(planner.options.single.mode, TravelMode.walk);

      // Arriba tard la resposta de la primera petició: s'ha d'ignorar.
      slow.complete(const [
        RouteOption(mode: TravelMode.bike, duration: Duration(minutes: 1)),
      ]);
      await pumpEventQueue();
      expect(planner.options.single.mode, TravelMode.walk);
      expect(planner.isLoadingOptions, isFalse);
    });

    test(
      'shows an error message when the options cannot be computed',
      () async {
        service.error = Exception('server down');
        planner
          ..open(currentLocation: here)
          ..selectPlace(stopPlace);
        await pumpEventQueue();

        expect(planner.options, isEmpty);
        expect(planner.optionsError, RoutePlannerViewModel.optionsErrorMessage);
        expect(planner.isLoadingOptions, isFalse);
      },
    );

    test('stopSuggestions matches stop names and lines', () {
      final stops = [
        _stop('1', 'Diagonal', lines: ['L3', 'L5']),
        _stop('2', 'Passeig de Gràcia', lines: ['L2']),
        _stop('3', 'Sants Estació', lines: ['R2']),
      ];
      planner.open(currentLocation: here);

      expect(planner.stopSuggestions(stops), isEmpty);

      planner.updateQuery('gràcia');
      expect(planner.stopSuggestions(stops).single.id, '2');

      planner.updateQuery('l5');
      expect(planner.stopSuggestions(stops).single.id, '1');
    });
  });

  group('Historial i preferits (#84)', () {
    PlannerPlace place(int i) =>
        PlannerPlace.address(label: 'Lloc $i', point: LatLng(41 + i / 100, 2));

    /// Tria el lloc com a destí.
    void choose(PlannerPlace value) {
      planner
        ..startEditing(PlannerField.destination)
        ..selectPlace(value);
    }

    setUp(() => planner.open(currentLocation: here));

    test('records chosen places newest first', () {
      choose(place(1));
      choose(place(2));

      expect(planner.recentPlaces, [place(2), place(1)]);
    });

    test('does not repeat a place: it moves to the top', () {
      choose(place(1));
      choose(place(2));
      choose(place(1));

      expect(planner.recentPlaces, [place(1), place(2)]);
    });

    test('keeps only the last 10 places', () {
      for (var i = 0; i < 12; i++) {
        choose(place(i));
      }

      expect(planner.recentPlaces, hasLength(10));
      expect(planner.recentPlaces.first, place(11));
      expect(planner.recentPlaces.last, place(2));
    });

    test('does not record the current location', () {
      planner
        ..startEditing(PlannerField.origin)
        ..selectPlace(PlannerPlace.currentLocation(here));

      expect(planner.recentPlaces, isEmpty);
      expect(store.recentsSaves, 0);
    });

    test('records stops and map points', () {
      choose(stopPlace);
      planner
        ..startEditing(PlannerField.origin)
        ..startPickingOnMap()
        ..confirmMapPick(there);

      expect(planner.recentPlaces, [PlannerPlace.mapPoint(there), stopPlace]);
    });

    test('removeRecent deletes it and persists', () {
      choose(place(1));
      choose(place(2));
      planner.removeRecent(place(1));

      expect(planner.recentPlaces, [place(2)]);
      expect(store.recents, [place(2)]);
    });

    test('persists the recents every time they change', () {
      choose(place(1));

      expect(store.recents, [place(1)]);
      expect(store.recentsSaves, 1);
    });

    test('loads the saved places at startup', () async {
      final saved = _FakeSavedPlacesStore()
        ..recents = [place(5)]
        ..favourites = {FavouriteSlot.home: place(7)};
      final loaded = RoutePlannerViewModel(
        optionsService: service,
        geocoder: geocoder,
        savedPlaces: saved,
        preferencesStore: _FakePreferencesStore(),
      );
      addTearDown(loaded.dispose);
      var notified = 0;
      loaded.addListener(() => notified++);
      await pumpEventQueue();

      expect(loaded.recentPlaces, [place(5)]);
      expect(loaded.favourites, {FavouriteSlot.home: place(7)});
      expect(notified, greaterThan(0));
    });

    test('ignores the loaded places after dispose', () async {
      final loaded = RoutePlannerViewModel(
        optionsService: service,
        geocoder: geocoder,
        savedPlaces: _FakeSavedPlacesStore()..recents = [place(5)],
        preferencesStore: _FakePreferencesStore(),
      )..dispose();
      await pumpEventQueue();

      expect(loaded.recentPlaces, isEmpty);
    });

    test('a saved favourite is assigned with its name and real address', () {
      planner
        ..selectFavourite(FavouriteSlot.home)
        ..selectPlace(place(1))
        ..startEditing(PlannerField.destination)
        ..selectFavourite(FavouriteSlot.home);

      expect(planner.destination!.label, 'Casa');
      expect(planner.destination!.description, 'Lloc 1');
      expect(planner.destination!.point, place(1).point);
    });

    test('using a saved favourite does not record it', () async {
      planner
        ..selectFavourite(FavouriteSlot.work)
        ..selectPlace(place(1))
        ..startEditing(PlannerField.destination)
        ..selectFavourite(FavouriteSlot.work);
      await pumpEventQueue();

      expect(planner.recentPlaces, isEmpty);
      expect(store.recentsSaves, 0);
    });

    test('an unsaved favourite starts setting mode', () {
      planner.selectFavourite(FavouriteSlot.university);

      expect(planner.favouriteBeingSet, FavouriteSlot.university);
      expect(planner.destination, isNull);
    });

    test('the next place chosen is saved as the favourite and assigned', () {
      planner
        ..selectFavourite(FavouriteSlot.home)
        ..selectPlace(place(1));

      expect(planner.favouriteBeingSet, isNull);
      expect(planner.favourites, {FavouriteSlot.home: place(1)});
      expect(store.favourites, {FavouriteSlot.home: place(1)});
      expect(planner.destination!.label, 'Casa');
      expect(planner.destination!.description, 'Lloc 1');
      expect(planner.recentPlaces, isEmpty);
    });

    test('setting a favourite survives the map pick', () {
      planner
        ..selectFavourite(FavouriteSlot.work)
        ..startPickingOnMap();

      expect(planner.favouriteBeingSet, FavouriteSlot.work);

      planner.confirmMapPick(there);

      expect(planner.favouriteBeingSet, isNull);
      expect(
        planner.favourites[FavouriteSlot.work],
        PlannerPlace.mapPoint(there),
      );
      expect(planner.destination!.label, 'Feina');
    });

    test('the current location is saved as a fixed point', () {
      planner
        ..startEditing(PlannerField.origin)
        ..selectFavourite(FavouriteSlot.home)
        ..selectPlace(PlannerPlace.currentLocation(there));

      expect(
        planner.favourites[FavouriteSlot.home],
        PlannerPlace.mapPoint(there),
      );
      expect(planner.origin!.kind, PlaceKind.mapPoint);
    });

    test('a saved favourite can be changed', () {
      planner
        ..selectFavourite(FavouriteSlot.home)
        ..selectPlace(place(1))
        ..startEditing(PlannerField.destination)
        ..startSettingFavourite(FavouriteSlot.home)
        ..selectPlace(place(2));

      expect(planner.favourites[FavouriteSlot.home], place(2));
      expect(store.favouritesSaves, 2);
    });

    test('stopEditing, cancelling and close leave the setting mode', () {
      planner
        ..selectFavourite(FavouriteSlot.home)
        ..stopEditing();
      expect(planner.favouriteBeingSet, isNull);

      planner
        ..startEditing(PlannerField.destination)
        ..selectFavourite(FavouriteSlot.home)
        ..startPickingOnMap()
        ..cancelMapPick();
      expect(planner.favouriteBeingSet, isNull);

      planner
        ..startEditing(PlannerField.destination)
        ..selectFavourite(FavouriteSlot.home)
        ..close();
      expect(planner.favouriteBeingSet, isNull);
    });
  });

  group('preferències de ruta (US #24)', () {
    const fewerTransfers = RoutePreferences(
      priority: RoutePriority.fewestTransfers,
    );

    test('per defecte, la ruta més ràpida amb tots els mitjans', () {
      expect(planner.preferences, RoutePreferences.defaults);
    });

    test('carrega les preferències desades en obrir-lo', () async {
      final saved = _FakePreferencesStore()..saved = fewerTransfers;
      final loaded = RoutePlannerViewModel(
        optionsService: service,
        geocoder: geocoder,
        savedPlaces: store,
        preferencesStore: saved,
      );
      addTearDown(loaded.dispose);
      await pumpEventQueue();

      expect(loaded.preferences, fewerTransfers);
    });

    test('calcula les opcions amb les preferències actuals', () async {
      await pumpEventQueue();
      planner
        ..updatePreferences(fewerTransfers)
        ..openWithRoute(stopPlace, sagrada);
      await pumpEventQueue();

      expect(service.preferencesUsed.last, fewerTransfers);
    });

    test('canviar-les les desa i torna a calcular el trajecte', () async {
      planner.openWithRoute(stopPlace, sagrada);
      await pumpEventQueue();
      final callsBefore = service.calls.length;

      const onlyMetro = RoutePreferences(allowedModes: {LegMode.subway});
      planner.updatePreferences(onlyMetro);
      await pumpEventQueue();

      expect(planner.preferences, onlyMetro);
      expect(preferencesStore.saved, onlyMetro);
      expect(preferencesStore.saves, 1);
      expect(service.calls.length, callsBefore + 1);
      expect(service.preferencesUsed.last, onlyMetro);
    });

    test('les mateixes preferències no tornen a calcular res', () async {
      planner.openWithRoute(stopPlace, sagrada);
      await pumpEventQueue();
      final callsBefore = service.calls.length;

      planner.updatePreferences(RoutePreferences.defaults);
      await pumpEventQueue();

      expect(service.calls.length, callsBefore);
      expect(preferencesStore.saves, 0);
    });

    test('el que es tria abans de llegir les desades té prioritat', () async {
      final slow = _FakePreferencesStore()
        ..pending = Completer<RoutePreferences>();
      final loaded = RoutePlannerViewModel(
        optionsService: service,
        geocoder: geocoder,
        savedPlaces: store,
        preferencesStore: slow,
      );
      addTearDown(loaded.dispose);

      const chosen = RoutePreferences(wheelchairAccessible: true);
      loaded.updatePreferences(chosen);
      slow.pending!.complete(fewerTransfers);
      await pumpEventQueue();

      expect(loaded.preferences, chosen);
    });

    test('les del compte recalculen el trajecte sense desar-se', () async {
      planner.openWithRoute(stopPlace, sagrada);
      await pumpEventQueue();

      preferencesStore.account.add(fewerTransfers);
      await pumpEventQueue();

      expect(planner.preferences, fewerTransfers);
      expect(service.preferencesUsed.last, fewerTransfers);
      expect(preferencesStore.saves, 0);
    });

    test('les del compte tenen prioritat sobre les del dispositiu', () async {
      final slow = _FakePreferencesStore()
        ..pending = Completer<RoutePreferences>();
      final loaded = RoutePlannerViewModel(
        optionsService: service,
        geocoder: geocoder,
        savedPlaces: store,
        preferencesStore: slow,
      );
      addTearDown(loaded.dispose);

      slow.account.add(fewerTransfers);
      await pumpEventQueue();
      slow.pending!.complete(const RoutePreferences(useOwnBike: true));
      await pumpEventQueue();

      expect(loaded.preferences, fewerTransfers);
    });

    test('un cop tancat, ja no escolta les del compte', () async {
      final closed = _FakePreferencesStore();
      RoutePlannerViewModel(
        optionsService: service,
        geocoder: geocoder,
        savedPlaces: store,
        preferencesStore: closed,
      ).dispose();
      await pumpEventQueue();

      expect(closed.account.hasListener, isFalse);
    });
  });

  group('hora d’arribada (US #29)', () {
    final target = DateTime(2026, 12, 14, 9);

    test('en posar-la o treure-la es tornen a calcular les opcions', () async {
      planner.openWithRoute(PlannerPlace.mapPoint(here), sagrada);
      await pumpEventQueue();
      expect(service.targetsUsed.last, isNull);

      planner.setTargetArrival(target);
      await pumpEventQueue();
      expect(planner.targetArrival, target);
      expect(service.targetsUsed.last, target);

      final calls = service.calls.length;
      planner.setTargetArrival(target);
      expect(service.calls, hasLength(calls));

      planner.setTargetArrival(null);
      await pumpEventQueue();
      expect(service.calls, hasLength(calls + 1));
      expect(service.targetsUsed.last, isNull);
    });

    test('es conserva en canviar el trajecte i s’oblida en tancar', () async {
      planner
        ..openWithRoute(PlannerPlace.mapPoint(here), sagrada)
        ..setTargetArrival(target)
        ..swap();
      await pumpEventQueue();
      expect(service.targetsUsed.last, target);

      planner.close();
      expect(planner.targetArrival, isNull);
    });

    test('una hora passada fa poc és d’avui; si no, de demà', () {
      final now = DateTime(2026, 12, 31, 12);
      DateTime at(int hour, [int minute = 0]) =>
          RoutePlannerViewModel.targetAt(hour, minute, now: now);
      expect(at(13), DateTime(2026, 12, 31, 13));
      expect(at(9), DateTime(2026, 12, 31, 9));
      expect(at(8, 59), DateTime(2027, 1, 1, 8, 59));
      expect(
        RoutePlannerViewModel.targetAt(
          0,
          20,
          now: DateTime(2026, 12, 31, 23, 50),
        ),
        DateTime(2027, 1, 1, 0, 20),
      );
    });
  });

  group('EstimatedRouteOptionsService', () {
    test(
      'returns transit as unavailable and estimates walk and bike',
      () async {
        final options = await const EstimatedRouteOptionsService().fetchOptions(
          origin: here,
          destination: there,
        );

        final transit = options.firstWhere((o) => o.mode == TravelMode.transit);
        final walk = options.firstWhere((o) => o.mode == TravelMode.walk);
        final bike = options.firstWhere((o) => o.mode == TravelMode.bike);

        expect(transit.isAvailable, isFalse);
        expect(transit.unavailableReason, isNotNull);

        // ~1,87 km en línia recta × 1,3 ≈ 2,4 km.
        expect(walk.distanceMeters, closeTo(2430, 60));
        expect(walk.isEstimate, isTrue);
        expect(walk.duration!.inMinutes, inInclusiveRange(28, 32));
        expect(bike.duration! < walk.duration!, isTrue);
      },
    );

    test('fills departure and arrival times from the injected clock', () async {
      final fixed = DateTime(2026, 1, 1, 8, 15);
      final options = await EstimatedRouteOptionsService(now: () => fixed)
          .fetchOptions(origin: here, destination: there);

      final transit = options.firstWhere((o) => o.mode == TravelMode.transit);
      expect(transit.departureTime, isNull);
      expect(transit.arrivalTime, isNull);

      for (final o in options.where((o) => o.isAvailable)) {
        expect(o.departureTime, fixed);
        expect(o.arrivalTime, fixed.add(o.duration!));
      }
    });

    test('diu si s’arriba a l’hora només si se’n demana una', () async {
      final fixed = DateTime(2026, 1, 1, 8);
      final service = EstimatedRouteOptionsService(now: () => fixed);
      final without = await service.fetchOptions(
        origin: here,
        destination: there,
      );
      expect(without.every((o) => o.arrivalEstimate == null), isTrue);

      // A peu són uns 30 min i en bici, uns 10.
      final options = await service.fetchOptions(
        origin: here,
        destination: there,
        targetArrival: DateTime(2026, 1, 1, 8, 20),
      );
      ArrivalLevel? levelOf(TravelMode mode) =>
          options.firstWhere((o) => o.mode == mode).arrivalEstimate?.level;
      expect(levelOf(TravelMode.transit), isNull);
      expect(levelOf(TravelMode.walk), ArrivalLevel.late);
      expect(levelOf(TravelMode.bike), ArrivalLevel.onTime);
    });

    test('travelTime converts distance and speed into a duration', () {
      expect(
        EstimatedRouteOptionsService.travelTime(1200, 4.8),
        const Duration(minutes: 15),
      );
    });
  });

  group('Cerca predictiva (geocodificador)', () {
    test('suggests real places once the user stops typing', () async {
      geocoder.results['sagrada'] = [sagrada];
      planner
        ..open(currentLocation: here)
        ..updateQuery('s')
        ..updateQuery('sa')
        ..updateQuery('sag')
        ..updateQuery('sagrada');

      expect(planner.isSearchingPlaces, isTrue);
      await _waitForSearch();

      // Només una petició, amb el text final.
      expect(geocoder.queries, ['sagrada']);
      expect(planner.placeSuggestions, [sagrada]);
      expect(planner.isSearchingPlaces, isFalse);
    });

    test('does not search texts shorter than the minimum', () async {
      planner
        ..open(currentLocation: here)
        ..updateQuery('sa');
      await _waitForSearch();

      expect(geocoder.queries, isEmpty);
      expect(planner.isSearchingPlaces, isFalse);
    });

    test('ignores answers for an outdated text', () async {
      final slow = Completer<List<PlannerPlace>>();
      geocoder.pending['sagr'] = slow;
      geocoder.results['sagrada'] = [sagrada];

      planner
        ..open(currentLocation: here)
        ..updateQuery('sagr');
      await _waitForSearch();
      planner.updateQuery('sagrada');
      await _waitForSearch();

      slow.complete([PlannerPlace.address(label: 'Antic', point: here)]);
      await Future<void>.delayed(Duration.zero);

      expect(planner.placeSuggestions, [sagrada]);
    });

    test('ignores the answer when the text has been erased', () async {
      final slow = Completer<List<PlannerPlace>>();
      geocoder.pending['sagrada'] = slow;

      planner
        ..open(currentLocation: here)
        ..updateQuery('sagrada');
      await _waitForSearch();
      planner.updateQuery('');
      slow.complete([sagrada]);
      await Future<void>.delayed(Duration.zero);

      expect(planner.placeSuggestions, isEmpty);
      expect(planner.placeAttribution, isNull);
      expect(planner.isSearchingPlaces, isFalse);
    });

    test('opening from a stop forgets the previous search', () async {
      geocoder.results['sagrada'] = [sagrada];
      planner
        ..open(currentLocation: here)
        ..updateQuery('sagrada');
      await _waitForSearch();

      planner.openWithOrigin(stopPlace);

      expect(planner.placeSuggestions, isEmpty);
    });

    test('keeps the source of the results to show it', () async {
      geocoder.results['sagrada'] = [sagrada];
      planner
        ..open(currentLocation: here)
        ..updateQuery('sagrada');
      expect(planner.placeAttribution, isNull);
      await _waitForSearch();

      expect(planner.placeAttribution, '© ICGC');

      planner.selectPlace(sagrada);
      expect(planner.placeAttribution, isNull);
    });

    test('searches near the user, or near the map centre without it', () async {
      const mapCenter = LatLng(41.98, 2.82);
      LatLng? userLocation;
      final nearby = RoutePlannerViewModel(
        optionsService: service,
        geocoder: geocoder,
        savedPlaces: store,
        preferencesStore: preferencesStore,
        userLocation: () => userLocation,
        mapCenter: () => mapCenter,
      );
      addTearDown(nearby.dispose);

      nearby
        ..open()
        ..updateQuery('sagrada');
      await _waitForSearch();
      expect(geocoder.nearUsed, [mapCenter]);
      expect(nearby.distancesFromUser, isFalse);

      // La ubicació es llegeix a cada cerca: pot arribar més tard.
      userLocation = here;
      nearby.updateQuery('sagrada f');
      await _waitForSearch();
      expect(geocoder.nearUsed, [mapCenter, here]);
      expect(nearby.distancesFromUser, isTrue);
    });

    test('searches without a point when there is none', () async {
      planner
        ..open(currentLocation: here)
        ..updateQuery('sagrada');
      await _waitForSearch();

      expect(geocoder.nearUsed, [null]);
    });

    test('shows an error message when the geocoder fails', () async {
      geocoder.error = Exception('sense xarxa');
      planner
        ..open(currentLocation: here)
        ..updateQuery('sagrada');
      await _waitForSearch();

      expect(
        planner.placeSearchError,
        RoutePlannerViewModel.placeSearchErrorMessage,
      );
      expect(planner.placeSuggestions, isEmpty);
    });

    test('a searched destination plus the current location is a route', () {
      planner
        ..open(currentLocation: here)
        ..selectPlace(sagrada);

      expect(planner.origin, PlannerPlace.currentLocation(here));
      expect(planner.destination, sagrada);
      expect(planner.showsOptions, isTrue);
      expect(service.calls.last, (here, there));
    });

    test('a searched origin replaces the current location', () {
      final origin = PlannerPlace.address(label: 'Girona', point: here);
      planner
        ..open(currentLocation: const LatLng(41, 2))
        ..selectPlace(sagrada)
        ..startEditing(PlannerField.origin)
        ..selectPlace(origin);

      expect(planner.origin, origin);
      expect(planner.destination, sagrada);
      expect(service.calls.last, (here, there));
    });

    test('choosing a place clears the suggestions', () async {
      geocoder.results['sagrada'] = [sagrada];
      planner
        ..open(currentLocation: here)
        ..updateQuery('sagrada');
      await _waitForSearch();

      planner.selectPlace(sagrada);

      expect(planner.placeSuggestions, isEmpty);
      expect(planner.query, isEmpty);
    });
  });
}
