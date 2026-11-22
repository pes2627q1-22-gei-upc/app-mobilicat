import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../fixtures/sample_itinerary.dart';

final DateTime _day = DateTime(2026, 11, 18);

Future<void> _pumpDetail(
  WidgetTester tester, {
  VoidCallback? onSave,
  List<IncidentReport> userIncidents = const [],
}) async {
  // Pantalla alta perquè tota la llista de trams es construeixi.
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: RouteDetailScreen(
        itinerary: sampleItinerary(_day),
        onSave: onSave,
        showMapTiles: false,
        userIncidents: userIncidents,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('capçalera amb sortida, arribada, durada i transbords', (
    tester,
  ) async {
    await _pumpDetail(tester);

    expect(find.text('09:00 – 09:26'), findsOneWidget);
    expect(find.text('26 min · 1 transbord · 650 m a peu'), findsOneWidget);
    expect(
      find.text('Carrer de Balmes, 12 → Basílica de la Sagrada Família'),
      findsOneWidget,
    );
  });

  testWidgets('mostra els trams en ordre, amb el transbord i les esperes', (
    tester,
  ) async {
    await _pumpDetail(tester);

    // Insígnies de les dues línies (al resum i a la llista).
    expect(find.text('L3'), findsWidgets);
    expect(find.text('L5'), findsWidgets);
    expect(find.text('direcció Trinitat Nova'), findsOneWidget);
    expect(find.text('direcció Vall d’Hebron'), findsOneWidget);

    expect(find.text('Camina 4 min'), findsOneWidget);
    expect(find.text('Espera 4 min'), findsOneWidget);
    expect(find.text('Baixa a Diagonal'), findsOneWidget);
    expect(find.text('Transbord · camina 3 min'), findsOneWidget);
    expect(find.text('Espera 2 min'), findsOneWidget);
    expect(find.text('Baixa a Sagrada Família'), findsOneWidget);
    expect(find.text('Destí'), findsOneWidget);

    // L'ordre de la llista és el de l'itinerari.
    final walkY = tester.getTopLeft(find.text('Camina 4 min')).dy;
    final transferY = tester
        .getTopLeft(find.text('Transbord · camina 3 min'))
        .dy;
    final destinationY = tester.getTopLeft(find.text('Destí')).dy;
    expect(walkY, lessThan(transferY));
    expect(transferY, lessThan(destinationY));
  });

  testWidgets('indica el temps real, el teòric i les incidències', (
    tester,
  ) async {
    await _pumpDetail(tester);

    // L3 en temps real amb retard; L5 amb l'horari teòric.
    expect(find.text('En directe'), findsOneWidget);
    expect(find.text('+2 min'), findsOneWidget);
    expect(find.text('Horari previst'), findsOneWidget);

    expect(find.text('1 incidència en aquesta ruta'), findsOneWidget);
    expect(
      find.text('Ascensor fora de servei a Sagrada Família'),
      findsOneWidget,
    );
  });

  testWidgets('les parades intermèdies es despleguen', (tester) async {
    await _pumpDetail(tester);

    expect(find.text('Passeig de Gràcia'), findsNothing);

    await tester.tap(find.text('2 parades · 5 min').first);
    await tester.pumpAndSettle();

    expect(find.text('Passeig de Gràcia'), findsOneWidget);
    expect(find.text('Verdaguer'), findsNothing);
  });

  testWidgets('tocar un tram el selecciona sense errors', (tester) async {
    await _pumpDetail(tester);

    await tester.tap(find.text('Camina 4 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camina 4 min'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('el botó de desar crida onSave', (tester) async {
    var saved = 0;
    await _pumpDetail(tester, onSave: () => saved++);

    await tester.tap(find.byTooltip('Desar ruta'));
    expect(saved, 1);
  });

  testWidgets('sense onSave avisa que arribarà aviat', (tester) async {
    await _pumpDetail(tester);

    await tester.tap(find.byTooltip('Desar ruta'));
    await tester.pump();

    expect(find.text('Desar rutes estarà disponible aviat.'), findsOneWidget);
  });

  group('avisos d’usuaris (no oficials)', () {
    const crowding = IncidentReport(
      type: IncidentType.crowding,
      severity: IncidentSeverity.high,
      // Al costat de Passeig de Gràcia, a la L3.
      location: LatLng(41.3917, 2.1651),
      lineOrStreet: 'L3',
      description: 'Andana plena',
    );

    testWidgets('en obrir la ruta es mostra un avís petit', (tester) async {
      await _pumpDetail(tester, userIncidents: [crowding]);

      expect(find.text('1 avís d’usuaris a la ruta (no oficial)'), findsOne);
      expect(find.text('1 avís d’usuaris · no oficial'), findsOneWidget);
      // L'avís oficial continua sent el de l'operador.
      expect(find.text('1 incidència en aquesta ruta'), findsOneWidget);

      await tester.tap(find.text('1 avís d’usuaris · no oficial'));
      await tester.pumpAndSettle();

      expect(find.text('Aglomeració · L3'), findsOneWidget);
      expect(find.textContaining('Andana plena'), findsOneWidget);
      expect(find.textContaining('No són avisos oficials'), findsOneWidget);
    });

    testWidgets('sense avisos a prop no es mostra res', (tester) async {
      await _pumpDetail(
        tester,
        userIncidents: const [
          IncidentReport(
            type: IncidentType.crowding,
            severity: IncidentSeverity.low,
            location: LatLng(41.45, 2.247),
          ),
        ],
      );

      expect(find.textContaining('avís d’usuaris'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });
  });
}
