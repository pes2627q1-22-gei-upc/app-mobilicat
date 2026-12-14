import 'dart:async';

import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../fixtures/quiet_stops_api.dart';

const _girona = LatLng(41.9794, 2.8214);
const _madrid = LatLng(40.4168, -3.7038);

Position _position(LatLng point) => Position(
  latitude: point.latitude,
  longitude: point.longitude,
  timestamp: DateTime(2026, 12, 13),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

/// GPS fals: la posició arriba quan el test completa [position].
class _FakeGeolocator extends GeolocatorPlatform {
  _FakeGeolocator(this.permission);

  LocationPermission permission;
  int permissionRequests = 0;
  int positionRequests = 0;
  final position = Completer<Position>();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return permission = LocationPermission.whileInUse;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    positionRequests++;
    return position.future;
  }
}

void main() {
  late GeolocatorPlatform realGeolocator;

  setUp(() => realGeolocator = GeolocatorPlatform.instance);
  tearDown(() => GeolocatorPlatform.instance = realGeolocator);

  Future<(MapViewModel, _FakeGeolocator)> openMap(
    WidgetTester tester,
    LocationPermission permission,
  ) async {
    final geolocator = _FakeGeolocator(permission);
    GeolocatorPlatform.instance = geolocator;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('hemanthraj/flutter_compass'),
      (_) async => null,
    );
    final viewModel = MapViewModel(stopsApiService: quietStopsApi());
    addTearDown(viewModel.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          mapController: viewModel.mapController,
          options: MapOptions(
            initialCenter: viewModel.defaultCenter,
            initialZoom: viewModel.defaultZoom,
            onMapEvent: viewModel.onMapEvent,
          ),
          children: const [],
        ),
      ),
    );
    return (viewModel, geolocator);
  }

  /// Deixa passar la recàrrega de parades que hi ha en moure el mapa.
  Future<void> settle(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 1));

  group('en obrir l’app', () {
    testWidgets('amb permís, el mapa va on és l’usuari', (tester) async {
      final (viewModel, geolocator) = await openMap(
        tester,
        LocationPermission.whileInUse,
      );

      unawaited(viewModel.centerOnUserAtStart());
      await tester.pump();
      expect(viewModel.isLoadingLocation, isTrue);

      geolocator.position.complete(_position(_girona));
      await settle(tester);

      expect(viewModel.userLocation, _girona);
      expect(viewModel.mapCenter, _girona);
      expect(viewModel.isLoadingLocation, isFalse);
      expect(geolocator.permissionRequests, 0);
    });

    for (final permission in [
      LocationPermission.denied,
      LocationPermission.deniedForever,
      LocationPermission.unableToDetermine,
    ]) {
      testWidgets('sense permís (${permission.name}), no el demana', (
        tester,
      ) async {
        final (viewModel, geolocator) = await openMap(tester, permission);

        await viewModel.centerOnUserAtStart();

        expect(geolocator.permissionRequests, 0);
        expect(geolocator.positionRequests, 0);
        expect(viewModel.mapCenter, viewModel.defaultCenter);
      });
    }

    testWidgets('si el mapa ja s’ha mogut, no el torna a moure', (
      tester,
    ) async {
      final (viewModel, geolocator) = await openMap(
        tester,
        LocationPermission.always,
      );
      const elsewhere = LatLng(41.1189, 1.2445);

      unawaited(viewModel.centerOnUserAtStart());
      await tester.pump();
      viewModel.mapController.move(elsewhere, 16);
      geolocator.position.complete(_position(_girona));
      await settle(tester);

      expect(viewModel.userLocation, _girona);
      expect(viewModel.mapCenter, elsewhere);
    });

    testWidgets('fora de Catalunya, el mapa es queda a Barcelona', (
      tester,
    ) async {
      final (viewModel, geolocator) = await openMap(
        tester,
        LocationPermission.whileInUse,
      );

      unawaited(viewModel.centerOnUserAtStart());
      geolocator.position.complete(_position(_madrid));
      await settle(tester);

      expect(viewModel.userLocation, _madrid);
      expect(viewModel.mapCenter, viewModel.defaultCenter);
    });
  });

  group('quan l’usuari demana la seva ubicació', () {
    testWidgets('demana el permís i hi porta el mapa, encara que sigui fora', (
      tester,
    ) async {
      final (viewModel, geolocator) = await openMap(
        tester,
        LocationPermission.denied,
      );

      unawaited(viewModel.getUserCurrentLocation());
      geolocator.position.complete(_position(_madrid));
      await settle(tester);

      expect(geolocator.permissionRequests, 1);
      expect(viewModel.mapCenter, _madrid);
    });

    testWidgets('espera la localització que ja està en curs', (tester) async {
      final (viewModel, geolocator) = await openMap(
        tester,
        LocationPermission.whileInUse,
      );

      unawaited(viewModel.centerOnUserAtStart());
      await tester.pump();
      viewModel.mapController.move(const LatLng(41.1189, 1.2445), 16);

      // Com el planificador, que en necessita la posició en acabar.
      LatLng? found;
      unawaited(
        viewModel.getUserCurrentLocation().then(
          (_) => found = viewModel.userLocation,
        ),
      );
      await tester.pump();
      expect(found, isNull);

      geolocator.position.complete(_position(_girona));
      await settle(tester);

      expect(found, _girona);
      expect(geolocator.positionRequests, 1);
      expect(viewModel.mapCenter, _girona);
    });
  });
}
