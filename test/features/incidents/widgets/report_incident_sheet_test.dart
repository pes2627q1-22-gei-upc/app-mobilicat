import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/incidents/widgets/report_incident_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<IncidentReport> sent;
  IncidentsException? failWith;

  setUp(() {
    sent = [];
    failWith = null;
  });

  Future<void> pump(
    WidgetTester tester, {
    IncidentTargetKind kind = IncidentTargetKind.stop,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportIncidentSheet(
            targetKind: kind,
            stopId: 'st-1',
            routeId: 'rt-1',
            targetLabel: kind == IncidentTargetKind.stop ? 'Palau Reial' : 'L3',
            onSubmit: (report) async {
              if (failWith != null) throw failWith!;
              sent.add(report);
            },
          ),
        ),
      ),
    );
  }

  testWidgets('ofereix els tipus del backend i cap gravetat', (tester) async {
    await pump(tester);

    for (final label in [
      'Retard',
      'Tall de servei',
      'Desviament',
      'Trànsit',
      'Altres',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Gravetat'), findsNothing);
    expect(find.text('Palau Reial'), findsOneWidget);
  });

  testWidgets('la descripció és obligatòria', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Enviar avís'));
    await tester.pumpAndSettle();

    expect(find.text('Explica breument què passa.'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('des d’una parada envia el tipus, la descripció i stopId', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(find.text('Desviament'));
    await tester.enterText(
      find.byKey(ReportIncidentSheet.descriptionKey),
      'Parada traslladada',
    );
    await tester.tap(find.text('Enviar avís'));
    await tester.pumpAndSettle();

    expect(sent.single.toJson(), {
      'type': 'DETOUR',
      'description': 'Parada traslladada',
      'stopId': 'st-1',
    });
  });

  testWidgets('des d’una línia envia routeId', (tester) async {
    await pump(tester, kind: IncidentTargetKind.line);

    await tester.enterText(
      find.byKey(ReportIncidentSheet.descriptionKey),
      'Va amb retard',
    );
    await tester.tap(find.text('Enviar avís'));
    await tester.pumpAndSettle();

    expect(sent.single.toJson(), {
      'type': 'DELAY',
      'description': 'Va amb retard',
      'routeId': 'rt-1',
    });
  });

  testWidgets('si el backend falla, ho diu', (tester) async {
    failWith = const IncidentsException(IncidentsErrorKind.sessionExpired);
    await pump(tester);

    await tester.enterText(
      find.byKey(ReportIncidentSheet.descriptionKey),
      'Va amb retard',
    );
    await tester.tap(find.text('Enviar avís'));
    await tester.pumpAndSettle();

    expect(
      find.text('La sessió ha caducat. Torna a iniciar sessió.'),
      findsOneWidget,
    );
  });
}
