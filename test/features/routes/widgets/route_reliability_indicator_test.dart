import 'package:app_mobilicat/features/routes/model/route_reliability.dart';
import 'package:app_mobilicat/features/routes/widgets/route_reliability_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(body: Center(child: child)),
    );

/// Indicador de fiabilitat d'una ruta (US #34).
void main() {
  for (final (type, value, text) in [
    (
      ReliabilityFactorType.punctuality,
      null,
      'Encara no hi ha prou dades de puntualitat',
    ),
    (ReliabilityFactorType.punctuality, 93, '93 % de sortides puntuals'),
    (ReliabilityFactorType.transfers, 0, 'Sense transbords'),
    (ReliabilityFactorType.transfers, 1, '1 transbord'),
    (ReliabilityFactorType.transfers, 3, '3 transbords'),
    (ReliabilityFactorType.transferMargin, null, null),
    (
      ReliabilityFactorType.transferMargin,
      59,
      'Menys d’1 min de marge per fer transbord',
    ),
    (
      ReliabilityFactorType.transferMargin,
      150,
      '2 min de marge per fer transbord',
    ),
    (
      ReliabilityFactorType.incidents,
      0,
      'Cap incidència que afecti el trajecte',
    ),
    (ReliabilityFactorType.incidents, 1, '1 incidència que afecta el trajecte'),
    (
      ReliabilityFactorType.incidents,
      2,
      '2 incidències que afecten el trajecte',
    ),
  ]) {
    test('${type.name} $value: $text', () {
      expect(
        reliabilityFactorText(
          ReliabilityFactor(type: type, value: value, penalty: 0),
        ),
        text,
      );
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('cada nivell té el seu text i la seva icona ($brightness)', (
      tester,
    ) async {
      final icons = <IconData?>{};
      for (final (level, text) in [
        (ReliabilityLevel.high, 'Fiabilitat alta'),
        (ReliabilityLevel.medium, 'Fiabilitat mitjana'),
        (ReliabilityLevel.low, 'Fiabilitat baixa'),
      ]) {
        await tester.pumpWidget(
          _app(ReliabilityChip(level: level), brightness: brightness),
        );
        expect(find.text(text), findsOneWidget);
        icons.add(tester.widget<Icon>(find.byType(Icon)).icon);
      }
      expect(icons, hasLength(3));
    });
  }

  testWidgets('la targeta explica els factors en tocar-la', (tester) async {
    await tester.pumpWidget(
      _app(
        const ReliabilityCard(
          reliability: RouteReliability(
            score: 77,
            level: ReliabilityLevel.medium,
            factors: [
              ReliabilityFactor(
                type: ReliabilityFactorType.punctuality,
                value: 93,
                penalty: 3,
              ),
              ReliabilityFactor(
                type: ReliabilityFactorType.incidents,
                value: 0,
                penalty: 0,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('77/100'), findsOneWidget);
    expect(find.text('93 % de sortides puntuals'), findsNothing);

    await tester.tap(find.text('Fiabilitat mitjana'));
    await tester.pump();
    expect(find.text('93 % de sortides puntuals'), findsOneWidget);
    expect(find.text('−3'), findsOneWidget);
    // Només la puntualitat és un percentatge i té barra.
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.93);
    // Un factor que no resta punts no en mostra.
    expect(find.text('−0'), findsNothing);

    await tester.tap(find.text('Fiabilitat mitjana'));
    await tester.pump();
    expect(find.text('93 % de sortides puntuals'), findsNothing);
  });

  testWidgets('sense prou dades de puntualitat no hi ha barra', (tester) async {
    await tester.pumpWidget(
      _app(
        const ReliabilityCard(
          reliability: RouteReliability(
            score: 100,
            level: ReliabilityLevel.high,
            factors: [
              ReliabilityFactor(
                type: ReliabilityFactorType.punctuality,
                penalty: 0,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Fiabilitat alta'));
    await tester.pump();
    expect(
      find.text('Encara no hi ha prou dades de puntualitat'),
      findsOneWidget,
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('cap en una pantalla estreta amb lletra gran', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: ListView(
              children: const [
                ReliabilityCard(
                  reliability: RouteReliability(
                    score: 100,
                    level: ReliabilityLevel.medium,
                    factors: [
                      ReliabilityFactor(
                        type: ReliabilityFactorType.transferMargin,
                        value: 10,
                        penalty: 20,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('100/100'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
