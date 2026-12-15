import 'dart:convert';

import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/services/occupancy_api_service.dart';
import 'package:app_mobilicat/features/occupancy/viewmodel/occupancy_store.dart';
import 'package:app_mobilicat/features/occupancy/widgets/occupancy_report_sheet.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import '../../routes/fixtures/fake_stations_api.dart';
import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/fake_station_server.dart';

const _platform = Stop(
  id: 'p2',
  name: 'Sicilia',
  latitude: 41.4012,
  longitude: 2.18,
  agencyId: 'tbs',
);
const _station = Stop(
  id: 'p1',
  name: 'Sicilia',
  latitude: 41.4011,
  longitude: 2.18,
  agencyId: 'tbs',
  platformIds: ['p2'],
);

class _FakeOccupancyService implements OccupancyApiService {
  final reports = <OccupancyReport>[];

  @override
  Future<OccupancyEstimate?> report(OccupancyReport report) async {
    reports.add(report);
    return null;
  }

  @override
  void dispose() {}
}

Map<String, dynamic> _incident(String id, String startsAt) => {
  'id': id,
  'type': 'DELAY',
  'source': 'COMMUNITY',
  'status': 'ACTIVE',
  'description': 'Incidència $id',
  'startsAt': startsAt,
};

/// La fitxa d'una estació amb un andà per sentit.
void main() {
  late FakeStationServer server;
  late FakeStationsApi favourites;

  setUp(() {
    server = FakeStationServer();
  });

  Future<void> pump(
    WidgetTester tester, {
    required Stop open,
    List<Stop> stops = const [],
    List<FavouriteStation> saved = const [],
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final session = (await tester.runAsync(testSession))!;
    final previousStore = FavouriteStationsStore.instance;
    favourites = FakeStationsApi(session, saved);
    final store = FavouriteStationsStore(service: favourites, session: session);
    FavouriteStationsStore.instance = store;
    addTearDown(() {
      FavouriteStationsStore.instance = previousStore;
      store.dispose();
    });

    final requests = ValueNotifier<MapTargetRequest?>(OpenStopRequest(open));
    addTearDown(requests.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(41.4011, 2.18),
              initialZoom: 16,
            ),
            children: [
              PrintStops(
                stops: stops,
                stopsApiService: StopsApiService(client: server.client),
                targetRequests: requests,
              ),
            ],
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  testWidgets('es veuen les sortides dels dos sentits', (tester) async {
    await pump(tester, open: _station, stops: [_station]);

    expect(find.byType(StopModalContent), findsOneWidget);
    expect(find.text('Estació St.Adrià'), findsNWidgets(2));
    expect(find.text('Verdaguer'), findsOneWidget);
    // Ja es coneixien els andens: no cal buscar-los.
    expect(server.count('/stops'), 0);
  });

  testWidgets('una parada desada o compartida obre tota l’estació', (
    tester,
  ) async {
    // El mapa és en un altre lloc: no hi ha l'estació carregada.
    await pump(tester, open: _platform);

    expect(find.text('Estació St.Adrià'), findsNWidgets(2));
    expect(find.text('Verdaguer'), findsOneWidget);
    expect(server.count('/stops'), 1);
  });

  testWidgets('si l’estació és al mapa no la torna a buscar', (tester) async {
    await pump(tester, open: _platform, stops: [_station]);

    expect(find.text('Estació St.Adrià'), findsNWidgets(2));
    expect(server.count('/stops'), 0);
  });

  testWidgets('mostra les incidències dels dos andens sense repetir-les', (
    tester,
  ) async {
    final previous = IncidentsService.instance;
    addTearDown(() => IncidentsService.instance = previous);
    final session = (await tester.runAsync(testSession))!;
    IncidentsService.instance = IncidentsService(
      session: session,
      client: MockClient((request) async {
        final body = switch (request.url.queryParameters['stopId']) {
          'p1' => [
            _incident('comuna', '2026-12-15T10:00:00Z'),
            _incident('antiga', '2026-12-15T08:00:00Z'),
          ],
          'p2' => [
            _incident('nova', '2026-12-15T12:00:00Z'),
            _incident('comuna', '2026-12-15T10:00:00Z'),
          ],
          _ => const <Map<String, dynamic>>[],
        };
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }),
    );

    await pump(tester, open: _station, stops: [_station]);

    double top(String id) =>
        tester.getTopLeft(find.text('Incidència $id', skipOffstage: false)).dy;
    expect(top('nova'), lessThan(top('comuna')));
    expect(top('comuna'), lessThan(top('antiga')));
  });

  testWidgets('l’ocupació s’informa a l’andà de la sortida triada', (
    tester,
  ) async {
    final service = _FakeOccupancyService();
    final previous = OccupancyStore.instance;
    addTearDown(() => OccupancyStore.instance = previous);
    OccupancyStore.instance = OccupancyStore(
      service: service,
      session: await tester.runAsync(testSession),
    );
    await pump(tester, open: _station, stops: [_station]);

    await tester.tap(find.byKey(StopModalContentState.reportOccupancyKey));
    await tester.pumpAndSettle();
    // La segona sortida és la de Verdaguer, que surt de l'altre andà.
    await tester.tap(find.byKey(OccupancyReportSheet.departureKey(1)));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(OccupancyReportSheet.levelKey(OccupancyLevel.full)),
    );
    await tester.pumpAndSettle();

    expect(service.reports.single.stopId, 'p2');
    expect(service.reports.single.journeyId, 'j-p2-7');
  });

  testWidgets('desa l’estació un sol cop', (tester) async {
    await pump(tester, open: _station, stops: [_station]);

    await tester.tap(find.byTooltip('Desa la parada'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(favourites.server.map((station) => station.stationId), ['p1']);
    expect(find.byTooltip('Treu de les desades'), findsOneWidget);
  });

  testWidgets('surt desada si ho és qualsevol andà, i els treu tots', (
    tester,
  ) async {
    await pump(
      tester,
      open: _station,
      stops: [_station],
      saved: const [
        FavouriteStation(stationId: 'altra', name: 'Altra'),
        FavouriteStation(stationId: 'p1', name: 'Sicilia'),
        FavouriteStation(stationId: 'p2', name: 'Sicilia'),
      ],
    );

    await tester.tap(find.byTooltip('Treu de les desades'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(favourites.server.map((station) => station.stationId), ['altra']);
    expect(find.byTooltip('Desa la parada'), findsOneWidget);
  });
}
