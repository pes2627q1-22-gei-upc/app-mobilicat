import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:app_mobilicat/features/home/view/map_screen.dart';
import 'package:app_mobilicat/features/home/viewmodel/recommendations_controller.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/scheduled_trips_fixture.dart';
import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/recommendations_fakes.dart';
import '../widgets/recommendation_samples.dart';

/// GPS fals que sempre dona la mateixa posició.
class _FixedGeolocator extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    return Future.value(
      Position(
        latitude: 41.387,
        longitude: 2.17,
        timestamp: DateTime(2026, 12, 14),
        accuracy: 5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
    );
  }
}

/// La pantalla principal amb recomanacions de prova (US #30): sessió
/// iniciada, backend, preferències, descartades i trajectes programats
/// falsos, i un lloc freqüent desat.
class RecommendationMapHarness {
  late final SessionService session;
  late final FakeRecommendationsApi api;
  late final FakeSettings settings;
  late final MemoryDismissals dismissals;
  late final FakeScheduledTripsApi tripsApi;
  late final ScheduledTripsService trips;
  late final RecommendationsController controller;

  /// Prepara-ho tot dins d'un test de widgets. [result] són les
  /// recomanacions que dona el backend.
  static Future<RecommendationMapHarness> create(
    WidgetTester tester, {
    List<MobilityRecommendation>? result,
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'home.frequent_places.v1': jsonEncode([
        {
          'id': 'p1',
          'label': 'Casa',
          'type': FrequentPlaceType.home.apiValue,
          'latitude': 41.4,
          'longitude': 2.2,
        },
      ]),
    });

    final harness = RecommendationMapHarness()
      ..session = (await tester.runAsync(testSession))!;
    SessionService.instance = harness.session;
    harness
      ..api = (FakeRecommendationsApi()
        ..result = result ?? [sampleRecommendation()])
      ..settings = FakeSettings()
      ..dismissals = MemoryDismissals()
      ..tripsApi = FakeScheduledTripsApi(harness.session);
    harness.trips = ScheduledTripsService(
      session: harness.session,
      api: harness.tripsApi,
      store: MemoryScheduledTripsStore(),
    );
    await harness.trips.init();
    addTearDown(harness.trips.dispose);
    harness.controller = RecommendationsController(
      api: harness.api,
      session: harness.session,
      settings: harness.settings,
      now: () => sampleNow,
      dismissals: harness.dismissals,
      scheduledTrips: harness.trips,
    );
    addTearDown(harness.controller.dispose);
    return harness;
  }

  Widget mapWidget({bool visible = true}) => MapScreen(
    visible: visible,
    recommendations: controller,
    scheduledTrips: trips,
  );

  Future<void> pumpMap(WidgetTester tester, {bool visible = true}) async {
    await tester.pumpWidget(MaterialApp(home: mapWidget(visible: visible)));
    await tester.pump();
    await tester.pump();
  }

  /// Dona la ubicació de l'usuari, perquè surti la targeta «Surt en X min».
  Future<void> locateUser(WidgetTester tester) async {
    final real = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _FixedGeolocator();
    addTearDown(() => GeolocatorPlatform.instance = real);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('hemanthraj/flutter_compass'),
      (_) async => null,
    );
    await tester.tap(find.byTooltip('Centra el mapa a la meva ubicació'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Tanca la pantalla i deixa passar els temporitzadors.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }
}
