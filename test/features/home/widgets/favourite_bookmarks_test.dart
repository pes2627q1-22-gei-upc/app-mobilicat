import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/services/favourite_lines_local_storage.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_lines_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/fake_stations_api.dart';
import '../../routes/fixtures/session_fixture.dart';

const _stop = Stop(
  id: 's1',
  name: 'Palau Reial',
  latitude: 41.3866,
  longitude: 2.1170,
  transportType: 'subway',
  operatorName: 'TMB',
  agencyId: 'tmb',
  routeIds: {'L3': 'r3'},
);

const _savedLine = FavouriteLine(
  agencyId: 'tmb',
  routeId: 'r3',
  name: 'L3',
  colorValue: 0xFF4CAF50,
);

/// Emmagatzematge de línies que es pot aturar o fer fallar.
class _GatedLinesStorage extends FavouriteLinesLocalStorage {
  _GatedLinesStorage([List<FavouriteLine> initial = const []])
    : saved = List.of(initial);

  List<FavouriteLine> saved;
  bool failSave = false;
  Completer<void>? saveGate;

  @override
  Future<List<FavouriteLine>> load(String userId) async => List.of(saved);

  @override
  Future<void> save(String userId, List<FavouriteLine> lines) async {
    await saveGate?.future;
    if (failSave) throw StateError('no es pot escriure');
    saved = List.of(lines);
  }
}

Finder get _bookmarkIcon => find.byWidgetPredicate(
  (widget) =>
      widget is Icon &&
      (widget.icon == Icons.bookmark || widget.icon == Icons.bookmark_border),
);

bool _isFilled(WidgetTester tester) =>
    tester.widget<Icon>(_bookmarkIcon).icon == Icons.bookmark;

