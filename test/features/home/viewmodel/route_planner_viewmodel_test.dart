import 'dart:async';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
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

  late _FakeOptionsService service;
  late RoutePlannerViewModel planner;

  setUp(() {
    service = _FakeOptionsService();
    planner = RoutePlannerViewModel(optionsService: service);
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
}
