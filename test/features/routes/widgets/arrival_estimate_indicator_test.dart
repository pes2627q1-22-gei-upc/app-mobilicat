import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_reliability.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/route_results_screen.dart';
import 'package:app_mobilicat/features/routes/widgets/arrival_estimate_indicator.dart';
import 'package:app_mobilicat/features/routes/widgets/route_reliability_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/sample_itinerary.dart';

ArrivalEstimate _estimate(
  ArrivalLevel level,
  int seconds, [
  TransferRisk risk = TransferRisk.none,
]) => ArrivalEstimate(
  level: level,
  estimatedArrival: DateTime(2026, 11, 22, 8, 52),
  margin: Duration(seconds: seconds),
  transferRisk: risk,
);

Widget _app(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

/// Indicador verd, taronja o vermell (US #29).
void main() {
  for (final (estimate, text) in [
    (_estimate(ArrivalLevel.onTime, 8 * 60 + 59), 'Arribes 8 min abans'),
    (_estimate(ArrivalLevel.onTime, 65 * 60), 'Arribes 1 h 05 min abans'),
    (_estimate(ArrivalLevel.atRisk, 59), 'Arribes just a l’hora'),
    (_estimate(ArrivalLevel.late, -61), 'Arribes 2 min tard'),
    (_estimate(ArrivalLevel.atRisk, 900, TransferRisk.tight), 'Transbord just'),
    (
      _estimate(ArrivalLevel.late, 900, TransferRisk.missed),
      'Pots perdre un transbord',
    ),
    // Si ja s'arriba tard, és el que més importa.
    (
      _estimate(ArrivalLevel.late, -300, TransferRisk.missed),
      'Arribes 5 min tard',
    ),
  ]) {
    test(text, () => expect(arrivalEstimateLabel(estimate), text));
  }

  test('està traduït', () {
    addTearDown(() => AppLanguage.setForTesting('ca'));
    final late = _estimate(ArrivalLevel.late, -120);
    AppLanguage.setForTesting('es');
    expect(arrivalEstimateLabel(late), 'Llegas 2 min tarde');
    AppLanguage.setForTesting('en');
    expect(arrivalEstimateLabel(late), 'You arrive 2 min late');
  });

  for (final brightness in Brightness.values) {
    testWidgets('cada nivell té un color i una icona propis ($brightness)', (
      tester,
    ) async {
      final icons = <IconData?>{};
      final colors = <Color?>{};
      for (final level in ArrivalLevel.values) {
        await tester.pumpWidget(
          _app(
            ArrivalEstimateChip(estimate: _estimate(level, 60)),
            brightness: brightness,
          ),
        );
        final icon = tester.widget<Icon>(find.byType(Icon));
        icons.add(icon.icon);
        colors.add(icon.color);
      }
      expect(icons, hasLength(3));
      expect(colors, hasLength(3));
    });
  }

  group('a la targeta d’opcions', () {
    testWidgets('el camp permet posar, canviar i treure l’hora', (
      tester,
    ) async {
      var edits = 0;
      var clears = 0;
      Widget sheet(DateTime? target) => _app(
        RouteOptionsSheet(
          options: const [],
          isLoading: false,
          targetArrival: target,
          onEditTargetArrival: () => edits++,
          onClearTargetArrival: () => clears++,
        ),
      );
      await tester.pumpWidget(sheet(null));
      await tester.tap(find.text('Vull arribar a les…'));
      expect(edits, 1);
      expect(find.byTooltip('Treu l’hora d’arribada'), findsNothing);

      final now = DateTime.now();
      await tester.pumpWidget(
        sheet(DateTime(now.year, now.month, now.day, 9, 5)),
      );
      expect(find.text('Arribar a les 09:05'), findsOneWidget);
      await tester.pumpWidget(
        sheet(DateTime(now.year, now.month, now.day + 1, 9, 5)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arribar demà a les 09:05'));
      expect(edits, 2);
      await tester.tap(find.byTooltip('Treu l’hora d’arribada'));
      expect(clears, 1);
    });

    testWidgets('sense qui la triï, el camp no surt', (tester) async {
      await tester.pumpWidget(
        _app(const RouteOptionsSheet(options: [], isLoading: false)),
      );
      expect(find.byKey(RouteOptionsSheet.targetArrivalKey), findsNothing);
    });

    testWidgets('cada opció mostra si s’hi arriba', (tester) async {
      await tester.pumpWidget(
        _app(
          RouteOptionsSheet(
            isLoading: false,
            options: [
              RouteOption(
                mode: TravelMode.walk,
                duration: const Duration(minutes: 30),
                arrivalEstimate: _estimate(ArrivalLevel.late, -300),
              ),
              const RouteOption(
                mode: TravelMode.bike,
                duration: Duration(minutes: 10),
              ),
            ],
          ),
        ),
      );
      expect(find.byType(ArrivalEstimateChip), findsOneWidget);
      expect(find.text('Arribes 5 min tard'), findsOneWidget);
    });
  });

  group('als itineraris', () {
    final itinerary = Itinerary(
      legs: sampleItinerary(DateTime(2026, 11, 22)).legs,
      reliability: const RouteReliability(
        score: 90,
        level: ReliabilityLevel.high,
      ),
      arrivalEstimate: _estimate(ArrivalLevel.late, 480, TransferRisk.missed),
    );

    testWidgets('a la llista substitueix la fiabilitat', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: RouteResultsScreen(
            itineraries: [itinerary],
            originName: 'A',
            destinationName: 'B',
            userIncidents: const [],
          ),
        ),
      );
      expect(find.text('Pots perdre un transbord'), findsOneWidget);
      expect(find.byType(ReliabilityChip), findsNothing);
    });

    testWidgets('al detall hi ha les hores, el motiu i la fiabilitat', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: RouteDetailScreen(
            itinerary: itinerary,
            onSave: () {},
            showMapTiles: false,
            userIncidents: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Arribada estimada a les 08:52. Vols arribar a les 09:00.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Amb el retard habitual, podries perdre un transbord i arribar més '
          'tard.',
        ),
        findsOneWidget,
      );
      expect(find.byType(ReliabilityCard), findsOneWidget);
    });
  });
}
