import 'dart:convert';

import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/report_content_sheet.dart';
import 'package:app_mobilicat/features/moderation/widgets/reported_content_placeholder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../moderation/fixtures/moderation_fixture.dart';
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

Map<String, Object?> _incident(
  String id,
  String description, {
  bool isMine = false,
  String source = 'COMMUNITY',
}) => {
  'incidentId': id,
  'type': 'DELAY',
  'source': source,
  'status': 'ACTIVE',
  'routeId': 'r3',
  'description': description,
  'isMine': isMine,
  'votes': {'useful': 0, 'not_useful': 0},
  'my_vote': null,
};

/// Denunciar incidències d'altres usuaris des de la fitxa de línia (US #276).
void main() {
  late IncidentsService previousIncidents;
  late ModerationStore previousModeration;
  late ModerationStore moderation;
  late List<http.Request> reports;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previousIncidents = IncidentsService.instance;
    previousModeration = ModerationStore.instance;
  });
  tearDown(() {
    IncidentsService.instance = previousIncidents;
    ModerationStore.instance = previousModeration;
  });

  Future<void> pumpLine(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final session = (await tester.runAsync(testSession))!;
    IncidentsService.instance = IncidentsService(
      client: MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(
            jsonEncode([
              _incident('i1', 'Diu que hi ha vaga i no és veritat'),
              _incident('i2', 'La meva incidència', isMine: true),
              _incident('i3', 'Avís de TMB', source: 'OFFICIAL'),
            ]),
          ),
          200,
        ),
      ),
      session: session,
    );
    reports = [];
    moderation = (await tester.runAsync(
      () => testModerationStore(requests: reports),
    ))!;
    ModerationStore.instance = moderation;

    final api = StopsApiService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(api.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LineDetailSheetContent(
            scrollController: ScrollController(),
            stop: _stop,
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
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Incidències'));
    await tester.pumpAndSettle();
  }

  testWidgets('només les incidències d’altres usuaris tenen el menú', (
    tester,
  ) async {
    await pumpLine(tester);

    expect(find.text('Diu que hi ha vaga i no és veritat'), findsOneWidget);
    expect(find.text('La meva incidència'), findsOneWidget);
    expect(find.text('Avís de TMB'), findsOneWidget);
    expect(find.byKey(const Key('incident-menu')), findsOneWidget);
  });

  testWidgets('denunciar-la l’amaga, i es pot tornar a mostrar', (
    tester,
  ) async {
    await pumpLine(tester);

    await tester.tap(find.byKey(const Key('incident-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('incident-menu-report')));
    await tester.pumpAndSettle();

    expect(find.text('Denunciar incidència'), findsOneWidget);
    await tester.tap(
      find.byKey(ReportContentSheet.reasonKey(ReportReason.misinformation)),
    );
    await tester.pump();
    await tester.tap(find.byKey(ReportContentSheet.sendKey));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(jsonDecode(reports.single.body), {
      'targetType': 'INCIDENT',
      'targetId': 'i1',
      'reason': 'MISINFORMATION',
    });
    expect(find.text('Diu que hi ha vaga i no és veritat'), findsNothing);
    expect(find.byType(ReportedContentPlaceholder), findsOneWidget);

    await tester.tap(find.byKey(ReportedContentPlaceholder.showKey));
    await tester.pump();
    expect(find.text('Diu que hi ha vaga i no és veritat'), findsOneWidget);
  });
}
