import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/planner_markers_layer.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// Costat superior d'una icona en pantalla: horitzontal si està dreta.
Offset _topEdge(WidgetTester tester, Finder finder) {
  final box = tester.renderObject<RenderBox>(finder);
  return box.localToGlobal(Offset(box.size.width, 0)) -
      box.localToGlobal(Offset.zero);
}

void main() {
  testWidgets('les icones del mapa es queden dretes en girar-lo', (
    tester,
  ) async {
    const center = LatLng(41.386, 2.169);
    final controller = MapController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FlutterMap(
            mapController: controller,
            options: const MapOptions(initialCenter: center, initialZoom: 17),
            children: [
              const PrintStops(
                stops: [
                  Stop(
                    id: 's1',
                    name: 'Parada',
                    latitude: 41.386,
                    longitude: 2.169,
                  ),
                ],
              ),
              PlannerMarkersLayer(
                origin: null,
                destination: PlannerPlace.mapPoint(center),
              ),
            ],
          ),
        ),
      ),
    );

    controller.rotate(90);
    await tester.pump();

    for (final icon in [
      find.byType(StopMarkerIcon),
      find.byIcon(Icons.location_on),
    ]) {
      final edge = _topEdge(tester, icon);
      expect(edge.dx, greaterThan(0));
      expect(edge.dy, closeTo(0, 0.01));
    }
  });
}
