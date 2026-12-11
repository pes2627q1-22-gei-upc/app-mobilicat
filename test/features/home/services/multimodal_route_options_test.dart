import 'dart:convert';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/bike_stations_api_service.dart';
import 'package:app_mobilicat/features/home/services/route_options_service.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/bike_availability_checker.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import '../../routes/fixtures/multimodal_fixture.dart';

const _origin = LatLng(41.38, 2.16);
const _destination = LatLng(41.399, 2.16);

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Opcions del planificador amb rutes multimodals (US #21).
void main() {
  late List<Uri> requests;

  /// [stations]: resposta de `GET /stations` (per defecte, cap estació).
  BackendRouteOptionsService serviceReturning(
    List<Map<String, dynamic>> r, {
    Map<String, dynamic> stations = const {},
  }) {
    requests = [];
    return BackendRouteOptionsService(
      itinerariesApi: ItinerariesApiService(
        client: MockClient((request) async {
          requests.add(request.url);
          return _json({'routes': r});
        }),
      ),
      bikeAvailability: BikeAvailabilityChecker(
        stationsApi: BikeStationsApiService(
          client: MockClient((_) async => _json(stations)),
        ),
      ),
    );
  }

  Future<List<RouteOption>> fetch(
    BackendRouteOptionsService service, [
    RoutePreferences preferences = RoutePreferences.defaults,
  ]) => service.fetchOptions(
    origin: _origin,
    destination: _destination,
    preferences: preferences,
  );

  RouteOption optionOf(List<RouteOption> options, TravelMode mode) =>
      options.singleWhere((option) => option.mode == mode);

  test('demana les bicis triades al selector', () async {
    final service = serviceReturning([]);

    await fetch(service);
    expect(requests.last.queryParameters['modes'], 'WALK,PUBLIC_TRANSPORT');

    await fetch(
      service,
      const RoutePreferences(useOwnBike: true, useBikeShare: true),
    );
    expect(
      requests.last.queryParameters['modes'],
      'WALK,PUBLIC_TRANSPORT,BIKE_SHARE,BIKE',
    );
  });

  test('cada itinerari va a l’opció del seu mitjà principal', () async {
    final service = serviceReturning([
      bikeShareThenSubwayRoute(),
      bikeShareOnlyRoute(),
      ownBikeRoute(),
      walkOnlyRoute(),
    ]);

    final options = await fetch(
      service,
      const RoutePreferences(useOwnBike: true, useBikeShare: true),
    );

    expect(options.map((o) => o.mode), [
      TravelMode.transit,
      TravelMode.bikeShare,
      TravelMode.walk,
      TravelMode.bike,
    ]);

    // El multimodal (bici + metro) és transport públic.
    final transit = optionOf(options, TravelMode.transit);
    expect(transit.itineraries.single.isMultimodal, isTrue);
    expect(transit.duration, const Duration(minutes: 30));

    final bikeShare = optionOf(options, TravelMode.bikeShare);
    expect(bikeShare.duration, const Duration(minutes: 25));
    expect(bikeShare.distanceMeters, 4550);
    expect(bikeShare.isEstimate, isFalse);

    // A peu i en bici: les rutes reals del backend, no estimacions.
    final bike = optionOf(options, TravelMode.bike);
    expect(bike.isEstimate, isFalse);
    expect(bike.duration, const Duration(minutes: 18));
    expect(bike.distanceMeters, 4200);
    expect(bike.hasItineraries, isTrue);
    final walk = optionOf(options, TravelMode.walk);
    expect(walk.isEstimate, isFalse);
    expect(walk.duration, const Duration(minutes: 40));
  });

  test('sense bici al backend, a peu i en bici continuen estimats', () async {
    final service = serviceReturning([bikeShareThenSubwayRoute()]);

    final options = await fetch(service);

    expect(options.map((o) => o.mode), [
      TravelMode.transit,
      TravelMode.walk,
      TravelMode.bike,
    ]);
    expect(optionOf(options, TravelMode.bike).isEstimate, isTrue);
    expect(optionOf(options, TravelMode.walk).isEstimate, isTrue);
  });

  test('bici compartida triada però sense cap ruta: ho diu', () async {
    final service = serviceReturning([walkOnlyRoute()]);

    final options = await fetch(
      service,
      const RoutePreferences(useBikeShare: true),
    );

    final bikeShare = optionOf(options, TravelMode.bikeShare);
    expect(bikeShare.isAvailable, isFalse);
    expect(
      bikeShare.unavailableReason,
      BackendRouteOptionsService.noBikeShareRouteReason,
    );
    // Una ruta només a peu no és transport públic.
    expect(optionOf(options, TravelMode.transit).isAvailable, isFalse);
  });

  test('si el backend falla, la bici compartida tampoc no hi és', () async {
    final service = BackendRouteOptionsService(
      itinerariesApi: ItinerariesApiService(
        client: MockClient((_) async => throw http.ClientException('x')),
      ),
      bikeAvailability: BikeAvailabilityChecker(
        stationsApi: BikeStationsApiService(
          client: MockClient((_) async => throw http.ClientException('x')),
        ),
      ),
    );

    final options = await fetch(
      service,
      const RoutePreferences(useBikeShare: true),
    );

    final message = const ItinerariesException(ItinerariesErrorKind.connection)
        .message;
    expect(optionOf(options, TravelMode.transit).unavailableReason, message);
    expect(optionOf(options, TravelMode.bikeShare).unavailableReason, message);
    expect(optionOf(options, TravelMode.bike).isEstimate, isTrue);
  });

  group('disponibilitat de les estacions', () {
    Map<String, dynamic> station(String id, {int bikes = 5, int docks = 5}) => {
      'stationId': id,
      'agencyId': 'bicing',
      'name': id,
      'geom': {
        'type': 'Point',
        'coordinates': [2.16, 41.38],
      },
      'status': {
        'numBikesAvailable': bikes,
        'numDocksAvailable': docks,
        'isRenting': true,
        'isReturning': true,
        'status': 'IN_SERVICE',
      },
    };

    test('treu les rutes que agafen la bici on no n’hi ha', () async {
      final service = serviceReturning(
        [bikeShareThenSubwayRoute(), bikeShareOnlyRoute()],
        stations: {
          'bicing': [station('st-101', bikes: 0), station('st-202')],
        },
      );

      final options = await fetch(
        service,
        const RoutePreferences(useBikeShare: true),
      );

      final bikeShare = optionOf(options, TravelMode.bikeShare);
      expect(bikeShare.isAvailable, isFalse);
      expect(
        bikeShare.unavailableReason,
        BackendRouteOptionsService.noBikeAvailableReason,
      );
      expect(
        optionOf(options, TravelMode.transit).unavailableReason,
        BackendRouteOptionsService.noBikeAvailableReason,
      );
    });

    test('treu les que la deixen on no hi ha lloc', () async {
      final service = serviceReturning(
        [bikeShareOnlyRoute()],
        stations: {
          'bicing': [station('st-101'), station('st-202', docks: 0)],
        },
      );

      final options = await fetch(
        service,
        const RoutePreferences(useBikeShare: true),
      );
      expect(optionOf(options, TravelMode.bikeShare).isAvailable, isFalse);
    });

    test('amb bicis i lloc, la ruta du la disponibilitat', () async {
      final service = serviceReturning(
        [bikeShareOnlyRoute()],
        stations: {
          'bicing': [station('st-101', bikes: 7), station('st-202', docks: 3)],
        },
      );

      final options = await fetch(
        service,
        const RoutePreferences(useBikeShare: true),
      );
      final leg = optionOf(
        options,
        TravelMode.bikeShare,
      ).itineraries.single.legs[1];
      expect(leg.from.bikeAvailability?.bikes, 7);
      expect(leg.to.bikeAvailability?.docks, 3);
    });

    test('una estació sense dades en temps real no fa treure res', () async {
      final service = serviceReturning(
        [bikeShareOnlyRoute()],
        stations: {
          'bicing': [
            {...station('st-101'), 'status': null},
            station('st-202'),
          ],
        },
      );

      final options = await fetch(
        service,
        const RoutePreferences(useBikeShare: true),
      );
      final bikeShare = optionOf(options, TravelMode.bikeShare);
      expect(bikeShare.isAvailable, isTrue);
      expect(
        bikeShare.itineraries.single.legs[1].from.bikeAvailability,
        isNull,
      );
    });
  });
}
