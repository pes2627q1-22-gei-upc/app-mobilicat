import 'package:app_mobilicat/core/widgets/swipeable_card.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/geolocation_button.dart';
import 'package:app_mobilicat/features/home/widgets/map_sheet_inset.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../routes/fixtures/fake_stops_server.dart';

const _l3 = FavouriteLine(
  agencyId: 'tmb',
  routeId: 'r3',
  name: 'L3',
  colorValue: 0xFF32AC44,
  transportType: 'subway',
  operatorName: 'TMB Metro',
);

const _l1 = FavouriteLine(
  agencyId: 'tmb',
  routeId: 'r1',
  name: 'L1',
  colorValue: 0xFFE02B28,
  operatorName: 'TMB Metro',
);

/// Alçada de la barra de navegació de l'app (la barra del menú).
const double _navHeight = 60;

/// Espai de dalt que la cerca i els filtres ocupen al mapa.
const double _topReserved = 112;

const _buttonLabel = 'Centra el mapa a la meva ubicació';
const _cardText = 'Targeta del vehicle';

/// Muntatge igual que a la pantalla del mapa: un `Scaffold` de l'app amb la
/// barra de navegació, i a dins el `Scaffold` del mapa amb el seu `Stack`.
class _Harness {
  final inset = MapSheetInset();
  final requests = ValueNotifier<MapTargetRequest?>(null);
  final showCard = ValueNotifier<bool>(false);
  final planner = ValueNotifier<bool>(false);
  final loading = ValueNotifier<bool>(false);
  final server = FakeStopsServer();
  int locations = 0;
  int cardDismissed = 0;
  double cardHeight = 200;

  void dispose() {
    inset.dispose();
    requests.dispose();
    showCard.dispose();
    planner.dispose();
    loading.dispose();
  }
}

