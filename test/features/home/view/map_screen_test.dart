import 'package:app_mobilicat/features/home/model/line_route.dart';
import 'package:app_mobilicat/features/home/view/map_screen.dart';
import 'package:app_mobilicat/features/home/widgets/line_stops_layer.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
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
}