void main() {
  late StopsApiService api;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = StopsApiService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(api.dispose);
  });

  Future<SessionService> session(
    WidgetTester tester, {
    bool signedIn = true,
  }) async {
    final result = await tester.runAsync(() => testSession(signedIn: signedIn));
    return result!;
  }

  group('punt de llibre de la fitxa de línia', () {
    late SessionService sessionService;

    Future<FavouriteLinesStore> pumpLine(
      WidgetTester tester, {
      FavouriteLinesLocalStorage? storage,
      bool signedIn = true,
      Stop stop = _stop,
      VoidCallback? onClose,
      Widget Function(Widget sheet)? wrap,
    }) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      sessionService = await session(tester, signedIn: signedIn);
      final store = FavouriteLinesStore(
        storage: storage,
        session: sessionService,
      );
      addTearDown(store.dispose);
      FavouriteLinesStore.instance = store;

      final sheet = LineDetailSheetContent(
        scrollController: ScrollController(),
        stop: stop,
        lineName: 'L3',
        lineColor: const Color(0xFF4CAF50),
        isBus: false,
        lineArrivals: const [],
        linePunctuality: const LinePunctuality(line: 'L3', days: []),
        initialDirections: const [],
        stopsApiService: api,
        onBackPressed: () {},
        onClose: onClose,
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: wrap == null ? sheet : wrap(sheet))),
      );
      await tester.pumpAndSettle();
      return store;
    }

    testWidgets('apareix buida i es desa en tocar-la', (tester) async {
      final store = await pumpLine(tester);

      expect(_isFilled(tester), isFalse);
      expect(find.byTooltip('Desa la línia'), findsOneWidget);
      final icon = tester.widget<Icon>(_bookmarkIcon);
      expect(icon.color, const Color(0xFF2B3A67));
      expect(icon.size, 28);

      await tester.tap(find.byTooltip('Desa la línia'));
      await tester.pumpAndSettle();

      expect(_isFilled(tester), isTrue);
      expect(find.byTooltip('Treu de les desades'), findsOneWidget);
      expect(find.text('Línia desada en aquest dispositiu.'), findsOneWidget);
      final line = store.lines.single;
      expect(line.agencyId, 'tmb');
      expect(line.routeId, 'r3');
      expect(line.name, 'L3');
      expect(line.colorValue, 0xFF4CAF50);
      expect(line.transportType, 'subway');
      expect(line.operatorName, 'TMB');

      await tester.tap(find.byTooltip('Treu de les desades'));
      await tester.pumpAndSettle();

      expect(_isFilled(tester), isFalse);
      expect(find.text('Línia treta de les desades.'), findsOneWidget);
    });

    testWidgets('es veu marcada si ja estava desada', (tester) async {
      await pumpLine(tester, storage: _GatedLinesStorage([_savedLine]));

      expect(_isFilled(tester), isTrue);
      expect(find.byTooltip('Treu de les desades'), findsOneWidget);
    });

    testWidgets('segueix marcada després de recrear l’store', (tester) async {
      await pumpLine(tester);
      await tester.tap(find.byTooltip('Desa la línia'));
      await tester.pumpAndSettle();

      // Es tanca la fitxa i es torna a obrir amb un store nou sobre el disc.
      await tester.pumpWidget(const SizedBox());
      await pumpLine(tester);

      expect(_isFilled(tester), isTrue);
    });

    testWidgets('el canvi és immediat i el botó queda desactivat', (
      tester,
    ) async {
      final storage = _GatedLinesStorage()..saveGate = Completer<void>();
      await pumpLine(tester, storage: storage);

      await tester.tap(find.byTooltip('Desa la línia'));
      await tester.pump();

      expect(_isFilled(tester), isTrue);
      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.bookmark),
      );
      expect(button.onPressed, isNull);

      storage.saveGate!.complete();
      await tester.pumpAndSettle();
      expect(_isFilled(tester), isTrue);
      expect(
        tester
            .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.bookmark))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('si l’escriptura falla, torna a quedar buida i ho avisa', (
      tester,
    ) async {
      final storage = _GatedLinesStorage()
        ..saveGate = Completer<void>()
        ..failSave = true;
      await pumpLine(tester, storage: storage);

      await tester.tap(find.byTooltip('Desa la línia'));
      await tester.pump();
      expect(_isFilled(tester), isTrue);

      storage.saveGate!.complete();
      await tester.pumpAndSettle();

      expect(_isFilled(tester), isFalse);
      expect(
        find.text('No s’ha pogut desar el canvi. Torna-ho a provar.'),
        findsOneWidget,
      );
    });

    testWidgets('sense sessió demana iniciar-la i no canvia res', (
      tester,
    ) async {
      final storage = _GatedLinesStorage([_savedLine]);
      await pumpLine(tester, storage: storage, signedIn: false);

      expect(_isFilled(tester), isFalse);
      await tester.tap(find.byTooltip('Desa la línia'));
      await tester.pumpAndSettle();

      expect(_isFilled(tester), isFalse);
      expect(find.text('Inicia sessió per desar línies.'), findsOneWidget);
      expect(storage.saved, [_savedLine]);
    });

    testWidgets('s’amaga sense routeId o sense agencyId', (tester) async {
      await pumpLine(
        tester,
        stop: _stop.copyWith(routeIds: const {}),
        onClose: () {},
      );
      expect(_bookmarkIcon, findsNothing);
      expect(find.byTooltip('Tancar'), findsOneWidget);

      await pumpLine(
        tester,
        stop: const Stop(
          id: 's1',
          name: 'Palau Reial',
          latitude: 41.3866,
          longitude: 2.1170,
          routeIds: {'L3': 'r3'},
        ),
      );
      expect(_bookmarkIcon, findsNothing);
    });

    testWidgets('el botó de tancar segueix funcionant', (tester) async {
      var closed = 0;
      await pumpLine(tester, onClose: () => closed++);

      expect(find.byTooltip('Desa la línia'), findsOneWidget);
      await tester.tap(find.byTooltip('Tancar'));
      expect(closed, 1);
    });

    testWidgets('la insígnia queda centrada amb i sense botó de tancar', (
      tester,
    ) async {
      await pumpLine(tester, onClose: () {});
      expect(tester.getCenter(find.text('L3')).dx, closeTo(400, 0.5));

      await pumpLine(tester);
      expect(tester.getCenter(find.text('L3')).dx, closeTo(400, 0.5));

      await pumpLine(tester, stop: _stop.copyWith(routeIds: const {}));
      expect(tester.getCenter(find.text('L3')).dx, closeTo(400, 0.5));
    });

    testWidgets('el missatge es veu per sobre d’una fitxa no modal', (
      tester,
    ) async {
      await pumpLine(
        tester,
        wrap: (sheet) => Builder(
          builder: (context) => Column(
            children: [
              TextButton(
                onPressed: () => Scaffold.of(
                  context,
                ).showBottomSheet((_) => SizedBox(height: 500, child: sheet)),
                child: const Text('Obre'),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Obre'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Desa la línia'));
      await tester.pumpAndSettle();

      expect(
        find.text('Línia desada en aquest dispositiu.').hitTestable(),
        findsOneWidget,
      );
    });
  });

  group('punt de llibre de la fitxa de parada', () {
    late SessionService sessionService;
    late FakeStationsApi server;

    Future<FavouriteStationsStore> pumpStop(
      WidgetTester tester, {
      List<FavouriteStation>? initial,
      bool signedIn = true,
      FakeStationsApi? existing,
    }) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      sessionService = await session(tester, signedIn: signedIn);
      server = existing ?? FakeStationsApi(sessionService, initial);
      final store = FavouriteStationsStore(
        service: server,
        session: sessionService,
      );
      addTearDown(store.dispose);
      FavouriteStationsStore.instance = store;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StopModalContent(
              // Sense agencyId no es demanen sortides.
              initialStop: const Stop(
                id: 's1',
                name: 'Palau Reial',
                latitude: 41.3866,
                longitude: 2.1170,
              ),
              stopsApiService: api,
              getLineColor: (_) => Colors.green,
              onSelectLine: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return store;
    }

    testWidgets('apareix buida i es desa d’immediat en tocar-la', (
      tester,
    ) async {
      await pumpStop(tester);
      expect(_isFilled(tester), isFalse);
      expect(find.byTooltip('Desa la parada'), findsOneWidget);
      server.gate = Completer<void>();

      await tester.tap(find.byTooltip('Desa la parada'));
      await tester.pump();

      expect(_isFilled(tester), isTrue);
      expect(find.byTooltip('Treu de les desades'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.bookmark))
            .onPressed,
        isNull,
      );

      server.gate!.complete();
      await tester.pumpAndSettle();

      expect(_isFilled(tester), isTrue);
      expect(find.text('Parada desada. La trobaràs a Rutes.'), findsOneWidget);
    });

    testWidgets('es veu marcada si ja estava desada i es pot treure', (
      tester,
    ) async {
      await pumpStop(
        tester,
        initial: [const FavouriteStation(stationId: 's1', name: 'Palau')],
      );
      expect(_isFilled(tester), isTrue);
      server.gate = Completer<void>();

      await tester.tap(find.byTooltip('Treu de les desades'));
      await tester.pump();
      expect(_isFilled(tester), isFalse);

      server.gate!.complete();
      await tester.pumpAndSettle();
      expect(_isFilled(tester), isFalse);
      expect(find.text('Parada treta de les desades.'), findsOneWidget);
    });

    testWidgets('si desar falla, torna a quedar buida i ho avisa', (
      tester,
    ) async {
      await pumpStop(tester);
      server
        ..gate = Completer<void>()
        ..error = const FavouriteStationsException('Sense connexió.');

      await tester.tap(find.byTooltip('Desa la parada'));
      await tester.pump();
      expect(_isFilled(tester), isTrue);

      server.gate!.complete();
      await tester.pumpAndSettle();

      expect(_isFilled(tester), isFalse);
      expect(find.text('Sense connexió.'), findsOneWidget);
    });

    testWidgets('si treure falla, torna a quedar marcada', (tester) async {
      await pumpStop(
        tester,
        initial: [const FavouriteStation(stationId: 's1', name: 'Palau')],
      );
      server
        ..gate = Completer<void>()
        ..error = Exception('inesperat');

      await tester.tap(find.byTooltip('Treu de les desades'));
      await tester.pump();
      expect(_isFilled(tester), isFalse);

      server.gate!.complete();
      await tester.pumpAndSettle();

      expect(_isFilled(tester), isTrue);
      expect(
        find.text('No s’ha pogut desar el canvi. Torna-ho a provar.'),
        findsOneWidget,
      );
    });

    testWidgets('sense sessió demana iniciar-la i no canvia res', (
      tester,
    ) async {
      await pumpStop(tester, signedIn: false);

      await tester.tap(find.byTooltip('Desa la parada'));
      await tester.pumpAndSettle();

      expect(_isFilled(tester), isFalse);
      expect(find.text('Inicia sessió per desar parades.'), findsOneWidget);
      expect(server.server, isEmpty);
    });

    testWidgets('segueix marcada després de recrear l’store', (tester) async {
      await pumpStop(tester);
      await tester.tap(find.byTooltip('Desa la parada'));
      await tester.pumpAndSettle();
      expect(_isFilled(tester), isTrue);

      // Es tanca la fitxa i es torna a obrir amb un store nou.
      await tester.pumpWidget(const SizedBox());
      await pumpStop(tester, existing: server);

      expect(_isFilled(tester), isTrue);
    });
  });
}
