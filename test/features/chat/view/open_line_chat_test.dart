import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/chat/view/open_line_chat.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_lines_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/fake_stations_api.dart';
import '../../routes/fixtures/session_fixture.dart';

/// Accés al xat des de la fitxa de parada i de línia (#268).
void main() {
  late StopsApiService api;
  late SessionService session;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = StopsApiService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(api.dispose);
    // En lloc del xat de veritat (que es connectaria al servidor).
    chatScreenBuilder = (line) =>
        Scaffold(body: Text('Xat ${line.routeId} ${line.name}'));
  });

  Future<void> prepare(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    session = (await tester.runAsync(testSession))!;
    final stations = FavouriteStationsStore(
      service: FakeStationsApi(session),
      session: session,
    );
    addTearDown(stations.dispose);
    FavouriteStationsStore.instance = stations;
    final lines = FavouriteLinesStore(session: session);
    addTearDown(lines.dispose);
    FavouriteLinesStore.instance = lines;
  }

  Future<void> pumpStop(WidgetTester tester, Stop stop) async {
    await prepare(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StopModalContent(
            initialStop: stop,
            stopsApiService: api,
            getLineColor: (_) => Colors.green,
            onSelectLine: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Stop stopWith(Map<String, String> routeIds) => Stop(
    id: 's1',
    name: 'Sants Estació',
    latitude: 41.379,
    longitude: 2.14,
    transportType: 'subway',
    lines: routeIds.keys.toList(),
    routeIds: routeIds,
  );

  final chatButton = find.byTooltip('Xat de la línia');

  group('fitxa de parada', () {
    testWidgets('amb una sola línia, obre el seu xat directament', (
      tester,
    ) async {
      await pumpStop(tester, stopWith({'L3': 'r3'}));

      await tester.tap(chatButton);
      await tester.pumpAndSettle();

      expect(find.text('Xat r3 L3'), findsOneWidget);
    });

    testWidgets('amb diverses línies, primer es tria la línia', (tester) async {
      await pumpStop(tester, stopWith({'L3': 'r3', 'L5': 'r5'}));

      await tester.tap(chatButton);
      await tester.pumpAndSettle();

      expect(find.text('Xat de quina línia?'), findsOneWidget);
      expect(find.text('Xat de la línia L3'), findsOneWidget);
      expect(find.text('Xat de la línia L5'), findsOneWidget);

      await tester.tap(find.text('Xat de la línia L5'));
      await tester.pumpAndSettle();

      expect(find.text('Xat r5 L5'), findsOneWidget);
    });

    testWidgets('sense línies amb id no hi ha botó de xat', (tester) async {
      await pumpStop(
        tester,
        const Stop(
          id: 's1',
          name: 'Parada',
          latitude: 41.38,
          longitude: 2.17,
          lines: ['L3'],
        ),
      );
      expect(chatButton, findsNothing);
    });
  });

  testWidgets('la fitxa de línia obre el xat de la línia', (tester) async {
    await prepare(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LineDetailSheetContent(
            scrollController: ScrollController(),
            stop: stopWith({'L3': 'r3'}),
            lineName: 'L3',
            lineColor: const Color(0xFF4CAF50),
            isBus: false,
            lineArrivals: const [],
            linePunctuality: const LinePunctuality(line: 'L3', days: []),
            initialDirections: const [],
            stopsApiService: api,
            onBackPressed: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(chatButton);
    await tester.pumpAndSettle();

    expect(find.text('Xat r3 L3'), findsOneWidget);
  });
}
