import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('fitPoints shows both points inside the padded area', (
    tester,
  ) async {
    // Mida aproximada del mapa en un mòbil, sense la barra inferior.
    tester.view.physicalSize = const Size(375, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final viewModel = MapViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          mapController: viewModel.mapController,
          options: MapOptions(
            initialCenter: viewModel.defaultCenter,
            initialZoom: 17,
            minZoom: viewModel.minZoom,
            maxZoom: viewModel.maxZoom,
          ),
          children: const [],
        ),
      ),
    );

    // Dos punts a ~1,1 km, com a la prova al navegador.
    const origin = LatLng(41.38396, 2.17240);
    const destination = LatLng(41.39278, 2.16895);
    const padding = EdgeInsets.fromLTRB(48, 170, 48, 320);

    viewModel.fitPoints([origin, destination], padding: padding);
    await tester.pump();

    final camera = viewModel.mapController.camera;
    final area = padding.deflateRect(Offset.zero & const Size(375, 740));
    for (final point in [origin, destination]) {
      final offset = camera.latLngToScreenOffset(point);
      expect(
        area.inflate(1).contains(offset),
        isTrue,
        reason: '$point is at $offset, outside $area',
      );
    }
  });
}
