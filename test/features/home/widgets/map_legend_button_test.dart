import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/widgets/geolocation_button.dart';
import 'package:app_mobilicat/features/home/widgets/map_legend_button.dart';
import 'package:app_mobilicat/features/home/widgets/map_sheet_inset.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _topReserved = 100.0;

/// Munta la llegenda dins d'un `Stack` com el del mapa, amb una pantalla de
/// 360x640 per defecte.
Future<void> _pump(
  WidgetTester tester, {
  required MapSheetInset inset,
  bool dark = false,
  double textScale = 1,
  Size size = const Size(360, 640),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Stack(
          children: [
            MapLegendButton(sheetInset: inset, topReserved: _topReserved),
          ],
        ),
      ),
    ),
  );
}

Finder get _button => find.byTooltip('Llegenda del mapa');
Finder get _panel => find.byKey(MapLegendButton.panelKey);

void main() {
  late MapSheetInset inset;

  setUp(() => inset = MapSheetInset());
  tearDown(() => inset.dispose());

  for (final dark in [false, true]) {
    final name = dark ? 'fosc' : 'clar';

    testWidgets('s’obre i tanca amb totes les files ($name)', (tester) async {
      await _pump(tester, inset: inset, dark: dark);
      expect(find.text('Estació de bici compartida'), findsNothing);

      await tester.tap(_button);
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

      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(find.text('Estació de bici compartida'), findsNothing);
    });
  }

  testWidgets('als 360 px i amb text gran no desborda i es pot desplaçar', (
    tester,
  ) async {
    await _pump(tester, inset: inset, textScale: 1.6);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // El quadre queda dins de l'espai lliure, i el contingut hi fa scroll.
    final rect = tester.getRect(_panel);
    expect(rect.top, greaterThanOrEqualTo(_topReserved));
    expect(rect.bottom, lessThan(tester.getRect(_button).top));
    expect(
      find.descendant(of: _panel, matching: find.byType(SingleChildScrollView)),
      findsOneWidget,
    );
  });

  testWidgets('és a baix a l’esquerra, sobre el botó de geolocalització', (
    tester,
  ) async {
    await _pump(tester, inset: inset);
    final rect = tester.getRect(_button);
    expect(rect.left, GeolocationButton.leftMargin);
    // El botó de geolocalització ocupa 16..64 des de baix; 8 px de separació.
    expect(
      rect.bottom,
      640 -
          GeolocationButton.bottomMargin -
          GeolocationButton.size -
          MapLegendButton.gap,
    );

    await tester.tap(_button);
    await tester.pumpAndSettle();
    final panel = tester.getRect(_panel);
    expect(panel.left, GeolocationButton.leftMargin);
    expect(panel.width, MapLegendButton.panelWidth);
    expect(panel.bottom, rect.top - MapLegendButton.gap);
  });

  testWidgets('segueix la fitxa arrossegable', (tester) async {
    await _pump(tester, inset: inset);
    final before = tester.getRect(_button);

    inset.report('fitxa', 200);
    await tester.pump();
    final after = tester.getRect(_button);
    expect(
      after.bottom,
      640 -
          200 -
          GeolocationButton.sheetGap -
          GeolocationButton.size -
          MapLegendButton.gap,
    );
    expect(after.left, before.left);

    inset.clear('fitxa');
    await tester.pump();
    expect(tester.getRect(_button), before);
  });

  testWidgets('es tanca en tocar fora, sense prendre el toc al mapa', (
    tester,
  ) async {
    var mapTaps = 0;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => mapTaps++,
                ),
              ),
              MapLegendButton(sheetInset: inset, topReserved: _topReserved),
            ],
          ),
        ),
      ),
    );

    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(_panel, findsOneWidget);

    // Tocar el quadre no el tanca.
    await tester.tap(find.text('Altres parades'));
    await tester.pumpAndSettle();
    expect(_panel, findsOneWidget);

    await tester.tapAt(const Offset(300, 300));
    await tester.pumpAndSettle();
    expect(_panel, findsNothing);
    expect(mapTaps, 1);
  });

  testWidgets('s’amaga si la fitxa és massa alta i no es reobre sol', (
    tester,
  ) async {
    await _pump(tester, inset: inset);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(_panel, findsOneWidget);

    // Hi cap el botó però no el quadre: es tanca.
    inset.report('fitxa', 350);
    await tester.pumpAndSettle();
    expect(_button, findsOneWidget);
    expect(_panel, findsNothing);

    inset.clear('fitxa');
    await tester.pumpAndSettle();
    expect(_button, findsOneWidget);
    expect(_panel, findsNothing);

    // Fitxa que ocupa quasi tota la pantalla: ni el botó.
    inset.report('fitxa', 600);
    await tester.pumpAndSettle();
    expect(_button, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
