import 'dart:convert';

import 'package:app_mobilicat/features/home/services/vehicles_api_service.dart';
import 'package:app_mobilicat/features/home/viewmodel/vehicles_viewmodel.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const _agency = 'a1';

Map<String, dynamic> _vehicle(
  String id,
  double lat,
  double lon, {
  String? routeId = 'r1',
  String? stopId = 's1',
  String? journeyId,
}) => {
  'vehicleId': id,
  'journeyId': journeyId ?? 'j-$id',
  'agencyId': _agency,
  'routeId': routeId,
  'position': {
    'type': 'Point',
    'coordinates': [lon, lat],
  },
  'bearing': null,
  'speed': null,
  'currentStopId': stopId,
  'currentStatus': 'IN_TRANSIT_TO',
  'updatedAt': '2026-11-16T13:22:03.000Z',
};

/// Backend fals: [positions] es consumeix una resposta per crida.
class _FakeBackend {
  _FakeBackend(this.positions);

  final List<List<Map<String, dynamic>>> positions;
  int vehicleCalls = 0;
  int stopCalls = 0;
  bool failVehicles = false;

  late final client = MockClient((request) async {
    final path = request.url.path;

    if (path == '/vehicles') {
      if (failVehicles) return http.Response('error', 500);
      final index = vehicleCalls.clamp(0, positions.length - 1);
      vehicleCalls++;
      return http.Response(
        jsonEncode({_agency: positions[index]}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.startsWith('/stops/')) {
      stopCalls++;
      return http.Response(
        jsonEncode({
          'stopName': 'Reina Elisenda',
          'lines': [
            {
              'routeId': 'r1',
              'routeShortName': 'L12',
              'routeType': 'SUBWAY',
              'routeColor': 0xB2AE3EFF,
            },
            {
              'routeId': 'r2',
              'routeShortName': 'S1',
              'routeType': 'RAIL',
              'routeColor': 0xF48B1EFF,
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }

    if (path.startsWith('/providers/')) {
      return http.Response(jsonEncode({'agencyName': 'FGC'}), 200);
    }

    return http.Response('not found', 404);
  });
}

VehiclesViewModel _viewModel(_FakeBackend backend, {bool enabled = true}) {
  return VehiclesViewModel(
    apiService: VehiclesApiService(client: backend.client),
    listenToAppLifecycle: false,
    clock: () => DateTime.utc(2026, 11, 16, 13, 23),
    enabled: enabled,
  );
}

final _barcelona = LatLngBounds(
  const LatLng(41.30, 2.05),
  const LatLng(41.47, 2.25),
);

void main() {
  test('refresh carrega els vehicles i descarta els invàlids', () async {
    final backend = _FakeBackend([
      [
        _vehicle('v1', 41.39, 2.12),
        _vehicle('v2', 41.40, 2.13),
        {
          ..._vehicle('v3', 0, 0),
          'position': {
            'type': 'Point',
            'coordinates': [null, null],
          },
        },
      ],
    ]);
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);

    await viewModel.refresh();

    expect(viewModel.vehicles.map((v) => v.vehicleId), ['v1', 'v2']);
    expect(viewModel.error, isNull);
    expect(viewModel.lastRefresh, isNotNull);
  });

  group('vehicles amagats per defecte', () {
    test('no es consulten ni es mostren fins que es demanen', () async {
      final backend = _FakeBackend([
        [_vehicle('v1', 41.39, 2.12)],
      ]);
      final viewModel = VehiclesViewModel(
        apiService: VehiclesApiService(client: backend.client),
        listenToAppLifecycle: false,
      );
      addTearDown(viewModel.dispose);

      expect(viewModel.enabled, isFalse);
      expect(viewModel.isActive, isFalse);

      await viewModel.refresh();
      expect(backend.vehicleCalls, 0);
      expect(viewModel.vehicles, isEmpty);
    });

    test(
      'tocar una sortida mostra només el seu vehicle i el segueix',
      () async {
        final backend = _FakeBackend([
          [
            _vehicle('v1', 41.39, 2.12, journeyId: 'trip-1'),
            _vehicle('v2', 41.40, 2.13, journeyId: 'trip-2'),
          ],
        ]);
        final viewModel = _viewModel(backend, enabled: false);
        addTearDown(viewModel.dispose);

        final vehicle = await viewModel.focusJourney('trip-2');

        expect(vehicle?.vehicleId, 'v2');
        expect(viewModel.isActive, isTrue);
        expect(viewModel.vehicles.map((v) => v.vehicleId), ['v2']);
        expect(viewModel.selectedVehicle?.vehicleId, 'v2');
        expect(viewModel.isFollowing, isTrue);

        // En tancar-ne la targeta torna a quedar tot amagat.
        viewModel.clearSelection();
        expect(viewModel.isActive, isFalse);
        expect(viewModel.vehicles, isEmpty);
      },
    );

    test('si el viatge no té vehicle en directe retorna null', () async {
      final backend = _FakeBackend([
        [_vehicle('v1', 41.39, 2.12, journeyId: 'trip-1')],
      ]);
      final viewModel = _viewModel(backend, enabled: false);
      addTearDown(viewModel.dispose);

      expect(await viewModel.focusJourney('metro-l3'), isNull);
      expect(viewModel.isActive, isFalse);
      expect(viewModel.selectedVehicle, isNull);
    });
  });

  test('en consultar una línia només en mostra els vehicles', () async {
    final backend = _FakeBackend([
      [
        _vehicle('l12', 41.39, 2.12),
        _vehicle('s1', 41.40, 2.13, routeId: 'r2'),
      ],
    ]);
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    await viewModel.refresh();

    viewModel
      ..selectVehicle(viewModel.vehicles.last)
      ..showOnlyRoute('r1');

    expect(viewModel.vehicles.map((v) => v.vehicleId), ['l12']);
    // El vehicle seleccionat no és de la línia: es deselecciona.
    expect(viewModel.selectedVehicle, isNull);

    viewModel.showOnlyRoute(null);
    expect(viewModel.vehicles, hasLength(2));
  });

  test('una línia amb diversos routeIds (Rodalies) els mostra tots', () async {
    final backend = _FakeBackend([
      [
        _vehicle('a', 41.39, 2.12, routeId: 'r4-a'),
        _vehicle('b', 41.40, 2.13, routeId: 'r4-b'),
        _vehicle('c', 41.41, 2.14, routeId: 'r3'),
      ],
    ]);
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    await viewModel.refresh();

    viewModel.showOnlyRoutes({'r4-a', 'r4-b'});
    expect(viewModel.vehicles.map((v) => v.vehicleId), ['a', 'b']);
    expect(viewModel.routeFilter, {'r4-a', 'r4-b'});

    // Un conjunt buit no filtra.
    viewModel.showOnlyRoutes({});
    expect(viewModel.vehicles, hasLength(3));
    expect(viewModel.routeFilter, isNull);
  });

  test('només conserva els vehicles de Catalunya', () async {
    final backend = _FakeBackend([
      [
        _vehicle('bcn', 41.3792, 2.1404),
        _vehicle('lleida', 41.6206, 0.6334),
        // Renfe Cercanías de fora de Catalunya.
        _vehicle('bilbao', 43.2630, -2.9350),
        _vehicle('madrid', 40.4065, -3.6895),
      ],
    ]);
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);

    await viewModel.refresh();

    expect(viewModel.vehicles.map((v) => v.vehicleId), ['bcn', 'lleida']);
  });

  test('calcula l’orientació a partir del moviment', () async {
    final backend = _FakeBackend([
      [_vehicle('v1', 41.39, 2.12)],
      // Cap al nord, ~1 km.
      [_vehicle('v1', 41.40, 2.12)],
    ]);
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);

    await viewModel.refresh();
    expect(viewModel.headingOf(viewModel.vehicles.single), isNull);

    await viewModel.refresh();
    expect(viewModel.headingOf(viewModel.vehicles.single), closeTo(0, 1));
  });

  test(
    'si falla, conserva les últimes posicions i informa de l’error',
    () async {
      final backend = _FakeBackend([
        [_vehicle('v1', 41.39, 2.12)],
      ]);
      final viewModel = _viewModel(backend);
      addTearDown(viewModel.dispose);

      await viewModel.refresh();
      backend.failVehicles = true;
      await viewModel.refresh();

      expect(viewModel.vehicles, hasLength(1));
      expect(viewModel.error, isNotNull);
    },
  );

  test('resol la línia dels vehicles visibles amb una sola parada', () async {
    final backend = _FakeBackend([
      [_vehicle('v1', 41.39, 2.12), _vehicle('v2', 41.40, 2.13, routeId: 'r2')],
    ]);
    final viewModel = _viewModel(backend)..updateViewport(_barcelona, 13);
    addTearDown(viewModel.dispose);

    await viewModel.refresh();
    // Deixa acabar les peticions de línies.
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    final [v1, v2] = viewModel.vehicles;
    expect(viewModel.lineOf(v1)?.badge, 'L12');
    expect(viewModel.lineOf(v2)?.badge, 'S1');
    expect(viewModel.stopNameOf(v1), 'Reina Elisenda');
    // Les dues línies passen per la mateixa parada: una sola petició.
    expect(backend.stopCalls, 1);
  });

  test('no mostra vehicles fora de la zona o amb poc zoom', () async {
    final backend = _FakeBackend([
      [
        _vehicle('v1', 41.39, 2.12),
        // Bilbao: fora de la zona visible.
        _vehicle('v2', 43.26, -2.93),
      ],
    ]);
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    await viewModel.refresh();

    viewModel.updateViewport(_barcelona, 13);
    expect(viewModel.visibleVehicles.map((v) => v.vehicleId), ['v1']);

    viewModel.updateViewport(_barcelona, 6);
    expect(viewModel.visibleVehicles, isEmpty);
  });

  test('carrega el nom de la parada nova del vehicle seleccionat', () async {
    final backend = _FakeBackend([
      [_vehicle('v1', 41.39, 2.12)],
      [_vehicle('v1', 41.40, 2.12, stopId: 's2')],
    ]);
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);

    await viewModel.refresh();
    viewModel.selectVehicle(viewModel.vehicles.single);
    await Future<void>.delayed(Duration.zero);
    final callsAfterSelect = backend.stopCalls;

    // El vehicle arriba a una altra parada.
    await viewModel.refresh();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(backend.stopCalls, greaterThan(callsAfterSelect));
    expect(viewModel.stopNameOf(viewModel.selectedVehicle!), 'Reina Elisenda');
  });

  test('seleccionar, seguir i amagar els vehicles', () async {
    final backend = _FakeBackend([
      [_vehicle('v1', 41.39, 2.12)],
      <Map<String, dynamic>>[],
    ]);
    final viewModel = _viewModel(backend);
    addTearDown(viewModel.dispose);
    await viewModel.refresh();

    viewModel.selectVehicle(viewModel.vehicles.single);
    await Future<void>.delayed(Duration.zero);
    expect(viewModel.selectedVehicle?.vehicleId, 'v1');

    viewModel.toggleFollowing();
    expect(viewModel.isFollowing, isTrue);

    // El vehicle deixa de circular: es tanca la selecció.
    await viewModel.refresh();
    expect(viewModel.selectedVehicle, isNull);
    expect(viewModel.isFollowing, isFalse);

    viewModel.setEnabled(enabled: false);
    expect(viewModel.enabled, isFalse);
    expect(viewModel.visibleVehicles, isEmpty);
  });
}
