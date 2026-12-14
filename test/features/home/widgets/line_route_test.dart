import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

Map<String, dynamic> _stop(String name, double lat, double lon) => {
  'stopName': name,
  'geom': {
    'type': 'Point',
    'coordinates': [lon, lat],
  },
};

/// Resposta de GET /lines/{agencyId}/{routeId}.
final Map<String, dynamic> _lineDetail = {
  'routeId': 'r3',
  'routeShortName': 'L3',
  'routeColor': 0x1EB53AFF,
  'directions': [
    {
      'directionId': false,
      'tripHeadsign': 'Trinitat Nova',
      'shapeId': null,
      'stops': [
        _stop('Zona Universitària', 41.3841, 2.1112),
        _stop('Palau Reial', 41.3866, 2.1170),
        _stop('Maria Cristina', 41.3878, 2.1258),
      ],
    },
    {
      'directionId': true,
      'tripHeadsign': 'Zona Universitària',
      'shapeId': null,
      'stops': [
        _stop('Maria Cristina', 41.3878, 2.1258),
        _stop('Zona Universitària', 41.3841, 2.1112),
      ],
    },
  ],
};

Map<String, dynamic> _feature(bool? directionId, List<List<double>> points) => {
  'type': 'Feature',
  'geometry': {'type': 'LineString', 'coordinates': points},
  'properties': {
    'directionId': directionId,
    'tripHeadsign': null,
    'approximate': false,
  },
};

/// Resposta de GET /lines/{agencyId}/{routeId}/geometry.
Map<String, dynamic> _geometry(List<Map<String, dynamic>> features) => {
  'type': 'FeatureCollection',
  'features': features,
};

final Map<String, dynamic> _bothPaths = _geometry([
  _feature(false, [
    [2.1112, 41.3841],
    [2.1140, 41.3850],
    [2.1170, 41.3866],
    [2.1200, 41.3870],
    [2.1258, 41.3878],
  ]),
  _feature(true, [
    [2.1258, 41.3878],
    [2.1180, 41.3860],
    [2.1112, 41.3841],
  ]),
]);

const _outboundPath = [
  LatLng(41.3841, 2.1112),
  LatLng(41.3850, 2.1140),
  LatLng(41.3866, 2.1170),
  LatLng(41.3870, 2.1200),
  LatLng(41.3878, 2.1258),
];

const _inboundPath = [
  LatLng(41.3878, 2.1258),
  LatLng(41.3860, 2.1180),
  LatLng(41.3841, 2.1112),
];

const _detailPath = '/lines/tmb/r3';
const _geometryPath = '/lines/tmb/r3/geometry';

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

late List<String> _requested;
late List<(LineDirection, List<LatLng>)> _loaded;

