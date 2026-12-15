import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/widgets/map_legend_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, {bool dark = false}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: const Scaffold(
        body: Align(
          alignment: Alignment.bottomRight,
          child: Padding(padding: EdgeInsets.all(16), child: MapLegendButton()),
        ),
      ),
    ),
  );
}

void main() {
  for (final dark in [false, true]) {
    final name = dark ? 'fosc' : 'clar';

    testWidgets('s’obre i tanca amb totes les files ($name)', (tester) async {
      await _pump(tester, dark: dark);
      expect(find.text('Estació de bici compartida'), findsNothing);

      await tester.tap(find.byTooltip('Llegenda del mapa'));
      await tester.pumpAndSettle();

      for (final kind in StopKind.values) {
        final label = kind == StopKind.other ? 'Altres parades' : kind.label;
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Estació de bici compartida'), findsOneWidget);
      expect(find.text('Estació sense bicis disponibles'), findsOneWidget);
      expect(
        find.text(
          'Els busos i les bicis només es veuen en apropar-se al mapa.',
        ),
        findsOneWidget,
      );

      // Cap fila surt de la pantalla de 360 px.
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        final rect = tester.getRect(find.byWidget(text));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
      }
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Llegenda del mapa'));
      await tester.pumpAndSettle();
      expect(find.text('Estació de bici compartida'), findsNothing);
    });
  }

  testWidgets('als 360 px i amb text gran no desborda', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.6),
          ),
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: MapLegendButton(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Llegenda del mapa'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
