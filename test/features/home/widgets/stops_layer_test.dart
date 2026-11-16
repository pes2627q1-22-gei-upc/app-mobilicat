import 'package:app_mobilicat/features/home/model/stop_kind.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _center = LatLng(41.3870, 2.1700);

Stop _stop(String id, String agencyId, {double dLat = 0}) => Stop(
  id: id,
  name: 'Parada $id',
  latitude: _center.latitude + dLat,
  longitude: _center.longitude,
  agencyId: agencyId,
);

Future<void> _pumpLayer(
  WidgetTester tester,
  List<Stop> stops, {
  double zoom = 16,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: FlutterMap(
        // Un mapa nou per a cada zoom: initialZoom només s'aplica en crear-lo.
        key: ValueKey(zoom),
        options: MapOptions(initialCenter: _center, initialZoom: zoom),
        children: [
          PrintStops(
            stops: stops,
            kindOf: (stop) => switch (stop.agencyId) {
              'tmb-metro' => StopKind.metro,
              'fgc' => StopKind.fgc,
              _ => StopKind.bus,
            },
          ),
        ],
      ),
    ),
  );
}

void main() {
  group('stopMarkerSize', () {
    test('creix amb el zoom', () {
      expect(
        stopMarkerSize(StopKind.bus, 15),
        lessThan(stopMarkerSize(StopKind.bus, 16)),
      );
      expect(
        stopMarkerSize(StopKind.bus, 16),
        lessThan(stopMarkerSize(StopKind.bus, 17.5)),
      );
    });

    test('no creix més enllà del zoom 17,5', () {
      expect(
        stopMarkerSize(StopKind.bus, 18.5),
        stopMarkerSize(StopKind.bus, 17.5),
      );
    });

    test('les estacions són més grans que els busos', () {
      for (final zoom in [15.0, 16.0, 17.5]) {
        expect(
          stopMarkerSize(StopKind.metro, zoom),
          greaterThan(stopMarkerSize(StopKind.bus, zoom)),
        );
      }
    });
  });

  testWidgets('cada parada té la icona del seu tipus', (tester) async {
    await _pumpLayer(tester, [
      _stop('1', 'tmb-metro'),
      _stop('2', 'fgc', dLat: 0.001),
      _stop('3', 'amb', dLat: -0.001),
    ]);

    expect(find.byIcon(StopKind.metro.icon), findsOneWidget);
    expect(find.byIcon(StopKind.fgc.icon), findsOneWidget);
    expect(find.byIcon(StopKind.bus.icon), findsOneWidget);
  });

  testWidgets('les parades repetides al mateix lloc es dibuixen un sol cop', (
    tester,
  ) async {
    // Mateixa parada física per a tres operadors de bus.
    await _pumpLayer(tester, [
      _stop('a', 'amb-1'),
      _stop('b', 'amb-2'),
      _stop('c', 'amb-3'),
    ]);

    expect(find.byType(StopMarkerIcon), findsOneWidget);
  });

  testWidgets('les estacions es dibuixen per sobre dels busos', (tester) async {
    await _pumpLayer(tester, [
      _stop('metro', 'tmb-metro'),
      _stop('bus', 'amb', dLat: 0.0005),
    ]);

    final markers = tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers;
    // L'últim marcador de la llista és el que queda a sobre.
    expect(markers.last.key, const ValueKey('stop-tmb-metro-metro'));
  });

  testWidgets('de lluny només es veuen les estacions, no els busos', (
    tester,
  ) async {
    final stops = [
      _stop('metro', 'tmb-metro'),
      _stop('fgc', 'fgc', dLat: 0.002),
      _stop('bus', 'amb', dLat: -0.002),
    ];

    await _pumpLayer(tester, stops, zoom: 14);
    expect(find.byIcon(StopKind.metro.icon), findsOneWidget);
    expect(find.byIcon(StopKind.fgc.icon), findsOneWidget);
    expect(find.byIcon(StopKind.bus.icon), findsNothing);

    await _pumpLayer(tester, stops, zoom: 15.5);
    expect(find.byIcon(StopKind.bus.icon), findsOneWidget);
  });

  testWidgets('per sota del zoom 13 no es veu cap parada', (tester) async {
    await _pumpLayer(tester, [_stop('metro', 'tmb-metro')], zoom: 12.5);
    expect(find.byType(StopMarkerIcon), findsNothing);
  });

  testWidgets('el marcador és més gran amb més zoom', (tester) async {
    double iconSize() =>
        tester.widget<StopMarkerIcon>(find.byType(StopMarkerIcon)).size;

    await _pumpLayer(tester, [_stop('1', 'amb')], zoom: 15);
    final far = iconSize();

    await _pumpLayer(tester, [_stop('1', 'amb')], zoom: 18);
    final near = iconSize();

    expect(near, greaterThan(far));
  });
}
