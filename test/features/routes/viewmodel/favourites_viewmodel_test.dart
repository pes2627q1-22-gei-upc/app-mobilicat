import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/services/favourite_lines_local_storage.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_lines_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourites_viewmodel.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../home/fixtures/fake_station_server.dart';
import '../fixtures/fake_stations_api.dart';
import '../fixtures/fake_stops_server.dart';
import '../fixtures/session_fixture.dart';

const _agency = 'ag1';

FavouriteStation _stop(String id, {String? agencyId = _agency}) =>
    FavouriteStation(
      stationId: id,
      name: 'Casa $id',
      stationName: 'Parada $id',
      agencyId: agencyId,
      point: const LatLng(41.38, 2.17),
    );

const _bike = FavouriteStation(
  stationId: 'b1',
  name: 'Bicing',
  isBikeStation: true,
  agencyId: 'bicing',
  point: LatLng(41.4, 2.2),
);

const _l3 = FavouriteLine(
  agencyId: _agency,
  routeId: 'r3',
  name: 'L3',
  colorValue: 0xFF32AC44,
  operatorName: 'TMB',
);

void main() {
  late SessionService session;
  late FakeStationsApi stationsApi;
  late FakeStopsServer server;
  late FavouriteStationsStore stations;
  late FavouriteLinesStore lines;
  const storage = FavouriteLinesLocalStorage();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    session = await testSession();
    server = FakeStopsServer();
  });

  /// Munta el ViewModel sobre botigues noves.
  Future<FavouritesViewModel> make({
    List<FavouriteStation> initialStations = const [],
    List<FavouriteLine> initialLines = const [],
    SessionService? withSession,
    Duration refreshInterval = const Duration(hours: 1),
    int maxConcurrentRequests = 3,
    StopsApiService? stopsApi,
  }) async {
    final s = withSession ?? session;
    stationsApi = FakeStationsApi(s, initialStations);
    stations = FavouriteStationsStore(service: stationsApi, session: s);
    final userId = s.userId;
    if (userId != null) await storage.save(userId, initialLines);
    lines = FavouriteLinesStore(storage: storage, session: s);
    final viewModel = FavouritesViewModel(
      stations: stations,
      lines: lines,
      stopsApi: stopsApi ?? StopsApiService(client: server.client),
      session: s,
      refreshInterval: refreshInterval,
      maxConcurrentRequests: maxConcurrentRequests,
    );
    addTearDown(() {
      viewModel.dispose();
      stations.dispose();
      lines.dispose();
    });
    return viewModel;
  }

  test('sense sessió no carrega res', () async {
    final signedOut = await testSession(signedIn: false);
    final viewModel = await make(
      initialStations: [_stop('s1')],
      withSession: signedOut,
    );

    await viewModel.load();

    expect(viewModel.isSignedIn, isFalse);
    expect(viewModel.stations, isEmpty);
    expect(viewModel.lines, isEmpty);
    expect(stationsApi.fetches, 0);
    expect(server.requests, isEmpty);
  });

  test('llista les parades i les línies desades', () async {
    final viewModel = await make(
      initialStations: [_stop('s1'), _bike],
      initialLines: [_l3],
    );

    final loading = viewModel.load();
    expect(viewModel.isLoading, isTrue);
    await loading;

    expect(viewModel.isLoading, isFalse);
    expect(viewModel.stations.map((s) => s.stationId), ['s1', 'b1']);
    expect(viewModel.lines, [_l3]);
    expect(viewModel.stationsFailed, isFalse);
    expect(viewModel.linesFailed, isFalse);
    expect(viewModel.isEmpty, isFalse);
  });

  test('sense res desat és buit, sense error', () async {
    final viewModel = await make();
    await viewModel.load();

    expect(viewModel.isEmpty, isTrue);
    expect(viewModel.stationsFailed, isFalse);
    expect(viewModel.linesFailed, isFalse);
  });

  test('mostra les tres properes sortides, amb el nom de la línia', () async {
    server
      ..minutesByStop['s1'] = [22, 3, 15, 8, 40]
      ..cancelled['s1'] = {1};
    final viewModel = await make(initialStations: [_stop('s1')]);

    await viewModel.load();

    final departures = viewModel.departuresOf('s1')!;
    expect(departures.status, DeparturesStatus.loaded);
    // La cancel·lada (3 min) no hi és, i van per hora.
    expect(departures.arrivals.map((a) => a.destination), [
      'Destí 3',
      'Destí 2',
      'Destí 0',
    ]);
    // `/departures` només porta el routeId: el nom surt del detall.
    expect(departures.arrivals.map((a) => a.line), ['L2', 'L1', 'L1']);
  });

  test('un andà desat mostra les sortides de tota l’estació', () async {
    final stationServer = FakeStationServer();
    final saved = _stop('p2', agencyId: 'tbs');
    final viewModel = await make(
      initialStations: [saved],
      stopsApi: StopsApiService(client: stationServer.client),
    );

    await viewModel.load();

    expect(viewModel.departuresOf('p2')!.arrivals.map((a) => a.destination), [
      'Estació St.Adrià',
      'Verdaguer',
      'Estació St.Adrià',
    ]);
    expect(viewModel.stopFor(saved)!.allIds, ['p1', 'p2']);
    // En actualitzar ja no cal tornar a buscar els andens.
    viewModel.setVisible(visible: true);
    await pumpEventQueue();
    expect(stationServer.count('/stops'), 1);
    expect(stationServer.count('/departures/tbs/p2'), 2);
  });

  test('les estacions de bicicletes no tenen sortides ni peticions', () async {
    final viewModel = await make(initialStations: [_bike]);

    await viewModel.load();

    expect(viewModel.hasDepartures(_bike), isFalse);
    expect(viewModel.departuresOf('b1'), isNull);
    expect(server.requests, isEmpty);
  });

  test('una parada sense operador no té sortides però es llista', () async {
    final viewModel = await make(
      initialStations: [_stop('s1', agencyId: null)],
    );

    await viewModel.load();

    expect(viewModel.stations, hasLength(1));
    expect(viewModel.departuresOf('s1'), isNull);
    expect(viewModel.stopFor(viewModel.stations.single), isNull);
    expect(server.requests, isEmpty);
  });

  test('si una parada falla, les altres es mostren', () async {
    server.failing.add('s1');
    final viewModel = await make(initialStations: [_stop('s1'), _stop('s2')]);

    await viewModel.load();

    expect(viewModel.departuresOf('s1')!.status, DeparturesStatus.failed);
    expect(viewModel.departuresOf('s2')!.status, DeparturesStatus.loaded);
    expect(viewModel.departuresOf('s2')!.arrivals, hasLength(3));
  });

  test('les sortides es demanen amb concurrència limitada', () async {
    final viewModel = await make(
      initialStations: [for (var i = 0; i < 7; i++) _stop('s$i')],
      maxConcurrentRequests: 2,
    );

    await viewModel.load();

    expect(server.maxInFlight, lessThanOrEqualTo(2));
    expect(server.maxInFlight, greaterThan(0));
    for (var i = 0; i < 7; i++) {
      expect(viewModel.departuresOf('s$i')!.status, DeparturesStatus.loaded);
    }
  });

  test('mentre carreguen les sortides, la parada ja és a la llista', () async {
    server.gates['s1'] = Completer<void>();
    final viewModel = await make(initialStations: [_stop('s1')]);

    final loading = viewModel.load();
    await pumpEventQueue();

    expect(viewModel.stations, hasLength(1));
    expect(viewModel.departuresOf('s1')!.status, DeparturesStatus.loading);

    server.gates['s1']!.complete();
    await loading;
    expect(viewModel.departuresOf('s1')!.status, DeparturesStatus.loaded);
  });

  group('errors de càrrega', () {
    test('si fallen les parades es distingeix de no tenir-ne', () async {
      final viewModel = await make(initialLines: [_l3]);
      stationsApi.error = const FavouriteStationsException('Sense xarxa.');

      await viewModel.load();

      expect(viewModel.stationsFailed, isTrue);
      expect(viewModel.stations, isEmpty);
      // L'altra secció es mostra igualment.
      expect(viewModel.linesFailed, isFalse);
      expect(viewModel.lines, [_l3]);
    });

    test('es pot tornar a provar després d’un error', () async {
      final viewModel = await make(initialStations: [_stop('s1')]);
      stationsApi.error = const FavouriteStationsException('Sense xarxa.');
      await viewModel.load();
      expect(viewModel.stationsFailed, isTrue);

      stationsApi.error = null;
      await viewModel.load();

      expect(viewModel.stationsFailed, isFalse);
      expect(viewModel.stations.map((s) => s.stationId), ['s1']);
      expect(viewModel.departuresOf('s1')!.status, DeparturesStatus.loaded);
    });

    test('si fallen les línies, les parades es mostren', () async {
      final viewModel = await make(initialStations: [_stop('s1')]);
      // El que hi ha al disc ja no es pot llegir.
      SharedPreferences.setMockInitialValues({
        FavouriteLinesLocalStorage.keyFor('u1'): 'no és JSON',
      });
      final broken = FavouriteLinesStore(storage: storage, session: session);
      addTearDown(broken.dispose);
      final other = FavouritesViewModel(
        stations: stations,
        lines: broken,
        stopsApi: StopsApiService(client: server.client),
        session: session,
      );
      addTearDown(other.dispose);

      await other.load();

      expect(other.linesFailed, isTrue);
      expect(other.lines, isEmpty);
      expect(other.stationsFailed, isFalse);
      expect(other.stations.map((s) => s.stationId), ['s1']);
      expect(viewModel.isSignedIn, isTrue);
    });
  });

  group('resolució de la parada', () {
    test('es construeix a partir de l’operador i les coordenades', () async {
      final viewModel = await make(initialStations: [_stop('s1')]);
      await viewModel.load();

      final stop = viewModel.stopFor(viewModel.stations.single)!;

      expect(stop.id, 's1');
      expect(stop.agencyId, _agency);
      expect(stop.name, 'Parada s1');
      // Ve del detall (guardat), amb les línies per nom.
      expect(stop.routeIds, {'L1': 'r1', 'L2': 'r2'});
    });

    test('abans del detall serveix la parada bàsica', () async {
      server.gates['s1'] = Completer<void>();
      final viewModel = await make(initialStations: [_stop('s1')]);
      unawaited(viewModel.load());
      await pumpEventQueue();

      final stop = viewModel.stopFor(viewModel.stations.single)!;

      expect(stop.latitude, 41.38);
      expect(stop.longitude, 2.17);
      expect(stop.agencyId, _agency);
      server.gates['s1']!.complete();
    });

    test('sense coordenades ni detall no es pot resoldre', () async {
      server.gates['s1'] = Completer<void>();
      const station = FavouriteStation(
        stationId: 's1',
        name: 'Sense punt',
        agencyId: _agency,
      );
      final viewModel = await make(initialStations: [station]);
      final loading = viewModel.load();
      await pumpEventQueue();

      expect(viewModel.stopFor(station), isNull);
      server.gates['s1']!.complete();
      await loading;

      // Un cop vist el detall, ja té coordenades.
      expect(viewModel.stopFor(station)!.latitude, 41.38);
    });

    test('el detall es guarda: refrescar només demana les sortides', () async {
      final viewModel = await make(initialStations: [_stop('s1')]);
      await viewModel.load();
      expect(server.count('/stops/'), 1);

      await viewModel.refresh();

      expect(server.count('/stops/'), 1);
      expect(server.count('/departures/'), 2);
    });
  });

  group('actualització periòdica', () {
    const interval = Duration(milliseconds: 30);

    test('no s’actualitza mentre no es veu', () async {
      final viewModel = await make(
        initialStations: [_stop('s1')],
        refreshInterval: interval,
      );
      await viewModel.load();
      final before = server.count('/departures/');

      await Future<void>.delayed(interval * 4);

      expect(server.count('/departures/'), before);
    });

    test('mentre es veu, repeteix les sortides', () async {
      final viewModel = await make(
        initialStations: [_stop('s1')],
        refreshInterval: interval,
      );
      await viewModel.load();
      final before = server.count('/departures/');

      viewModel.setVisible(visible: true);
      await Future<void>.delayed(interval * 5);

      expect(server.count('/departures/'), greaterThan(before + 1));

      viewModel.setVisible(visible: false);
      await pumpEventQueue();
      final stopped = server.count('/departures/');
      await Future<void>.delayed(interval * 4);
      expect(server.count('/departures/'), stopped);
    });

    test('dispose cancel·la el temporitzador', () async {
      final viewModel = await make(
        initialStations: [_stop('s1')],
        refreshInterval: interval,
      );
      await viewModel.load();
      viewModel.setVisible(visible: true);
      await Future<void>.delayed(interval * 2);

      viewModel.dispose();
      await pumpEventQueue();
      final after = server.count('/departures/');
      await Future<void>.delayed(interval * 4);

      expect(server.count('/departures/'), after);
    });

    test('una actualització que falla no esborra les sortides', () async {
      final viewModel = await make(
        initialStations: [_stop('s1')],
        refreshInterval: interval,
      );
      await viewModel.load();
      final known = viewModel.departuresOf('s1')!.arrivals;

      server.failing.add('s1');
      await viewModel.refresh();

      expect(viewModel.departuresOf('s1')!.status, DeparturesStatus.loaded);
      expect(viewModel.departuresOf('s1')!.arrivals, known);
    });
  });

  group('refresc automàtic amb temps simulat (#136)', () {
    /// Un ViewModel carregat dins del temps simulat, amb l'interval real de
    /// l'app (30 s).
    FavouritesViewModel loaded(FakeAsync async) {
      late FavouritesViewModel viewModel;
      unawaited(
        make(
          initialStations: [_stop('s1')],
          refreshInterval: const Duration(seconds: 30),
        ).then((created) => viewModel = created),
      );
      async.elapse(const Duration(seconds: 1));
      unawaited(viewModel.load());
      async.elapse(const Duration(seconds: 1));
      return viewModel;
    }

    int departures() => server.count('/departures/');

    test('mentre es veu, demana sortides noves cada 30 segons', () {
      fakeAsync((async) {
        final viewModel = loaded(async);
        final before = departures();

        viewModel.setVisible(visible: true);
        async.elapse(const Duration(seconds: 1));
        expect(departures(), before + 1, reason: 'en obrir-la, de seguida');

        async.elapse(const Duration(seconds: 29));
        expect(departures(), before + 2);
        async.elapse(const Duration(seconds: 30));
        expect(departures(), before + 3);
      });
    });

    test('en segon pla no fa cap petició i en tornar refresca de seguida', () {
      fakeAsync((async) {
        final viewModel = loaded(async)..setVisible(visible: true);
        async.elapse(const Duration(seconds: 1));

        viewModel.setVisible(visible: false);
        final hidden = departures();
        async.elapse(const Duration(minutes: 5));
        expect(departures(), hidden);

        viewModel.setVisible(visible: true);
        async.elapse(const Duration(seconds: 1));
        expect(departures(), hidden + 1);
      });
    });

    test('si una resposta tarda, no se’n demana una altra a sobre', () {
      fakeAsync((async) {
        final viewModel = loaded(async);
        final gate = server.gates['s1'] = Completer<void>();
        final before = departures();

        viewModel.setVisible(visible: true);
        async.elapse(const Duration(minutes: 2));
        expect(departures(), before + 1);
        expect(server.maxInFlight, 1);

        gate.complete();
        async.elapse(const Duration(seconds: 1));
        expect(viewModel.departuresOf('s1')!.status, DeparturesStatus.loaded);

        // Un cop ha respost, el següent cicle torna a demanar-les.
        async.elapse(const Duration(seconds: 30));
        expect(departures(), before + 2);
      });
    });

    test('un refresc que falla no mostra cap error ni esborra res', () {
      fakeAsync((async) {
        final viewModel = loaded(async);
        final known = viewModel.departuresOf('s1')!.arrivals;
        expect(known, isNotEmpty);

        server.failing.add('s1');
        viewModel.setVisible(visible: true);
        async.elapse(const Duration(seconds: 61));

        expect(viewModel.departuresOf('s1')!.status, DeparturesStatus.loaded);
        expect(viewModel.departuresOf('s1')!.arrivals, known);
      });
    });
  });

  group('respostes antigues', () {
    test('una resposta d’abans d’un refresc s’ignora', () async {
      server.gates['s1'] = Completer<void>();
      server.minutesByStop['s1'] = [5, 6, 7];
      final viewModel = await make(initialStations: [_stop('s1')]);

      // Primera càrrega, aturada.
      unawaited(viewModel.load());
      await pumpEventQueue();
      final first = server.gates['s1']!;

      // El refresc passa per sobre: tot és nou.
      server.gates.remove('s1');
      server.minutesByStop['s1'] = [30, 31, 32];
      await viewModel.refresh();
      final fresh = viewModel.departuresOf('s1')!.arrivals;

      first.complete();
      await pumpEventQueue();

      expect(viewModel.departuresOf('s1')!.arrivals, fresh);
      expect(
        viewModel.departuresOf('s1')!.arrivals.first.minutesLeft(),
        greaterThanOrEqualTo(29),
      );
    });

    test('en canviar de compte, les sortides de l’altre s’ignoren', () async {
      server.gates['s1'] = Completer<void>();
      final viewModel = await make(initialStations: [_stop('s1')]);
      unawaited(viewModel.load());
      await pumpEventQueue();
      expect(viewModel.departuresOf('s1')!.status, DeparturesStatus.loading);

      // Un altre compte, sense parades.
      stationsApi.server = [];
      await session.signOut();
      await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'ref');
      await pumpEventQueue();
      server.gates['s1']!.complete();
      await pumpEventQueue();

      expect(viewModel.stations, isEmpty);
      expect(viewModel.departuresOf('s1'), isNull);
    });

    test('en tancar sessió la llista queda buida', () async {
      final viewModel = await make(
        initialStations: [_stop('s1')],
        initialLines: [_l3],
      );
      await viewModel.load();
      expect(viewModel.stations, isNotEmpty);

      await session.signOut();
      await pumpEventQueue();

      expect(viewModel.isSignedIn, isFalse);
      expect(viewModel.stations, isEmpty);
      expect(viewModel.lines, isEmpty);
      expect(viewModel.departuresOf('s1'), isNull);
    });

    test('en entrar amb un altre compte es carrega el seu', () async {
      final viewModel = await make(initialStations: [_stop('s1')]);
      await viewModel.load();
      final detailsBefore = server.count('/stops/');

      stationsApi.server = [_stop('s2')];
      await storage.save('u2', [_l3]);
      await session.signOut();
      await session.signIn(accessToken: fakeJwt('u2'), refreshToken: 'ref');
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(viewModel.stations.map((s) => s.stationId), ['s2']);
      expect(viewModel.lines, [_l3]);
      expect(viewModel.departuresOf('s2')!.status, DeparturesStatus.loaded);
      expect(viewModel.departuresOf('s1'), isNull);
      expect(server.count('/stops/'), greaterThan(detailsBefore));
    });
  });

  group('treure de les desades', () {
    test('treu una parada i la llista s’actualitza', () async {
      final viewModel = await make(initialStations: [_stop('s1'), _stop('s2')]);
      await viewModel.load();

      final message = await viewModel.removeStation(viewModel.stations.first);

      expect(message, 'Parada treta de les desades.');
      expect(viewModel.stations.map((s) => s.stationId), ['s2']);
      expect(stationsApi.server.map((s) => s.stationId), ['s2']);
      expect(viewModel.departuresOf('s1'), isNull);
    });

    test('si falla, la parada torna i es diu el motiu', () async {
      final viewModel = await make(initialStations: [_stop('s1')]);
      await viewModel.load();
      stationsApi.error = const FavouriteStationsException('Sense xarxa.');

      final message = await viewModel.removeStation(viewModel.stations.single);

      expect(message, 'Sense xarxa.');
      expect(viewModel.stations.map((s) => s.stationId), ['s1']);
    });

    test('treure una parada que ja no hi és no la torna a desar', () async {
      final viewModel = await make(initialStations: [_stop('s1')]);
      await viewModel.load();
      final station = viewModel.stations.single;
      await viewModel.removeStation(station);

      expect(await viewModel.removeStation(station), isNull);

      expect(viewModel.stations, isEmpty);
      expect(stationsApi.creates, 0);
    });

    test('treu una línia', () async {
      final viewModel = await make(initialLines: [_l3]);
      await viewModel.load();

      expect(await viewModel.removeLine(_l3), 'Línia treta de les desades.');

      expect(viewModel.lines, isEmpty);
      expect(await storage.load('u1'), isEmpty);
      expect(await viewModel.removeLine(_l3), isNull);
    });

    test('el que es desa des d’una fitxa apareix a la llista', () async {
      final viewModel = await make();
      await viewModel.load();

      await stations.toggle(stationId: 's9', name: 'Nova');
      await lines.toggle(_l3);
      await pumpEventQueue();

      expect(viewModel.stations.map((s) => s.stationId), ['s9']);
      expect(viewModel.lines, [_l3]);
    });
  });

  test('després de dispose no es notifica', () async {
    final viewModel = await make(initialStations: [_stop('s1')]);
    await viewModel.load();
    var notified = 0;
    viewModel
      ..addListener(() => notified++)
      ..dispose();

    await stations.toggle(stationId: 's2', name: 'X');
    await pumpEventQueue();

    expect(notified, 0);
  });
}