/// Obre la fitxa de la L3. [geometry] respon la petició dels traçats.
Future<void> _pumpSheet(
  WidgetTester tester, {
  required FutureOr<http.Response> Function() geometry,
  http.Response Function()? detail,
  VoidCallback? onClose,
}) async {
  _requested = [];
  _loaded = [];
  final api = StopsApiService(
    client: MockClient((request) async {
      _requested.add(request.url.path);
      if (request.url.path == _geometryPath) return await geometry();
      return detail?.call() ?? _json(_lineDetail);
    }),
  );
  addTearDown(api.dispose);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: LineDetailSheetContent(
          scrollController: ScrollController(),
          stop: const Stop(
            id: 's1',
            name: 'Palau Reial',
            latitude: 41.3866,
            longitude: 2.1170,
            agencyId: 'tmb',
            routeIds: {'L3': 'r3'},
          ),
          lineName: 'L3',
          lineColor: Colors.green,
          isBus: false,
          lineArrivals: const [],
          linePunctuality: const LinePunctuality(line: 'L3', days: []),
          initialDirections: const [],
          stopsApiService: api,
          onBackPressed: () {},
          onClose: onClose,
          onDirectionLoaded: (direction, path) =>
              _loaded.add((direction, path)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('dibuixa el recorregut real del sentit, amb les parades', (
    tester,
  ) async {
    await _pumpSheet(tester, geometry: () => _json(_bothPaths));

    expect(_requested, unorderedEquals([_detailPath, _geometryPath]));
    final (direction, path) = _loaded.last;
    expect(direction.destinationName, 'Trinitat Nova');
    expect(direction.stopPoints, hasLength(3));
    expect(path, _outboundPath);
  });

  testWidgets('en canviar de sentit, canvia el traçat sense tornar-lo a '
      'demanar', (tester) async {
    await _pumpSheet(tester, geometry: () => _json(_bothPaths));
    final requestsBefore = _requested.length;

    await tester.tap(find.text('Parades'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sentit Zona Universitària'));
    await tester.pumpAndSettle();

    expect(_loaded.last.$1.destinationName, 'Zona Universitària');
    expect(_loaded.last.$2, _inboundPath);

    await tester.tap(find.text('Sentit Trinitat Nova'));
    await tester.pumpAndSettle();

    expect(_loaded.last.$2, _outboundPath);
    expect(_requested, hasLength(requestsBefore));
  });

  testWidgets('mentre el traçat no arriba, uneix les parades i la fitxa es '
      'pot fer servir', (tester) async {
    final gate = Completer<http.Response>();
    await _pumpSheet(tester, geometry: () => gate.future);

    final (direction, path) = _loaded.single;
    expect(path, direction.stopPoints);

    await tester.tap(find.text('Parades'));
    await tester.pumpAndSettle();
    expect(find.text('Maria Cristina'), findsOneWidget);
    await tester.tap(find.text('Sentit Zona Universitària'));
    await tester.pumpAndSettle();
    expect(_loaded.last.$2, _loaded.last.$1.stopPoints);

    // En arribar, dibuixa el del sentit que hi ha triat ara.
    gate.complete(_json(_bothPaths));
    await tester.pumpAndSettle();
    expect(_loaded.last.$1.destinationName, 'Zona Universitària');
    expect(_loaded.last.$2, _inboundPath);
  });

  final withoutPath = <String, http.Response Function()>{
    'si la petició falla': () => http.Response('error', 503),
    'si la resposta no és vàlida': () => http.Response('<html>', 200),
    'si no porta cap traçat': () => _json(_geometry([])),
    'si el traçat és buit': () =>
        _json(_geometry([_feature(false, []), _feature(true, [])])),
  };
  for (final MapEntry(key: reason, value: geometry) in withoutPath.entries) {
    testWidgets('$reason, uneix les parades en ordre', (tester) async {
      await _pumpSheet(tester, geometry: geometry);

      expect(_loaded, isNotEmpty);
      for (final (direction, path) in _loaded) {
        expect(direction.destinationName, 'Trinitat Nova');
        expect(path, direction.stopPoints);
      }
      expect(_loaded.last.$2.first, const LatLng(41.3841, 2.1112));

      // La fitxa no en mostra cap error.
      await tester.tap(find.text('Parades'));
      await tester.pumpAndSettle();
      expect(find.text('Maria Cristina'), findsOneWidget);
      expect(find.text('Torna-ho a provar'), findsNothing);
    });
  }

  testWidgets('en reintentar els detalls, aprofita el traçat ja rebut', (
    tester,
  ) async {
    var detailFails = true;
    await _pumpSheet(
      tester,
      geometry: () => _json(_bothPaths),
      detail: () =>
          detailFails ? http.Response('error', 500) : _json(_lineDetail),
    );
    expect(_loaded, isEmpty);

    detailFails = false;
    await tester.tap(find.text('Parades'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Torna-ho a provar'));
    await tester.pumpAndSettle();

    expect(_loaded.single.$2, _outboundPath);
    expect(_requested.where((path) => path == _geometryPath), hasLength(1));
  });

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('el botó de tancar no surt d’una pantalla de $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      var closed = 0;
      await _pumpSheet(
        tester,
        geometry: () => _json(_bothPaths),
        onClose: () => closed++,
      );
      expect(tester.takeException(), isNull);

      // Amb tots els botons de la capçalera: incidència, xat i desar.
      expect(find.byTooltip('Informar incidència'), findsOneWidget);
      expect(find.byTooltip('Xat de la línia'), findsOneWidget);
      expect(find.byTooltip('Desa la línia'), findsOneWidget);

      final close = find.byTooltip('Tancar');
      expect(tester.getRect(close).right, lessThanOrEqualTo(width));
      // El nom de la línia tampoc queda sota els botons.
      expect(
        tester.getRect(find.text('L3')).right,
        lessThan(tester.getRect(find.byTooltip('Informar incidència')).left),
      );
      expect(
        tester.getSemantics(close),
        isSemantics(isButton: true, tooltip: 'Tancar', hasTapAction: true),
      );
      await tester.tap(close);
      expect(closed, 1);
      handle.dispose();
    });
  }
}
