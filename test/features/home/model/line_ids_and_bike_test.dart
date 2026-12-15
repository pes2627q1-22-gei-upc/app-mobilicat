import 'dart:convert';

import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:app_mobilicat/features/home/model/line_route.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/model/vehicle_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/vehicle_details_card.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

Stop _rodalies() => Stop.fromJson({
  'stopId': 's1',
  'stopName': 'Sants',
  'geom': {
    'type': 'Point',
    'coordinates': [2.14, 41.37],
  },
  'lines': [
    {'routeId': 'r4-a', 'routeShortName': 'R4'},
    {'routeId': 'r4-b', 'routeShortName': 'R4'},
    {'routeId': 'r3', 'routeShortName': 'R3'},
  ],
});

void main() {
  group('Stop amb diversos routeIds per línia', () {
    test('routeNames i routeIdsOfLine els porten tots', () {
      final stop = _rodalies();
      expect(stop.routeNames, {'r4-a': 'R4', 'r4-b': 'R4', 'r3': 'R3'});
      expect(stop.routeIdsOfLine('R4'), unorderedEquals(['r4-a', 'r4-b']));
      expect(stop.routeIdsOfLine('r3'), ['r3']);
      expect(stop.routeIdsOfLine('X'), isEmpty);
    });

    test('nameArrivals dona el nom a cada routeId i mai en mostra un', () {
      final named = _rodalies().nameArrivals(const [
        LineArrival(line: 'r4-b', routeId: 'r4-b', destination: 'A'),
        LineArrival(line: 'r3', routeId: 'r3', destination: 'B'),
        LineArrival(
          line: 'desconeguda',
          routeId: 'desconeguda',
          destination: '',
        ),
        LineArrival(line: '', destination: ''),
        LineArrival(line: 'L9', routeId: 'x', destination: ''),
      ]);
      expect(named.map((a) => a.line), ['R4', 'R3', '—', '—', 'L9']);
    });

    test('copyWith conserva routeNames', () {
      expect(_rodalies().copyWith(lines: ['R4']).routeNames, hasLength(3));
    });
  });

  test(
    'les sortides d’una línia amb diversos routeIds surten amb el nom',
    () async {
      final queries = <Map<String, String>>[];
      final api = StopsApiService(
        client: MockClient((request) async {
          queries.add(request.url.queryParameters);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'departures': [
                  {'routeId': 'r4-a', 'headsign': 'Manresa'},
                  {'routeId': 'r4-b', 'headsign': 'Vic'},
                  {'routeId': 'r3', 'headsign': 'Hospitalet'},
                ],
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final stop = _rodalies().copyWith(); // agencyId buit: no demana res
      expect(await api.fetchArrivalsForStop(stop), isEmpty);

      final withAgency = Stop.fromJson({
        'stopId': 's1',
        'stopName': 'Sants',
        'agencyId': 'rodalies',
        'lines': [
          {'routeId': 'r4-a', 'routeShortName': 'R4'},
          {'routeId': 'r4-b', 'routeShortName': 'R4'},
          {'routeId': 'r3', 'routeShortName': 'R3'},
        ],
      });
      // Sense filtre de routeId (la línia en té dos): es demanen totes.
      final arrivals = await api.fetchArrivalsForStop(withAgency);
      expect(queries.single.containsKey('routeId'), isFalse);
      expect(arrivals.map((a) => a.line), ['R4', 'R4', 'R3']);
      expect(arrivals.where((a) => a.line == 'R4').map((a) => a.destination), [
        'Manresa',
        'Vic',
      ]);
    },
  );

  test('LineRoute.allRouteIds ajunta routeId i routeIds', () {
    const route = LineRoute(
      lineName: 'R4',
      color: Colors.red,
      path: [],
      stops: [],
      routeId: 'r4-a',
      routeIds: {'r4-a', 'r4-b'},
    );
    expect(route.allRouteIds, {'r4-a', 'r4-b'});
    expect(
      const LineRoute(
        lineName: 'L1',
        color: Colors.red,
        path: [],
        stops: [],
      ).allRouteIds,
      isEmpty,
    );
  });

  group('VehicleDetailsCard.displayLabel', () {
    Vehicle vehicle(String? label) => Vehicle(
      vehicleId: 'v',
      agencyId: 'a',
      position: const LatLng(41, 2),
      updatedAt: DateTime.utc(2026),
      label: label,
    );
    const rail = VehicleLine(
      routeId: 'r',
      shortName: 'R16',
      mode: VehicleMode.rail,
    );

    test('als trens treu la línia del número', () {
      expect(
        VehicleDetailsCard.displayLabel(vehicle('R16-18134'), rail),
        'Tren 18134',
      );
    });

    test('no toca altres etiquetes', () {
      expect(VehicleDetailsCard.displayLabel(vehicle('1234'), rail), '1234');
      expect(VehicleDetailsCard.displayLabel(vehicle(null), rail), isNull);
      expect(VehicleDetailsCard.displayLabel(vehicle('R16-1'), null), 'R16-1');
      const bus = VehicleLine(
        routeId: 'b',
        shortName: 'R16',
        mode: VehicleMode.bus,
      );
      expect(
        VehicleDetailsCard.displayLabel(vehicle('R16-18134'), bus),
        'R16-18134',
      );
    });
  });

  group('BikeStation espatllades', () {
    BikeStation station({
      int capacity = 20,
      int bikes = 5,
      int docks = 8,
      int? disabled,
      bool live = true,
    }) => BikeStation(
      stationId: 's',
      agencyId: 'a',
      name: 'n',
      latitude: 41,
      longitude: 2,
      capacity: capacity,
      bikesAvailable: bikes,
      docksAvailable: docks,
      isRenting: true,
      isReturning: true,
      status: 'IN_SERVICE',
      hasLiveStatus: live,
      bikesDisabled: disabled,
    );

    test('es llegeixen de l’estat', () {
      final parsed = BikeStation.fromJson({
        'stationId': 's',
        'agencyId': 'a',
        'capacity': 20,
        'geom': {
          'coordinates': [2.0, 41.0],
        },
        'status': {
          'numBikesAvailable': 5,
          'numDocksAvailable': 8,
          'numBikesDisabled': 3,
          'numDocksDisabled': 1,
        },
      });
      expect(parsed.bikesDisabled, 3);
      expect(parsed.docksDisabled, 1);
      expect(parsed.unaccounted, 7);
    });

    test('unaccounted: sense dades o capacitat és null, mai negatiu', () {
      expect(station(live: false).unaccounted, isNull);
      expect(station(capacity: 0).unaccounted, isNull);
      expect(station(capacity: 10, bikes: 8).unaccounted, 0);
    });

    test('copyWithLocation només canvia la posició', () {
      final moved = station(disabled: 2).copyWithLocation(42, 3);
      expect(moved.latitude, 42);
      expect(moved.longitude, 3);
      expect(moved.bikesDisabled, 2);
      expect(moved.bikesAvailable, 5);
    });
  });

  group('estació de bici desada', () {
    test('ShowPointRequest només obre la fitxa amb operador i id', () {
      const point = LatLng(41, 2);
      expect(const ShowPointRequest(point).opensBikeStation, isFalse);
      expect(
        const ShowPointRequest(point, stationId: 's').opensBikeStation,
        isFalse,
      );
      expect(
        const ShowPointRequest(
          point,
          agencyId: 'bicing',
          stationId: 's',
        ).opensBikeStation,
        isTrue,
      );
    });

    test('FavouriteStation.toShowPointRequest', () {
      const station = FavouriteStation(
        stationId: 's1',
        name: 'Casa',
        isBikeStation: true,
        stationName: 'Pl. Espanya',
        agencyId: 'bicing',
        point: LatLng(41.375, 2.149),
      );
      final request = station.toShowPointRequest()!;
      expect(request.point, const LatLng(41.375, 2.149));
      expect(request.agencyId, 'bicing');
      expect(request.stationId, 's1');
      expect(request.stationName, 'Pl. Espanya');
      expect(request.opensBikeStation, isTrue);

      expect(
        const FavouriteStation(stationId: 's', name: 'x').toShowPointRequest(),
        isNull,
      );
      // Sense operador, només se centra.
      expect(
        const FavouriteStation(
          stationId: 's',
          name: 'x',
          point: LatLng(1, 2),
        ).toShowPointRequest()!.opensBikeStation,
        isFalse,
      );
    });
  });
}
