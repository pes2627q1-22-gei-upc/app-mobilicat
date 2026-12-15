import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/services/favourite_lines_local_storage.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';
import 'package:app_mobilicat/features/routes/view/favourites_screen.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_lines_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourites_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  name: 'Bicing Sants',
  isBikeStation: true,
  agencyId: 'bicing',
  point: LatLng(41.4, 2.2),
);

const _l3 = FavouriteLine(
  agencyId: _agency,
  routeId: 'r3',
  name: 'L3',
  colorValue: 0xFF32AC44,
  operatorName: 'TMB Metro',
);

late SessionService _session;
late FakeStationsApi _stationsApi;
late FakeStopsServer _server;
late FavouriteStationsStore _stations;
late FavouriteLinesStore _lines;
late FavouritesViewModel _viewModel;

final _openedStops = <Stop>[];
final _openedLines = <FavouriteLine>[];
final _shownBikes = <FavouriteStation>[];

Future<void> _pump(
  WidgetTester tester, {
  bool signedIn = true,
  List<FavouriteStation> stations = const [],
  List<FavouriteLine> lines = const [],
  Size size = const Size(400, 800),
  double textScale = 1,
  bool withCallbacks = true,
  void Function()? beforePump,
  bool settle = true,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  _session = (await tester.runAsync(() => testSession(signedIn: signedIn)))!;
  // La pantalla de login també fa servir la sessió global.
  SessionService.instance = _session;
  _server = FakeStopsServer();
  _stationsApi = FakeStationsApi(_session, stations);
  _stations = FavouriteStationsStore(service: _stationsApi, session: _session);
  const storage = FavouriteLinesLocalStorage();
  final userId = _session.userId;
  if (userId != null) await tester.runAsync(() => storage.save(userId, lines));
  _lines = FavouriteLinesStore(storage: storage, session: _session);
  _viewModel = FavouritesViewModel(
    stations: _stations,
    lines: _lines,
    stopsApi: StopsApiService(client: _server.client),
    session: _session,
  );
  addTearDown(() {
    _viewModel.dispose();
    _stations.dispose();
    _lines.dispose();
  });
  _openedStops.clear();
  _openedLines.clear();
  _shownBikes.clear();
  beforePump?.call();

  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: FavouritesScreen(
        viewModel: _viewModel,
        onOpenStop: withCallbacks ? _openedStops.add : null,
        onOpenLine: withCallbacks ? _openedLines.add : null,
        onShowPoint: withCallbacks ? _shownBikes.add : null,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final previousSession = SessionService.instance;
  final previousInbox = MapTargetInbox.instance;
  tearDown(() {
    SessionService.instance = previousSession;
    MapTargetInbox.instance = previousInbox;
  });

  testWidgets('sense sessió demana iniciar-la i obre el login', (tester) async {
    await _pump(tester, signedIn: false, size: const Size(800, 1400));

    expect(
      find.text('Inicia sessió per veure les teves parades i línies desades'),
      findsOneWidget,
    );

    await tester.tap(find.text('Inicia sessió'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('sense res desat explica com desar', (tester) async {
    await _pump(tester);

    expect(
      find.text('Encara no tens parades ni línies desades'),
      findsOneWidget,
    );
    expect(find.textContaining('punt de llibre'), findsOneWidget);
    expect(find.text('Parades'), findsNothing);
  });

  testWidgets('mostra les seccions Parades i Línies', (tester) async {
    await _pump(tester, stations: [_stop('s1'), _bike], lines: [_l3]);

    expect(find.text('Parades'), findsOneWidget);
    expect(find.text('Línies'), findsOneWidget);
    expect(find.text('Casa s1'), findsOneWidget);
    expect(find.text('Parada s1'), findsOneWidget);
    expect(find.text('Bicing Sants'), findsOneWidget);
    expect(find.text('TMB Metro'), findsOneWidget);
    expect(find.text('L3'), findsOneWidget);
    // Un punt de llibre per cada fila.
    expect(find.byTooltip('Treu de les desades'), findsNWidgets(3));
  });

  testWidgets('cada parada mostra les seves tres properes sortides', (
    tester,
  ) async {
    await _pump(tester, stations: [_stop('s1'), _bike]);

    // Línia, destinació i hora; només tres (n'hi ha quatre al servidor).
    expect(find.text('Destí 0'), findsOneWidget);
    expect(find.text('Destí 1'), findsOneWidget);
    expect(find.text('Destí 2'), findsOneWidget);
    expect(find.text('Destí 3'), findsNothing);
    expect(find.text('L1'), findsWidgets);
    expect(find.text('L2'), findsWidgets);
    // Compte enrere del quadre de control: «3 min», sense «En» (#135).
    expect(find.text('3 min'), findsOneWidget);
    // L'estació de bicicletes no té sortides.
    expect(_server.requests.where((p) => p.contains('b1')), isEmpty);
  });

  group('avís de temps teòric (#137)', () {
    const notice = 'Horari previst: no hi ha dades en temps real';

    Color? countdownColor(WidgetTester tester) =>
        tester.widget<Text>(find.text('3 min')).style?.color;

    testWidgets('sense temps real, avisa i els temps són en gris', (
      tester,
    ) async {
      await _pump(tester, stations: [_stop('s1')]);

      expect(find.text(notice), findsOneWidget);
      expect(countdownColor(tester), departureScheduledColor);
    });

    testWidgets('amb temps real no hi ha avís i els temps són en verd', (
      tester,
    ) async {
      await _pump(
        tester,
        stations: [_stop('s1')],
        beforePump: () => _server.realtime.add('s1'),
      );

      expect(find.text(notice), findsNothing);
      expect(countdownColor(tester), departureLiveColor);
    });
  });

  testWidgets('una parada sense sortides ho diu', (tester) async {
    await _pump(
      tester,
      stations: [_stop('s1')],
      beforePump: () => _server.minutesByStop['s1'] = [],
    );

    expect(find.text('No hi ha pròximes sortides.'), findsOneWidget);
  });

  testWidgets('si les sortides d’una parada fallen, les altres es veuen', (
    tester,
  ) async {
    await _pump(
      tester,
      stations: [_stop('s1'), _stop('s2')],
      beforePump: () => _server.failing.add('s1'),
    );

    expect(find.text('No s’han pogut carregar les sortides'), findsOneWidget);
    expect(find.text('Destí 0'), findsOneWidget);
    // Les dues parades són a la llista.
    expect(find.text('Casa s1'), findsOneWidget);
    expect(find.text('Casa s2'), findsOneWidget);
  });

  testWidgets('mentre carreguen les sortides hi ha un indicador', (
    tester,
  ) async {
    final gate = Completer<void>();
    await _pump(
      tester,
      stations: [_stop('s1')],
      beforePump: () => _server.gates['s1'] = gate,
      settle: false,
    );

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Casa s1'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Destí 0'), findsOneWidget);
  });

  group('treure de les desades', () {
    testWidgets('treu una parada amb el punt de llibre i ho diu', (
      tester,
    ) async {
      await _pump(tester, stations: [_stop('s1'), _stop('s2')]);

      await tester.tap(find.byTooltip('Treu de les desades').first);
      await tester.pumpAndSettle();

      expect(find.text('Casa s1'), findsNothing);
      expect(find.text('Casa s2'), findsOneWidget);
      expect(find.text('Parada treta de les desades.'), findsOneWidget);
      expect(_stationsApi.server.map((s) => s.stationId), ['s2']);
    });

    testWidgets('treu una línia amb el punt de llibre', (tester) async {
      await _pump(tester, lines: [_l3]);

      await tester.tap(find.byTooltip('Treu de les desades'));
      await tester.pumpAndSettle();

      expect(find.text('TMB Metro'), findsNothing);
      expect(find.text('Línia treta de les desades.'), findsOneWidget);
      // Ara no hi ha res: es veu el buit.
      expect(
        find.text('Encara no tens parades ni línies desades'),
        findsOneWidget,
      );
    });

    testWidgets('si treure falla, la parada es queda i es diu el motiu', (
      tester,
    ) async {
      await _pump(tester, stations: [_stop('s1')]);
      _stationsApi.error = const FavouriteStationsException('Sense xarxa.');

      await tester.tap(find.byTooltip('Treu de les desades'));
      await tester.pumpAndSettle();

      expect(find.text('Casa s1'), findsOneWidget);
      expect(find.text('Sense xarxa.'), findsOneWidget);
    });

    testWidgets('la parada desapareix d’immediat, sense esperar el servidor', (
      tester,
    ) async {
      await _pump(tester, stations: [_stop('s1')]);
      _stationsApi.gate = Completer<void>();

      await tester.tap(find.byTooltip('Treu de les desades'));
      await tester.pump();

      expect(find.text('Casa s1'), findsNothing);

      _stationsApi.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Parada treta de les desades.'), findsOneWidget);
    });
  });

  group('errors', () {
    testWidgets('si falla tot, hi ha un error amb reintent que no és el buit', (
      tester,
    ) async {
      await _pump(
        tester,
        stations: [_stop('s1')],
        lines: [_l3],
        beforePump: () {
          _stationsApi.error = const FavouriteStationsException('Error.');
          SharedPreferences.setMockInitialValues({
            FavouriteLinesLocalStorage.keyFor('u1'): 'no és JSON',
          });
        },
      );

      expect(
        find.text('No s’han pogut carregar els teus desats.'),
        findsOneWidget,
      );
      expect(
        find.text('Encara no tens parades ni línies desades'),
        findsNothing,
      );

      _stationsApi.error = null;
      SharedPreferences.setMockInitialValues({});
      await tester.tap(find.text('Torna-ho a provar'));
      await tester.pumpAndSettle();

      expect(find.text('Casa s1'), findsOneWidget);
    });

    testWidgets('si fallen només les parades, es veuen les línies', (
      tester,
    ) async {
      await _pump(
        tester,
        lines: [_l3],
        beforePump: () =>
            _stationsApi.error = const FavouriteStationsException('Error.'),
      );

      expect(find.text('No s’han pogut carregar les parades.'), findsOneWidget);
      expect(find.text('TMB Metro'), findsOneWidget);
      expect(find.text('Torna-ho a provar'), findsOneWidget);

      _stationsApi.server = [_stop('s1')];
      _stationsApi.error = null;
      await tester.tap(find.text('Torna-ho a provar'));
      await tester.pumpAndSettle();

      expect(find.text('No s’han pogut carregar les parades.'), findsNothing);
      expect(find.text('Casa s1'), findsOneWidget);
      expect(find.text('TMB Metro'), findsOneWidget);
    });
  });

  testWidgets('tirar cap avall torna a carregar', (tester) async {
    await _pump(tester, stations: [_stop('s1')]);
    final fetches = _stationsApi.fetches;
    final departures = _server.count('/departures/');

    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(_stationsApi.fetches, fetches + 1);
    expect(_server.count('/departures/'), departures + 1);
  });

  group('tocar', () {
    testWidgets('una parada l’obre al mapa', (tester) async {
      await _pump(tester, stations: [_stop('s1')]);

      await tester.tap(find.text('Casa s1'));
      await tester.pump();

      expect(_openedStops, hasLength(1));
      expect(_openedStops.single.id, 's1');
      expect(_openedStops.single.agencyId, _agency);
    });

    testWidgets('una línia l’obre al mapa', (tester) async {
      await _pump(tester, lines: [_l3]);

      await tester.tap(find.text('TMB Metro'));
      await tester.pump();

      expect(_openedLines, [_l3]);
    });

    testWidgets('una estació de bicicletes mostra el punt al mapa', (
      tester,
    ) async {
      await _pump(tester, stations: [_bike]);

      await tester.tap(find.text('Bicing Sants'));
      await tester.pump();

      expect(_shownBikes, [_bike]);
      expect(_openedStops, isEmpty);
    });

    testWidgets('una parada que no es pot resoldre ho diu i es pot treure', (
      tester,
    ) async {
      await _pump(tester, stations: [_stop('s1', agencyId: null)]);

      expect(find.text('Casa s1'), findsOneWidget);
      await tester.tap(find.text('Casa s1'));
      await tester.pump();

      expect(_openedStops, isEmpty);
      expect(
        find.text('Aquesta parada no es pot obrir al mapa.'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Treu de les desades'));
      await tester.pumpAndSettle();
      expect(find.text('Casa s1'), findsNothing);
    });

    testWidgets('per defecte deixa la petició a la bústia del mapa', (
      tester,
    ) async {
      final inbox = MapTargetInbox();
      MapTargetInbox.instance = inbox;
      await _pump(
        tester,
        stations: [_stop('s1'), _bike],
        lines: [_l3],
        withCallbacks: false,
      );

      await tester.tap(find.text('Casa s1'));
      await tester.pump();
      expect(inbox.requests.value, isA<OpenStopRequest>());
      expect((inbox.requests.value! as OpenStopRequest).stop.id, 's1');

      await tester.tap(find.text('TMB Metro'));
      await tester.pump();
      expect(inbox.requests.value, isA<OpenLineRequest>());
      expect((inbox.requests.value! as OpenLineRequest).line, _l3);

      await tester.tap(find.text('Bicing Sants'));
      await tester.pump();
      expect(inbox.requests.value, isA<ShowPointRequest>());
      // Una estació desada també n'obre la fitxa.
      final request = inbox.requests.value! as ShowPointRequest;
      expect(request.opensBikeStation, isTrue);
      expect(request.agencyId, _bike.agencyId);
      expect(request.stationId, _bike.stationId);
    });
  });

  testWidgets('en tancar sessió es passa a la pantalla de sessió', (
    tester,
  ) async {
    await _pump(tester, stations: [_stop('s1')]);
    expect(find.text('Casa s1'), findsOneWidget);

    await tester.runAsync(_session.signOut);
    await tester.pumpAndSettle();

    expect(find.text('Casa s1'), findsNothing);
    expect(find.text('Inicia sessió'), findsOneWidget);
  });

  group('pantalles estretes', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('sense desbordaments amb text x$scale', (tester) async {
        const longStop = FavouriteStation(
          stationId: 's9',
          name: 'Una parada amb un nom desmesuradament llarg per a la pantalla',
          stationName: 'Un altre nom real igualment molt llarg i incòmode',
          agencyId: _agency,
          point: LatLng(41.38, 2.17),
        );
        const longLine = FavouriteLine(
          agencyId: _agency,
          routeId: 'r9',
          name: 'LINIA-MOLT-LLARGA',
          colorValue: 0xFF1E88E5,
          operatorName: 'Un operador amb un nom molt llarg que no hi cap',
        );
        await _pump(
          tester,
          stations: [longStop],
          lines: [longLine],
          size: const Size(320, 640),
          textScale: scale,
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(FavouritesScreen), findsOneWidget);
      });
    }
  });
}