Future<_Harness> _pump(
  WidgetTester tester, {
  Size size = const Size(800, 1600),
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final h = _Harness();
  addTearDown(h.dispose);
  final api = StopsApiService(client: h.server.client);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        bottomNavigationBar: const SizedBox(
          key: ValueKey('nav'),
          height: _navHeight,
        ),
        body: Scaffold(
          body: ListenableBuilder(
            listenable: Listenable.merge([h.showCard, h.planner, h.loading]),
            builder: (context, _) {
              return Stack(
                key: h.inset.areaKey,
                children: [
                  FlutterMap(
                    options: const MapOptions(
                      initialCenter: LatLng(41.3870, 2.1700),
                      initialZoom: 16,
                    ),
                    children: [
                      PrintStops(
                        stops: const <Stop>[],
                        stopsApiService: api,
                        targetRequests: h.requests,
                        sheetInset: h.inset,
                      ),
                    ],
                  ),
                  if (!h.planner.value)
                    GeolocationButton(
                      sheetInset: h.inset,
                      topReserved: _topReserved,
                      isLoading: h.loading.value,
                      onPressed: () => h.locations++,
                    ),
                  if (h.showCard.value)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: MapSheetTracker(
                        key: const ValueKey('card'),
                        inset: h.inset,
                        builder: (context, report) => SwipeableCard(
                          onVisibleHeightChanged: report,
                          onDismissed: () {
                            h.cardDismissed++;
                            h.showCard.value = false;
                          },
                          child: Container(
                            height: h.cardHeight,
                            color: Colors.white,
                            child: const Text(_cardText),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return h;
}

Finder get _button => find.byType(FloatingActionButton);

Rect _rect(WidgetTester tester) => tester.getRect(_button);

double _areaBottom(WidgetTester tester) =>
    tester.getBottomLeft(find.byType(FlutterMap)).dy;

double _cardTop(WidgetTester tester) =>
    tester.getTopLeft(find.text(_cardText)).dy;

double _lineSheetTop(WidgetTester tester) =>
    tester.getTopLeft(find.byType(LineDetailSheetContent)).dy;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Les mesures es fan un cop feta la disposició: cal un parell de fotogrames.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

void main() {
  group('posició per defecte', () {
    testWidgets('és a baix a l’esquerra, just per sobre del menú', (
      tester,
    ) async {
      await _pump(tester);

      final rect = _rect(tester);
      final navTop = tester.getTopLeft(find.byKey(const ValueKey('nav'))).dy;

      expect(_areaBottom(tester), navTop);
      expect(rect.left, GeolocationButton.leftMargin);
      expect(rect.bottom, navTop - GeolocationButton.bottomMargin);
      expect(rect.width, GeolocationButton.size);
    });

    testWidgets('té tooltip, la mateixa icona i el color de mode clar', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.byTooltip(_buttonLabel), findsOneWidget);
      expect(find.byIcon(Icons.my_location), findsOneWidget);
      final fab = tester.widget<FloatingActionButton>(_button);
      expect(fab.backgroundColor, Colors.white);
      expect(fab.heroTag, 'geolocation_btn');
    });

    testWidgets('en mode fosc canvia els colors', (tester) async {
      await _pump(tester, brightness: Brightness.dark);

      final fab = tester.widget<FloatingActionButton>(_button);
      expect(fab.backgroundColor, const Color(0xFF1E1E1E));
      final icon = tester.widget<Icon>(find.byIcon(Icons.my_location));
      expect(icon.color, Colors.white);
    });

    testWidgets('respecta l’espai de seguretat de l’esquerra', (tester) async {
      tester.view.padding = const FakeViewPadding(left: 30);
      addTearDown(tester.view.resetPadding);
      await _pump(tester);

      expect(_rect(tester).left, GeolocationButton.leftMargin + 30);
    });
  });

  group('acció i estat de càrrega', () {
    testWidgets('tocar-lo crida l’acció d’ubicació', (tester) async {
      final h = await _pump(tester);

      await tester.tap(_button);
      await tester.pump();

      expect(h.locations, 1);
    });

    testWidgets('mentre carrega mostra un indicador i no es pot tocar', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.loading.value = true;
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.my_location), findsNothing);
      expect(tester.widget<FloatingActionButton>(_button).onPressed, isNull);

      await tester.tap(_button, warnIfMissed: false);
      expect(h.locations, 0);
    });

    testWidgets('no es mostra mentre el planificador és obert', (tester) async {
      final h = await _pump(tester);
      expect(_button, findsOneWidget);

      h.planner.value = true;
      await tester.pump();
      expect(_button, findsNothing);

      h.planner.value = false;
      await tester.pump();
      expect(_button, findsOneWidget);
    });
  });

  group('targeta del vehicle', () {
    testWidgets('puja just per sobre de la targeta', (tester) async {
      final h = await _pump(tester);
      final base = _rect(tester);

      h.showCard.value = true;
      await _frames(tester);

      final rect = _rect(tester);
      expect(rect.bottom, _cardTop(tester) - GeolocationButton.sheetGap);
      expect(rect.left, base.left);
      expect(rect.bottom, lessThan(base.bottom));
    });

    testWidgets('segueix la targeta si és més alta', (tester) async {
      final h = await _pump(tester);
      h.cardHeight = 420;
      h.showCard.value = true;
      await _frames(tester);

      expect(
        _rect(tester).bottom,
        _cardTop(tester) - GeolocationButton.sheetGap,
      );
    });

    testWidgets('segueix la targeta mentre s’arrossega i torna si es deixa', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.showCard.value = true;
      await _frames(tester);
      final restingBottom = _rect(tester).bottom;

      final gesture = await tester.startGesture(
        tester.getCenter(find.text(_cardText)),
      );
      await gesture.moveBy(const Offset(0, 20));
      await _frames(tester);
      expect(_cardTop(tester), closeTo(_areaBottom(tester) - 200 + 20, 0.5));
      expect(_rect(tester).bottom, closeTo(restingBottom + 20, 0.5));

      await gesture.moveBy(const Offset(0, 30));
      await _frames(tester);
      expect(
        _rect(tester).bottom,
        closeTo(_cardTop(tester) - GeolocationButton.sheetGap, 0.5),
      );

      // Poc recorregut i sense velocitat: la targeta torna al seu lloc.
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      await _settle(tester);
      expect(_rect(tester).bottom, closeTo(restingBottom, 0.5));
    });

    testWidgets('en tancar-la, el botó torna a baix', (tester) async {
      final h = await _pump(tester);
      final base = _rect(tester);
      h.showCard.value = true;
      await _frames(tester);
      expect(_rect(tester).bottom, lessThan(base.bottom));

      await tester.drag(find.text(_cardText), const Offset(0, 300));
      await _settle(tester);

      expect(h.cardDismissed, 1);
      expect(find.text(_cardText), findsNothing);
      expect(_rect(tester), base);
      expect(h.inset.height.value, 0);
    });
  });

  group('fitxa de la línia', () {
    Future<void> openLine(
      WidgetTester tester,
      _Harness h,
      FavouriteLine line,
    ) async {
      h.requests.value = OpenLineRequest(line);
      await _settle(tester);
    }

    testWidgets('puja just per sobre de la fitxa', (tester) async {
      final h = await _pump(tester);
      await openLine(tester, h, _l3);

      expect(find.byType(LineDetailSheetContent), findsOneWidget);
      // La fitxa és al Scaffold del mapa, que acaba on acaba el mapa (just
      // per sobre del menú): les dues vores inferiors coincideixen.
      final sheetBottom = tester
          .getBottomLeft(find.byType(LineDetailSheetContent))
          .dy;
      expect(sheetBottom, closeTo(_areaBottom(tester), 0.5));
      expect(
        _rect(tester).bottom,
        closeTo(_lineSheetTop(tester) - GeolocationButton.sheetGap, 0.5),
      );
    });

    testWidgets('segueix la fitxa mentre s’arrossega', (tester) async {
      final h = await _pump(tester);
      await openLine(tester, h, _l3);
      // La fitxa només es pot arrossegar si algun full seu fa de scroll.
      await tester.tap(find.text('Parades'));
      await _settle(tester);
      final before = _rect(tester).bottom;

      // La capçalera de la fitxa la mou amb el dit.
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('L3').first),
      );
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(0, -30));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await _frames(tester);

      final during = _rect(tester).bottom;
      expect(during, lessThan(before - 100));
      expect(
        during,
        closeTo(_lineSheetTop(tester) - GeolocationButton.sheetGap, 1),
      );

      await gesture.moveBy(const Offset(0, 80));
      await _frames(tester);
      expect(
        _rect(tester).bottom,
        closeTo(_lineSheetTop(tester) - GeolocationButton.sheetGap, 1),
      );
      await gesture.up();
      await tester.pump();
    });

    testWidgets('en tancar-la, torna a baix (també durant l’animació)', (
      tester,
    ) async {
      final h = await _pump(tester);
      final base = _rect(tester);
      await openLine(tester, h, _l3);
      final open = _rect(tester).bottom;
      expect(open, lessThan(base.bottom));

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      final mid = _rect(tester).bottom;
      expect(mid, greaterThan(open));
      expect(mid, lessThan(base.bottom));

      await _settle(tester);
      expect(find.byType(LineDetailSheetContent), findsNothing);
      expect(_rect(tester), base);
      expect(h.inset.height.value, 0);
    });

    testWidgets('si se substitueix per una altra, no es queda a mig camí', (
      tester,
    ) async {
      final h = await _pump(tester);
      final base = _rect(tester);
      await openLine(tester, h, _l3);
      await openLine(tester, h, _l1);

      expect(find.byType(LineDetailSheetContent), findsOneWidget);
      expect(find.text('L1'), findsWidgets);
      expect(
        _rect(tester).bottom,
        closeTo(_lineSheetTop(tester) - GeolocationButton.sheetGap, 0.5),
      );
      expect(_rect(tester).bottom, lessThan(base.bottom));

      // I en tancar l'última, el botó torna a baix.
      await tester.tap(find.byIcon(Icons.close));
      await _settle(tester);
      expect(_rect(tester), base);
    });
  });

  group('massa alt', () {
    testWidgets('s’amaga i no es pot tocar, i torna quan baixa', (
      tester,
    ) async {
      final h = await _pump(tester, size: const Size(800, 700));
      final owner = Object();

      // Àrea: 700 - 60 = 640. El botó cap fins que la fitxa fa uns 450.
      h.inset.report(owner, 400);
      await tester.pump();
      expect(_button, findsOneWidget);

      h.inset.report(owner, 500);
      await tester.pump();
      expect(_button, findsNothing);
      await tester.tapAt(const Offset(16 + 20, 640 - 500 - 12 - 20));
      await tester.pump(const Duration(milliseconds: 400));
      expect(h.locations, 0);

      h.inset.report(owner, 100);
      await tester.pump();
      expect(_button, findsOneWidget);
      await tester.tap(_button);
      expect(h.locations, 1);
    });
  });

  group('MapSheetInset', () {
    test('és el màxim de les fitxes, i cada una esborra només la seva', () {
      final inset = MapSheetInset();
      addTearDown(inset.dispose);
      final a = Object();
      final b = Object();

      inset
        ..report(a, 100)
        ..report(b, 250);
      expect(inset.height.value, 250);

      inset.clear(b);
      expect(inset.height.value, 100);
      inset.clear(b);
      expect(inset.height.value, 100);
      inset.clear(a);
      expect(inset.height.value, 0);
    });

    test('no accepta alçades negatives', () {
      final inset = MapSheetInset();
      addTearDown(inset.dispose);

      inset.report(Object(), -5);
      expect(inset.height.value, 0);
    });
  });
}
