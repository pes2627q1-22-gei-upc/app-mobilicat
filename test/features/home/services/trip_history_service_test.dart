import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/saved_places_store.dart';
import 'package:app_mobilicat/features/home/services/trip_history_service.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../active_route/fixtures/active_route_fixture.dart';
import '../../routes/fixtures/session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const here = LatLng(41.38, 2.17);
  const office = LatLng(41.4, 2.19);
  final origin = PlannerPlace.currentLocation(here);
  final destination = PlannerPlace.address(
    label: 'Carrer de Pallars, 1',
    point: office,
  );

  late SessionService session;
  late SettingsViewModel settings;
  late DateTime now;
  late List<http.Request> requests;
  late List<FrequentPlace> places;
  late int status;

  Future<TripHistoryService> service({bool signedIn = true}) async {
    session = await testSession(signedIn: signedIn);
    settings = SettingsViewModel();
    await pumpEventQueue();
    return TripHistoryService(
      session: session,
      settings: settings,
      frequentPlaces: () async => places,
      now: () => now,
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', status);
      }),
    );
  }

  Map<String, dynamic> body([int index = 0]) =>
      jsonDecode(requests[index].body) as Map<String, dynamic>;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime.utc(2026, 12, 14, 7, 30);
    requests = [];
    places = [];
    status = 204;
  });

  test('envia la cerca amb la sessió', () async {
    await (await service()).recordSearch(origin, destination);

    final request = requests.single;
    expect('${request.method} ${request.url.path}', 'POST /me/trip-history');
    expect(request.headers['Authorization'], 'Bearer ${fakeJwt('u1')}');
    expect(body(), {
      'kind': 'SEARCHED',
      'origin': {'name': 'La teva ubicació', 'lat': 41.38, 'lon': 2.17},
      'destination': {
        'name': 'Carrer de Pallars, 1',
        'type': 'custom',
        'lat': 41.4,
        'lon': 2.19,
      },
      'timeMode': 'DEPART_AT',
      'time': '2026-12-14T07:30:00.000Z',
    });
  });

  test('amb hora d’arribada, envia aquesta hora', () async {
    await (await service()).recordSearch(
      origin,
      destination,
      arriveBy: DateTime.utc(2026, 12, 14, 8, 15),
    );

    expect(body()['timeMode'], 'ARRIVE_BY');
    expect(body()['time'], '2026-12-14T08:15:00.000Z');
  });

  test('posa el nom i el tipus dels llocs que l’usuari ha desat', () async {
    // A uns 50 m de la ubicació actual
    places = const [
      FrequentPlace(
        id: '1',
        label: 'Casa meva',
        type: FrequentPlaceType.home,
        location: LatLng(41.3804, 2.17),
      ),
    ];
    await const LocalSavedPlacesStore().saveFavourites({
      FavouriteSlot.work: destination,
    });
    final history = await service();
    await history.recordSearch(origin, destination);
    await history.recordSearch(destination, origin);

    expect((body()['origin'] as Map)['name'], 'Casa meva');
    expect((body()['origin'] as Map).containsKey('type'), isFalse);
    expect(body()['destination'], {
      'name': 'Feina',
      'type': 'work',
      'lat': 41.4,
      'lon': 2.19,
    });
    expect((body(1)['destination'] as Map)['type'], 'home');
  });

  test('no repeteix la mateixa cerca fins al cap de mitja hora', () async {
    final history = await service();
    await history.recordSearch(origin, destination);
    // El GPS es mou una mica
    final moved = PlannerPlace.currentLocation(const LatLng(41.3802, 2.17));
    await history.recordSearch(moved, destination);
    expect(requests, hasLength(1));

    await history.recordSearch(destination, origin);
    expect(requests, hasLength(2));

    now = now.add(const Duration(minutes: 30));
    await history.recordSearch(origin, destination);
    expect(requests, hasLength(3));
  });

  test('envia el trajecte que comença', () async {
    final itinerary = l3AndL5();
    await (await service()).recordStart(itinerary);

    expect(body()['kind'], 'STARTED');
    expect((body()['origin'] as Map)['name'], 'Casa');
    expect((body()['destination'] as Map)['name'], 'Clínic');
    expect(
      DateTime.parse(body()['time'] as String),
      itinerary.startTime.toUtc(),
    );
  });

  test('sense sessió o sense recomanacions no envia res', () async {
    await (await service(signedIn: false)).recordSearch(origin, destination);

    final history = await service();
    await settings.updateRecommendations(recommendationsEnabled: false);
    await history.recordSearch(origin, destination);
    await history.recordStart(l3AndL5());

    expect(requests, isEmpty);
  });

  test('un error del servidor no arriba a l’usuari', () async {
    status = 500;
    await expectLater(
      (await service()).recordSearch(origin, destination),
      completes,
    );
  });
}
