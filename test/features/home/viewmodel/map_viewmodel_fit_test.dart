import 'package:app_mobilicat/features/home/model/line_route.dart';
import 'package:app_mobilicat/features/home/viewmodel/map_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../fixtures/quiet_stops_api.dart';

void main() {
  testWidgets('fitPoints shows both points inside the padded area', (
    tester,
  ) async {
    // Mida aproximada del mapa en un mòbil, sense la barra inferior.
    tester.view.physicalSize = const Size(375, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final viewModel = MapViewModel(stopsApiService: quietStopsApi());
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

  testWidgets('amb el teclat obert el mapa no s’allunya fins a desaparèixer, '
      'i en amagar-lo es torna a ajustar', (tester) async {
    final viewModel = MapViewModel(stopsApiService: quietStopsApi());
    addTearDown(viewModel.dispose);
    const origin = LatLng(41.38396, 2.17240);
    const destination = LatLng(41.39278, 2.16895);
    const padding = EdgeInsets.fromLTRB(48, 184, 48, 370);

    Future<void> pumpMap(double height) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 360,
              height: height,
              child: FlutterMap(
                mapController: viewModel.mapController,
                options: MapOptions(
                  initialCenter: viewModel.defaultCenter,
                  initialZoom: 15,
                  minZoom: viewModel.minZoom,
                  maxZoom: viewModel.maxZoom,
                  onMapEvent: viewModel.onMapEvent,
                ),
                children: const [],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    double zoom() => viewModel.mapController.camera.zoom;

    // Amb el teclat, els panells ocuparien més que el mapa.
    await pumpMap(300);
    viewModel.fitPoints([origin, destination], padding: padding);
    await tester.pump();
    final withKeyboard = zoom();
    expect(withKeyboard, greaterThan(12));

    await pumpMap(740);
    expect(zoom(), greaterThan(withKeyboard));

    // Si l'usuari ja l'ha mogut, un canvi de mida no el torna a ajustar.
    const moved = LatLng(41.5, 2);
    viewModel.mapController.move(moved, 14);
    await pumpMap(600);
    expect(zoom(), 14);
    expect(viewModel.mapController.camera.center, moved);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('showLine ajusta el mapa al recorregut, sense tapar-lo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final viewModel = MapViewModel(stopsApiService: quietStopsApi());
    addTearDown(viewModel.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          mapController: viewModel.mapController,
          options: MapOptions(
            initialCenter: viewModel.defaultCenter,
            initialZoom: 8,
            minZoom: viewModel.minZoom,
            maxZoom: viewModel.maxZoom,
          ),
          children: const [],
        ),
      ),
    );
    const a = LatLng(41.45, 2.19);
    const b = LatLng(41.38, 2.17);
    const padding = EdgeInsets.fromLTRB(40, 90, 40, 340);

    viewModel.showLine(
      const LineRoute(
        lineName: 'L3',
        color: Colors.green,
        path: [a, b],
        stops: [a, b],
      ),
      padding: padding,
    );
    await tester.pump();

    final area = padding.deflateRect(Offset.zero & const Size(375, 740));
    for (final point in [a, b]) {
      final offset = viewModel.mapController.camera.latLngToScreenOffset(point);
      expect(area.inflate(1).contains(offset), isTrue);
    }
  });

  testWidgets('quan arriba el traçat real, showLine no torna a moure el mapa', (
    tester,
  ) async {
    final viewModel = MapViewModel(stopsApiService: quietStopsApi());
    addTearDown(viewModel.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          mapController: viewModel.mapController,
          options: MapOptions(
            initialCenter: viewModel.defaultCenter,
            initialZoom: 8,
          ),
          children: const [],
        ),
      ),
    );
    const a = LatLng(41.45, 2.19);
    const b = LatLng(41.38, 2.17);
    LineRoute line(List<LatLng> path, {List<LatLng> stops = const [a, b]}) =>
        LineRoute(
          lineName: 'L3',
          color: Colors.green,
          path: path,
          stops: stops,
        );
    LatLng center() => viewModel.mapController.camera.center;

    viewModel.showLine(line(const [a, b]));
    await tester.pump();
    // L'usuari mou el mapa abans que arribi el traçat.
    const moved = LatLng(41.5, 2);
    viewModel.mapController.move(moved, 12);

    const path = [a, LatLng(41.41, 2.18), b];
    viewModel.showLine(line(path));
    await tester.pump();
    expect(viewModel.activeLegs.single.points, path);
    expect(center(), moved);

    // Un altre sentit, o la mateixa línia oberta de nou, sí que el mouen.
    viewModel.showLine(line(const [b, a], stops: const [b, a]));
    await tester.pump();
    expect(center(), isNot(moved));

    viewModel.mapController.move(moved, 12);
    viewModel
      ..clearRoute()
      ..showLine(line(const [b, a], stops: const [b, a]));
    await tester.pump();
    expect(center(), isNot(moved));
  });

  testWidgets('showLine sense punts no mou la càmera ni falla', (tester) async {
    final viewModel = MapViewModel(stopsApiService: quietStopsApi());
    addTearDown(viewModel.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          mapController: viewModel.mapController,
          options: MapOptions(
            initialCenter: viewModel.defaultCenter,
            initialZoom: 12,
          ),
          children: const [],
        ),
      ),
    );
    final before = viewModel.mapController.camera.center;

    viewModel.showLine(
      const LineRoute(lineName: 'L3', color: Colors.green, path: [], stops: []),
    );
    await tester.pump();

    expect(viewModel.mapController.camera.center, before);
    expect(viewModel.activeLineStops, isEmpty);
    expect(viewModel.activeLegs, isEmpty);
  });
}
