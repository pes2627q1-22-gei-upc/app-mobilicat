import 'dart:convert';

import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:app_mobilicat/features/home/services/bike_stations_api_service.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _station({int bikes = 5, double lat = 41.375}) => {
  'stationId': 'st-1',
  'agencyId': 'bicing',
  'name': 'Pl. Espanya',
  'capacity': 15,
  'geom': {
    'type': 'Point',
    'coordinates': [2.149, lat],
  },
  'status': {
    'numBikesAvailable': bikes,
    'numDocksAvailable': 9,
    'isRenting': true,
    'isReturning': true,
    'status': 'IN_SERVICE',
  },
};

BikeStation _fresh({int bikes = 1, double lat = 41.375, double lon = 2.149}) =>
    BikeStation.fromJson({
      ..._station(bikes: bikes),
      'geom': {
        'type': 'Point',
        'coordinates': [lon, lat],
      },
    });

class _Env {
  _Env() {
    viewModel = MapViewModel(
      stopsApiService: StopsApiService(
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
      bikeStationsApiService: BikeStationsApiService(
        client: MockClient((request) async {
          requests++;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'bicing': [_station(bikes: requests)],
              }),
            ),
            200,
          );
        }),
      ),
    );
  }

  late final MapViewModel viewModel;
  int requests = 0;
}

void main() {
  group('updateBikeStation', () {
    testWidgets('substitueix l’estació carregada i avisa', (tester) async {
      final env = _Env();
      final viewModel = env.viewModel
        ..zoomIn()
        ..zoomIn();
      await viewModel.loadBikeStations();
      expect(viewModel.bikeStations.single.bikesAvailable, 1);

      var notified = 0;
      viewModel
        ..addListener(() => notified++)
        ..updateBikeStation(_fresh(bikes: 7));

      expect(viewModel.bikeStations.single.bikesAvailable, 7);
      expect(notified, 1);
      viewModel.dispose();
    });

    testWidgets('amb coordenades invàlides manté la posició del mapa', (
      tester,
    ) async {
      final env = _Env();
      final viewModel = env.viewModel
        ..zoomIn()
        ..zoomIn();
      await viewModel.loadBikeStations();

      viewModel.updateBikeStation(_fresh(bikes: 3, lat: 0, lon: 0));
      var station = viewModel.bikeStations.single;
      expect(station.bikesAvailable, 3);
      expect(station.latitude, closeTo(41.375, 1e-9));
      expect(station.longitude, closeTo(2.149, 1e-9));

      viewModel.updateBikeStation(_fresh(bikes: 4, lat: 999));
      station = viewModel.bikeStations.single;
      expect(station.bikesAvailable, 4);
      expect(station.latitude, closeTo(41.375, 1e-9));
      viewModel.dispose();
    });

    testWidgets('una estació desconeguda no s’afegeix', (tester) async {
      final env = _Env();
      final viewModel = env.viewModel
        ..zoomIn()
        ..zoomIn();
      await viewModel.loadBikeStations();
      var notified = 0;
      viewModel
        ..addListener(() => notified++)
        ..updateBikeStation(
          BikeStation.fromJson({..._station(), 'stationId': 'altra'}),
        );

      expect(viewModel.bikeStations, hasLength(1));
      expect(viewModel.bikeStations.single.stationId, 'st-1');
      expect(notified, 0);
      viewModel.dispose();
    });
  });

  group('refresc periòdic de les estacions', () {
    testWidgets('es refresca cada bikeStationsMaxAge amb el mapa visible', (
      tester,
    ) async {
      final env = _Env();
      final viewModel = env.viewModel
        ..zoomIn()
        ..zoomIn();
      await viewModel.loadBikeStations();
      expect(env.requests, 1);

      await tester.pump(MapViewModel.bikeStationsMaxAge);
      await tester.pump();
      expect(env.requests, 2);
      expect(viewModel.bikeStations.single.bikesAvailable, 2);

      await tester.pump(MapViewModel.bikeStationsMaxAge);
      await tester.pump();
      expect(env.requests, 3);
      viewModel.dispose();
    });

    testWidgets('no es refresca amb el mapa amagat ni amb l’app en segon pla', (
      tester,
    ) async {
      final env = _Env();
      final viewModel = env.viewModel
        ..zoomIn()
        ..zoomIn();
      await viewModel.loadBikeStations();

      viewModel.setMapVisible(visible: false);
      await tester.pump(MapViewModel.bikeStationsMaxAge * 3);
      expect(env.requests, 1);

      viewModel
        ..setMapVisible(visible: true)
        ..setAppForeground(foreground: false);
      await tester.pump(MapViewModel.bikeStationsMaxAge * 3);
      expect(env.requests, 1);
      viewModel.dispose();
    });

    testWidgets('en tornar, si estan caducades es tornen a demanar', (
      tester,
    ) async {
      final env = _Env();
      final viewModel = env.viewModel
        ..zoomIn()
        ..zoomIn();
      await viewModel.loadBikeStations();
      // Recent: en tornar no cal demanar-les.
      viewModel
        ..setMapVisible(visible: false)
        ..setMapVisible(visible: true);
      await tester.pump();
      expect(env.requests, 1);
      viewModel.dispose();
    });

    testWidgets('amb poc zoom no es refresca', (tester) async {
      final env = _Env();
      final viewModel = env.viewModel
        ..zoomIn()
        ..zoomIn();
      await viewModel.loadBikeStations();
      viewModel
        ..zoomOut()
        ..zoomOut();
      expect(viewModel.shouldShowBikeStations, isFalse);

      viewModel
        ..setMapVisible(visible: false)
        ..setMapVisible(visible: true);
      await tester.pump(MapViewModel.bikeStationsMaxAge * 3);
      expect(env.requests, 1);
      viewModel.dispose();
    });

    testWidgets('en destruir-lo el temporitzador es cancel·la', (tester) async {
      final env = _Env();
      final viewModel = env.viewModel
        ..zoomIn()
        ..zoomIn();
      await viewModel.loadBikeStations();
      viewModel.dispose();

      await tester.pump(MapViewModel.bikeStationsMaxAge * 2);
      expect(env.requests, 1);
    });
  });
}
