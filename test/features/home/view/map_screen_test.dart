import 'package:app_mobilicat/features/home/model/line_route.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/planner_route_request.dart';
import 'package:app_mobilicat/features/home/view/map_screen.dart';
import 'package:app_mobilicat/features/home/widgets/bike_station_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/favourite_chips_widget.dart';
import 'package:app_mobilicat/features/home/widgets/line_stops_layer.dart';
import 'package:app_mobilicat/features/home/widgets/map_legend_button.dart';
import 'package:app_mobilicat/features/home/widgets/planner_markers_layer.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/route_planner_panel.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/home/widgets/vehicles_toggle_button.dart';
import 'package:app_mobilicat/features/home/widgets/zoom_controls_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('geolocalització: baix a l’esquerra i amagada al planificador', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: MapScreen()));
    await tester.pump();

    final button = find.byTooltip('Centra el mapa a la meva ubicació');
    expect(button, findsOneWidget);
    final rect = tester.getRect(button);
    expect(rect.left, 16);
    expect(rect.bottom, tester.getSize(find.byType(MapScreen)).height - 16);

    await tester.tap(find.byType(SearchBarWidget));
    await tester.pump();
    await tester.pump();
    expect(button, findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  for (final size in const [Size(360, 640), Size(393, 873)]) {
    testWidgets('llegenda: a baix a l’esquerra i sense tapar res '
        '(${size.width.toInt()}x${size.height.toInt()})', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: MapScreen()));
      await tester.pump();

      await tester.tap(find.byTooltip('Llegenda del mapa'));
      await tester.pumpAndSettle();

      final panel = find.byKey(MapLegendButton.panelKey);
      expect(panel, findsOneWidget);
      final map = tester.getRect(find.byType(MapScreen));
      final button = tester.getRect(find.byTooltip('Llegenda del mapa'));
      final panelRect = tester.getRect(panel);

      // A baix a l'esquerra, dins del mapa.
      expect(button.left, 16);
      expect(panelRect.left, 16);
      expect(button.center.dy, greaterThan(map.center.dy));
      expect(panelRect.bottom, greaterThan(map.center.dy));
      expect(map.contains(button.topLeft), isTrue);
      expect(map.contains(button.bottomRight), isTrue);
      expect(map.contains(panelRect.topLeft), isTrue);
      expect(map.contains(panelRect.bottomRight), isTrue);

      final others = {
        'geolocalització': tester.getRect(
          find.byTooltip('Centra el mapa a la meva ubicació'),
        ),
        'zoom': tester.getRect(find.byType(ZoomControlsWidget)),
        'vehicles': tester.getRect(find.byType(VehiclesToggleButton)),
        'cerca': tester.getRect(find.byType(SearchBarWidget)),
        'filtres': tester.getRect(find.byType(FavouriteChipsWidget)),
      };
      for (final MapEntry(key: name, value: rect) in others.entries) {
        expect(button.overlaps(rect), isFalse, reason: 'botó amb $name');
        expect(panelRect.overlaps(rect), isFalse, reason: 'quadre amb $name');
      }
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('la X de «Com hi vols anar?» tanca el planificador, '
      'desplegada o plegada', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = ValueNotifier<PlannerRouteRequest?>(null);
    addTearDown(requests.dispose);

    await tester.pumpWidget(
      MaterialApp(home: MapScreen(routeRequests: requests)),
    );
    await tester.pump();

    final sheet = find.byType(RouteOptionsSheet);
    for (final folded in [false, true]) {
      requests.value = PlannerRouteRequest(
        origin: PlannerPlace.mapPoint(const LatLng(41.3841, 2.1112)),
        destination: PlannerPlace.mapPoint(const LatLng(41.3878, 2.1258)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(sheet, findsOneWidget);
      expect(find.byType(RoutePlannerPanel), findsOneWidget);

      if (folded) {
        final top = tester.getTopLeft(sheet).dy;
        await tester.drag(find.text('Com hi vols anar?'), const Offset(0, 400));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.getTopLeft(sheet).dy, greaterThan(top));
      }

      final close = find.byTooltip('Tancar').hitTestable();
      expect(close, findsOneWidget, reason: 'plegada: $folded');
      expect(tester.getRect(close).bottom, lessThanOrEqualTo(640));
      await tester.tap(close);
      await tester.pump();

      // Torna el mapa de sempre, sense restes del trajecte.
      expect(sheet, findsNothing);
      expect(find.byType(RoutePlannerPanel), findsNothing);
      expect(find.byType(PlannerMarkersLayer), findsNothing);
      expect(find.byType(SearchBarWidget), findsOneWidget);
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('es pot triar i treure l’hora d’arribada', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = ValueNotifier<PlannerRouteRequest?>(null);
    addTearDown(requests.dispose);
    await tester.pumpWidget(
      MaterialApp(home: MapScreen(routeRequests: requests)),
    );
    await tester.pump();
    requests.value = PlannerRouteRequest(
      origin: PlannerPlace.mapPoint(const LatLng(41.3841, 2.1112)),
      destination: PlannerPlace.mapPoint(const LatLng(41.3878, 2.1258)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Vull arribar a les…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('A quina hora vols arribar?'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining(RegExp('^Arribar (demà )?a les')), findsOne);

    await tester.tap(find.byTooltip('Treu l’hora d’arribada'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Vull arribar a les…'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('en dibuixar una línia, la fitxa oberta segueix funcionant', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MapScreen()));
    await tester.pump();

    final layer = find.byType(PrintStops);
    final state = tester.state(layer);
    const path = [LatLng(41.38, 2.11), LatLng(41.39, 2.17)];
    tester.widget<PrintStops>(layer).onLineRouteLoaded!(
      const LineRoute(
        lineName: 'L3',
        routeId: 'r3',
        color: Colors.green,
        path: path,
        stops: path,
      ),
    );
    await tester.pump();

    // El recorregut afegeix capes al mapa. Si la de parades es tornés a
    // crear, tancaria el client de l'API que fan servir les seves fitxes.
    expect(find.byType(LineStopsLayer), findsOneWidget);
    expect(tester.state(layer), same(state));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
  group('estació de bici desada', () {
    const point = LatLng(41.375, 2.149);

    Future<void> pumpMap(
      WidgetTester tester,
      ValueNotifier<MapTargetRequest?> requests,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: MapScreen(targetRequests: requests)),
      );
      await tester.pump();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('en tocar-la, s’obre la fitxa un cop centrat el mapa', (
      tester,
    ) async {
      final requests = ValueNotifier<MapTargetRequest?>(null);
      addTearDown(requests.dispose);
      await pumpMap(tester, requests);
      expect(find.byType(BikeStationSheet), findsNothing);

      requests.value = const ShowPointRequest(
        point,
        agencyId: 'bicing',
        stationId: 'st-1',
        stationName: 'Pl. Espanya',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(BikeStationSheet), findsOneWidget);
      expect(find.text('Pl. Espanya'), findsWidgets);
      await close(tester);
    });

    testWidgets('si la petició arriba abans que el mapa, també s’obre', (
      tester,
    ) async {
      final requests = ValueNotifier<MapTargetRequest?>(
        const ShowPointRequest(
          point,
          agencyId: 'bicing',
          stationId: 'st-1',
          stationName: 'Pl. Espanya',
        ),
      );
      addTearDown(requests.dispose);
      await pumpMap(tester, requests);
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(BikeStationSheet), findsOneWidget);
      await close(tester);
    });

    testWidgets('sense operador només es centra el mapa', (tester) async {
      final requests = ValueNotifier<MapTargetRequest?>(null);
      addTearDown(requests.dispose);
      await pumpMap(tester, requests);

      requests.value = const ShowPointRequest(point);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(BikeStationSheet), findsNothing);
      await close(tester);
    });
  });

  testWidgets(
    'el botó de la llegenda és al mapa i amaga’s amb el planificador',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final requests = ValueNotifier<PlannerRouteRequest?>(null);
      addTearDown(requests.dispose);
      await tester.pumpWidget(
        MaterialApp(home: MapScreen(routeRequests: requests)),
      );
      await tester.pump();

      final legend = find.byTooltip('Llegenda del mapa');
      expect(legend, findsOneWidget);
      // A l'esquerra, just a sobre del botó de geolocalització.
      final location = find.byTooltip('Centra el mapa a la meva ubicació');
      expect(
        tester.getRect(legend).bottom,
        tester.getRect(location).top - MapLegendButton.gap,
      );
      expect(tester.getRect(legend).left, tester.getRect(location).left);

      requests.value = PlannerRouteRequest(
        origin: PlannerPlace.mapPoint(const LatLng(41.3841, 2.1112)),
        destination: PlannerPlace.mapPoint(const LatLng(41.3878, 2.1258)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(legend, findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    },
  );
}
