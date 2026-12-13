import 'dart:async';

import 'package:app_mobilicat/features/arrival_reports/model/arrival_report.dart';
import 'package:app_mobilicat/features/arrival_reports/services/arrival_reports_api_service.dart';
import 'package:app_mobilicat/features/arrival_reports/widgets/arrival_report_sheet.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 12, 8);

LineArrival _arrival(
  String line,
  String destination,
  int minutes, {
  String? routeId = 'default',
  DepartureStatus status = DepartureStatus.scheduled,
}) => LineArrival(
  line: line,
  destination: destination,
  routeId: routeId == 'default' ? 'r-$line' : routeId,
  scheduledTime: _now.add(Duration(minutes: minutes)),
  status: status,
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
}
