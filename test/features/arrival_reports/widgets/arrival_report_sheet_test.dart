import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/arrival_reports/model/arrival_report.dart';
import 'package:app_mobilicat/features/arrival_reports/services/arrival_reports_api_service.dart';
import 'package:app_mobilicat/features/arrival_reports/widgets/arrival_report_sheet.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _now = DateTime(2026, 12, 12, 8);

LineArrival _arrival(
  String line,
  String destination,
  int minutes, {
  String? routeId = 'default',
  DepartureStatus status = DepartureStatus.scheduled,
  bool? directionId,
}) => LineArrival(
  line: line,
  destination: destination,
  routeId: routeId == 'default' ? 'r-$line' : routeId,
  scheduledTime: _now.add(Duration(minutes: minutes)),
  status: status,
  directionId: directionId,
);

void main() {
  group('arrivalReportCandidates', () {
    test('només les de prop d’ara, amb routeId i en marxa, per hora', () {
      final result = arrivalReportCandidates([
        _arrival('R6', 'Tard', 16),
        _arrival('R5', 'Igualada', 12),
        _arrival('R4', 'Fa temps', -11),
        _arrival('R3', 'Fa poc', -9),
        _arrival('R2', 'Sense ruta', 2, routeId: null),
        _arrival('R1', 'Cancel·lat', 3, status: DepartureStatus.cancelled),
        const LineArrival(line: 'R0', destination: 'Sense hora', routeId: 'r'),
      ], now: _now);

      expect(result.map((a) => a.line), ['R3', 'R5']);
    });
  });

  group('ArrivalReportSheet', () {
    Future<void> pumpSheet(
      WidgetTester tester, {
      required List<LineArrival> departures,
      required Future<ArrivalReportResult> Function(LineArrival) onSubmit,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArrivalReportSheet(
              subtitle: 'Sants',
              departures: departures,
              onSubmit: onSubmit,
            ),
          ),
        ),
      );
    }

    final departures = [
      _arrival('R5', 'Igualada', 2),
      _arrival('R6', 'Manresa', 6),
    ];

    testWidgets('llista les sortides i no es pot enviar sense triar', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (_) async => const ArrivalReportResult(),
      );

      expect(find.text('Quin vehicle acaba d’arribar?'), findsOneWidget);
      expect(find.text('Sants'), findsOneWidget);
      expect(find.text('R5'), findsOneWidget);
      expect(find.text('Igualada'), findsOneWidget);
      expect(find.text('Manresa'), findsOneWidget);
      final confirm = tester.widget<FilledButton>(
        find.byKey(ArrivalReportSheet.confirmKey),
      );
      expect(confirm.onPressed, isNull);
    });

    testWidgets('sense sortides, missatge buit', (tester) async {
      await pumpSheet(
        tester,
        departures: const [],
        onSubmit: (_) async => const ArrivalReportResult(),
      );

      expect(
        find.text(
          'No hi ha cap sortida propera de la qual es pugui '
          'reportar l’arribada.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(ArrivalReportSheet.confirmKey), findsNothing);
    });

    testWidgets('publicat: resum i missatge d’estat', (tester) async {
      final sent = <LineArrival>[];
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (departure) async {
          sent.add(departure);
          return ArrivalReportResult.tryParse({
            'headsign': 'Igualada',
            'scheduledArrival': '2026-12-12T08:05:00+01:00',
            'delaySeconds': 252,
            'status': 'PUBLISHED',
          })!;
        },
      );

      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(1)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();

      expect(sent.single.line, 'R6');
      expect(
        find.textContaining(
          RegExp(r'^Reportat: \d\d:\d\d cap a Igualada, \+4 min$'),
        ),
        findsOneWidget,
      );
      expect(find.text('Publicat. Gràcies per ajudar!'), findsOneWidget);
      expect(find.byKey(ArrivalReportSheet.closeKey), findsOneWidget);
    });

    testWidgets('pendent: avís i, sense camps, la sortida triada', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (_) async =>
            const ArrivalReportResult(status: ArrivalReportStatus.pending),
      );

      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();

      expect(find.text('Reportat: cap a Igualada'), findsOneWidget);
      expect(
        find.text('Pendent: es publicarà quan altres usuaris ho confirmin.'),
        findsOneWidget,
      );
    });

    testWidgets('ambigu: afegeix la nota', (tester) async {
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (_) async => ArrivalReportResult.tryParse({
          'status': 'PUBLISHED',
          'isAmbiguous': true,
        })!,
      );

      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();

      expect(
        find.text('Pot ser que fos un altre vehicle de la mateixa línia.'),
        findsOneWidget,
      );
    });

    testWidgets('no ambigu: sense nota', (tester) async {
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (_) async => ArrivalReportResult.tryParse({
          'status': 'PUBLISHED',
          'isAmbiguous': false,
        })!,
      );

      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();

      expect(find.byKey(ArrivalReportSheet.resultKey), findsOneWidget);
      expect(find.byKey(ArrivalReportSheet.ambiguousKey), findsNothing);
    });

    testWidgets('compte bloquejat: error i diàleg de bloqueig', (tester) async {
      final previous = ModerationStore.instance;
      ModerationStore.instance = ModerationStore();
      addTearDown(() => ModerationStore.instance = previous);
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (_) async => throw const ArrivalReportException(
          ArrivalReportErrorKind.accountBlocked,
        ),
      );

      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();

      expect(find.text('El teu compte està bloquejat.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('estat desconegut: no mostra cap avís d’estat', (tester) async {
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (_) async => const ArrivalReportResult(),
      );

      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();

      expect(find.byKey(ArrivalReportSheet.resultKey), findsOneWidget);
      expect(find.byKey(ArrivalReportSheet.statusKey), findsNothing);
    });

    testWidgets('409: mostra l’error i es pot reintentar', (tester) async {
      var calls = 0;
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (_) async {
          calls++;
          throw const ArrivalReportException(
            ArrivalReportErrorKind.alreadyReported,
          );
        },
      );

      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Ja has reportat l’arribada d’aquest vehicle en aquesta parada.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(ArrivalReportSheet.resultKey), findsNothing);

      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(calls, 2);
    });

    testWidgets('mentre envia, mostra càrrega i no es pot tornar a enviar', (
      tester,
    ) async {
      final completer = Completer<ArrivalReportResult>();
      var calls = 0;
      await pumpSheet(
        tester,
        departures: departures,
        onSubmit: (_) {
          calls++;
          return completer.future;
        },
      );

      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final confirm = tester.widget<FilledButton>(
        find.byKey(ArrivalReportSheet.confirmKey),
      );
      expect(confirm.onPressed, isNull);
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pump();
      expect(calls, 1);

      completer.complete(const ArrivalReportResult());
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('showArrivalReportSheet', () {
    Future<List<Map<String, dynamic>>> sendFor(
      WidgetTester tester,
      LineArrival departure,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      final bodies = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{"status":"PUBLISHED"}', 201);
      });
      final session = SessionService(client: client);
      await session.signIn(accessToken: 'tok', refreshToken: 'ref');
      final service = ArrivalReportsApiService(
        client: client,
        session: session,
      );
      final stop = Stop(
        id: 'stop-1',
        name: 'Sants',
        latitude: 41,
        longitude: 2,
        arrivals: [departure],
      );

      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );
      unawaited(
        showArrivalReportSheet(
          context,
          stop: stop,
          service: service,
          now: _now,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ArrivalReportSheet.departureKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(ArrivalReportSheet.confirmKey));
      await tester.pumpAndSettle();
      return bodies;
    }

    testWidgets('envia directionId de la sortida', (tester) async {
      final bodies = await sendFor(
        tester,
        _arrival('R5', 'Igualada', 2, directionId: true),
      );
      expect(bodies.single['directionId'], true);
    });

    testWidgets('sense directionId a la sortida, no l’envia', (tester) async {
      final bodies = await sendFor(tester, _arrival('R5', 'Igualada', 2));
      expect(bodies.single.containsKey('directionId'), isFalse);
      expect(bodies.single['routeId'], 'r-R5');
      expect(bodies.single['stopId'], 'stop-1');
    });

    testWidgets('en una estació, envia l’andà de la sortida', (tester) async {
      final bodies = await sendFor(
        tester,
        LineArrival(
          line: 'T4',
          destination: 'Verdaguer',
          routeId: 'r-T4',
          stopId: 'stop-2',
          scheduledTime: _now.add(const Duration(minutes: 2)),
        ),
      );
      expect(bodies.single['stopId'], 'stop-2');
    });
  });
}
