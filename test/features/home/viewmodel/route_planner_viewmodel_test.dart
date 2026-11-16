import 'dart:async';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/route_options_service.dart';
import 'package:app_mobilicat/features/home/viewmodel/route_planner_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _FakeOptionsService implements RouteOptionsService {
  final calls = <(LatLng, LatLng)>[];
  Completer<List<RouteOption>>? pending;
  Exception? error;

  @override
  Future<List<RouteOption>> fetchOptions({
    required LatLng origin,
    required LatLng destination,
  }) async {
    calls.add((origin, destination));
    if (error != null) throw error!;
    if (pending != null) return await pending!.future;
    return const [
      RouteOption(mode: TravelMode.walk, duration: Duration(minutes: 5)),
    ];
  }
}

class _FakeGeocoder implements GeocoderService {
  final queries = <String>[];
  final results = <String, List<PlannerPlace>>{};
  final pending = <String, Completer<List<PlannerPlace>>>{};
  Exception? error;

  @override
  Future<List<PlannerPlace>> autocomplete(String text) async {
    queries.add(text);
    if (error != null) throw error!;
    if (pending[text] case final completer?) return await completer.future;
    return results[text] ?? const [];
  }

  @override
  void dispose() {}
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
  late RoutePlannerViewModel planner;

  setUp(() {
    service = _FakeOptionsService();
    geocoder = _FakeGeocoder();
    planner = RoutePlannerViewModel(
      optionsService: service,
      geocoder: geocoder,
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

    test('travelTime converts distance and speed into a duration', () {
      expect(
        EstimatedRouteOptionsService.travelTime(1200, 4.8),
        const Duration(minutes: 15),
      );
    });
  });

  group('Cerca predictiva (geocodificador ICGC)', () {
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
