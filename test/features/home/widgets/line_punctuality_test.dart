import 'dart:convert';

import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Pestanya «Puntualitat» de la fitxa d'una línia (US #34).
void main() {
  const path = '/delays/tmb/r3';

  Future<List<String>> pump(
    WidgetTester tester,
    http.Response Function() answer,
  ) async {
    final requested = <String>[];
    final api = StopsApiService(
      client: MockClient((request) async {
        requested.add(request.url.path);
        return request.url.path == path ? answer() : http.Response('{}', 200);
      }),
    );
    addTearDown(api.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LineDetailSheetContent(
            scrollController: ScrollController(),
            stop: const Stop(
              id: 's1',
              name: 'Palau Reial',
              latitude: 41.3866,
              longitude: 2.1170,
              agencyId: 'tmb',
              routeIds: {'L3': 'r3'},
            ),
            lineName: 'L3',
            lineColor: Colors.green,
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
    expect(requested, isNot(contains(path)));
    await tester.ensureVisible(find.text('Puntualitat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Puntualitat'));
    await tester.pumpAndSettle();
    expect(requested.where((p) => p == path), hasLength(1));
    return requested;
  }

  testWidgets('una barra per cada dia amb dades', (tester) async {
    await pump(
      tester,
      () => http.Response(
        jsonEncode({
          'days': [
            {'weekday': 1, 'onTimePercentage': 92, 'sampleSize': 840},
            {'weekday': 6, 'onTimePercentage': 71, 'sampleSize': 120},
            {'weekday': 9, 'onTimePercentage': 71},
          ],
        }),
        200,
      ),
    );

    expect(find.text('Dl.'), findsOneWidget);
    expect(find.text('92%'), findsOneWidget);
    expect(find.text('Ds.'), findsOneWidget);
    expect(find.text('71%'), findsOneWidget);
    expect(find.bySemanticsLabel('Dilluns: 92% puntual'), findsOneWidget);
    final fills = find.byKey(PunctualityBar.fillKey);
    expect(
      [for (var i = 0; i < 2; i++) tester.getSize(fills.at(i)).height],
      [
        moreOrLessEquals(PunctualityBar.height * 0.92),
        moreOrLessEquals(PunctualityBar.height * 0.71),
      ],
    );
  });

  testWidgets('els set dies caben en una pantalla estreta', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(
      tester,
      () => http.Response(
        jsonEncode({
          'days': [
            for (var day = 1; day <= 7; day++)
              {'weekday': day, 'onTimePercentage': 100, 'sampleSize': 50},
          ],
        }),
        200,
      ),
    );
    expect(find.byType(PunctualityBar), findsNWidgets(7));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sense prou dades ho diu', (tester) async {
    await pump(tester, () => http.Response('{"days":[]}', 200));
    expect(
      find.text('Encara no hi ha prou dades de puntualitat'),
      findsOneWidget,
    );
  });

  testWidgets('si falla ho diu i torna a provar en tornar-hi', (tester) async {
    final requested = await pump(tester, () => http.Response('', 500));
    expect(find.text('No s’ha pogut carregar la puntualitat.'), findsOneWidget);

    await tester.tap(find.text('Parades'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Puntualitat'));
    await tester.pumpAndSettle();
    expect(requested.where((p) => p == path), hasLength(2));
  });
}
