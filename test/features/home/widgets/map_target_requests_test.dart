import 'dart:async';

import 'package:app_mobilicat/features/home/model/line_route.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../routes/fixtures/fake_stops_server.dart';

const _stop = Stop(
  id: 's1',
  name: 'Palau Reial',
  latitude: 41.3866,
  longitude: 2.1170,
  agencyId: 'tmb',
);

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

late FakeStopsServer _server;
late ValueNotifier<MapTargetRequest?> _requests;
late List<LineRoute> _routes;
late int _cleared;

Future<void> _pump(WidgetTester tester, {MapTargetRequest? initial}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  _server = FakeStopsServer();
  _requests = ValueNotifier(initial);
  addTearDown(_requests.dispose);
  _routes = [];
  _cleared = 0;
  final api = StopsApiService(client: _server.client);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: FlutterMap(
          options: const MapOptions(
            initialCenter: LatLng(41.3870, 2.1700),
            initialZoom: 16,
          ),
          children: [
            PrintStops(
              stops: const [],
              stopsApiService: api,
              targetRequests: _requests,
              onLineRouteLoaded: _routes.add,
              onClearRoute: () => _cleared++,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

void _post(MapTargetRequest request) => _requests.value = request;

Future<void> _settle(WidgetTester tester) async {
  // Les respostes (amb un retard de 1 ms) i les animacions de la fitxa.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  testWidgets('una parada demanada obre la seva fitxa', (tester) async {
    await _pump(tester);

    _post(const OpenStopRequest(_stop));
    await _settle(tester);

    expect(find.byType(StopModalContent), findsOneWidget);
    expect(find.byType(LineDetailSheetContent), findsNothing);
    // Es demana el detall de la parada, com en tocar-la al mapa.
    expect(_server.count('/stops/tmb/s1'), 1);
  });

  testWidgets('una petició anterior al mapa no es perd', (tester) async {
    await _pump(tester, initial: const OpenStopRequest(_stop));
    await _settle(tester);

    expect(find.byType(StopModalContent), findsOneWidget);
  });

  testWidgets('una línia demanada obre la fitxa i dibuixa el recorregut', (
    tester,
  ) async {
    await _pump(tester);

    _post(const OpenLineRequest(_l3));
    await _settle(tester);

    expect(find.byType(LineDetailSheetContent), findsOneWidget);
    expect(find.byType(StopModalContent), findsNothing);
    expect(find.text('L3'), findsWidgets);
    expect(find.text('TMB Metro'), findsOneWidget);

    // Recorregut de /lines i el seu /geometry, amb el color i la línia
    // desats.
    expect(
      _server.requests.where((path) => path.startsWith('/lines/')),
      unorderedEquals(['/lines/tmb/r3', '/lines/tmb/r3/geometry']),
    );
    final route = _routes.last;
    expect(route.lineName, 'L3');
    expect(route.routeId, 'r3');
    expect(route.color, const Color(0xFF32AC44));
    expect(route.stops, hasLength(2));
    expect(route.path, hasLength(3));
    expect(route.mode, 'SUBWAY');
  });

  testWidgets('la fitxa d’una línia desada no demana sortides d’una parada', (
    tester,
  ) async {
    await _pump(tester);

    _post(const OpenLineRequest(_l3));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 31));

    expect(_server.count('/departures/'), 0);
    expect(
      find.text('Obre la línia des d’una parada per veure’n les arribades.'),
      findsOneWidget,
    );
    expect(find.text('No hi ha pròximes arribades programades.'), findsNothing);

    await tester.tap(find.text('Puntualitat'));
    await _settle(tester);
    // La puntualitat és de tota la línia: no cal cap parada.
    expect(_server.count('/delays/'), 1);
    expect(
      find.text('Obre la línia des d’una parada per veure’n la puntualitat.'),
      findsNothing,
    );
  });

  testWidgets('el botó enrere d’una línia desada tanca la fitxa', (
    tester,
  ) async {
    await _pump(tester);
    _post(const OpenLineRequest(_l3));
    await _settle(tester);

    await tester.tap(find.byIcon(Icons.arrow_back_ios));
    await _settle(tester);

    // Ni fitxa de línia ni cap fitxa de parada inventada.
    expect(find.byType(LineDetailSheetContent), findsNothing);
    expect(find.byType(StopModalContent), findsNothing);
    expect(_cleared, 1);
    expect(_server.count('/stops/'), 0);
  });

  testWidgets('la X tanca la fitxa de línia a qualsevol alçada', (
    tester,
  ) async {
    await _pump(tester);
    // Mòbil estret, on la capçalera va més justa.
    tester.view.physicalSize = const Size(360, 1000);

    // Tal com s'obre, desplegada del tot i plegada fins al mínim.
    for (final drag in [0.0, -900.0, 250.0]) {
      final clearedBefore = _cleared;
      _requests.value = null;
      _post(const OpenLineRequest(_l3));
      await _settle(tester);
      await tester.tap(find.text('Parades'));
      await _settle(tester);

      await tester.timedDrag(
        find.text('TMB Metro'),
        Offset(0, drag),
        const Duration(milliseconds: 600),
      );
      await _settle(tester);
      expect(find.byType(LineDetailSheetContent), findsOneWidget);

      final close = find.byTooltip('Tancar').hitTestable();
      expect(close, findsOneWidget, reason: 'arrossegada $drag');
      await tester.tap(close);
      await _settle(tester);

      expect(find.byType(LineDetailSheetContent), findsNothing);
      expect(find.byType(StopModalContent), findsNothing);
      expect(_cleared, clearedBefore + 1);
    }
  });

  testWidgets('la fitxa d’una línia desada mostra el punt de llibre de desar', (
    tester,
  ) async {
    await _pump(tester);
    _post(const OpenLineRequest(_l3));
    await _settle(tester);

    expect(
      find.byWidgetPredicate(
        (widget) => widget is Tooltip && widget.message == 'Desa la línia',
      ),
      findsOneWidget,
    );
  });

  group('mai hi ha dues fitxes', () {
    testWidgets('una línia substitueix la fitxa d’una parada oberta', (
      tester,
    ) async {
      await _pump(tester);
      _post(const OpenStopRequest(_stop));
      await _settle(tester);
      expect(find.byType(StopModalContent), findsOneWidget);

      _post(const OpenLineRequest(_l3));
      await _settle(tester);

      expect(find.byType(StopModalContent), findsNothing);
      expect(find.byType(LineDetailSheetContent), findsOneWidget);
    });

    testWidgets('una parada substitueix la fitxa d’una línia oberta', (
      tester,
    ) async {
      await _pump(tester);
      _post(const OpenLineRequest(_l3));
      await _settle(tester);
      expect(find.byType(LineDetailSheetContent), findsOneWidget);

      _post(const OpenStopRequest(_stop));
      await _settle(tester);

      expect(find.byType(LineDetailSheetContent), findsNothing);
      expect(find.byType(StopModalContent), findsOneWidget);
      // El recorregut de la línia ja no és al mapa.
      expect(_cleared, greaterThanOrEqualTo(1));
    });

    testWidgets('una línia substitueix una altra sense esborrar la nova', (
      tester,
    ) async {
      await _pump(tester);
      _post(const OpenLineRequest(_l3));
      await _settle(tester);
      final routesBefore = _routes.length;

      _post(const OpenLineRequest(_l1));
      await _settle(tester);

      expect(find.byType(LineDetailSheetContent), findsOneWidget);
      expect(find.text('L1'), findsWidgets);
      expect(_routes.length, greaterThan(routesBefore));
      expect(_routes.last.lineName, 'L1');
      // Només s'ha esborrat un cop (en substituir), no en acabar de tancar-se
      // l'antiga.
      expect(_cleared, 1);
    });

    testWidgets('dues parades seguides deixen només la darrera', (
      tester,
    ) async {
      await _pump(tester);
      const other = Stop(
        id: 's2',
        name: 'Zona Universitària',
        latitude: 41.38,
        longitude: 2.11,
        agencyId: 'tmb',
      );

      _post(const OpenStopRequest(_stop));
      await tester.pump();
      _post(const OpenStopRequest(other));
      await _settle(tester);

      expect(find.byType(StopModalContent), findsOneWidget);
      expect(find.text('Parada s2'), findsWidgets);
    });
  });

  group('missatges de la fitxa de parada', () {
    testWidgets('el punt de llibre sense sessió avisa per sobre de la fitxa', (
      tester,
    ) async {
      await _pump(tester);
      _post(const OpenStopRequest(_stop));
      await _settle(tester);
      expect(find.byType(StopModalContent), findsOneWidget);

      await tester.tap(find.byTooltip('Desa la parada'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Visible i tocable: no queda per darrere de la fitxa modal.
      expect(
        find.text('Inicia sessió per desar parades.').hitTestable(),
        findsOneWidget,
      );
      // La fitxa no ha canviat de mida ni té el botó tapat.
      expect(find.text('Reportar arribada'), findsOneWidget);
    });

    testWidgets('si la fitxa es tanca abans, el missatge no falla', (
      tester,
    ) async {
      await _pump(tester);
      _post(const OpenStopRequest(_stop));
      await _settle(tester);

      await tester.tap(find.byTooltip('Desa la parada'));
      await tester.tap(find.byIcon(Icons.arrow_back_ios).first);
      await _settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(StopModalContent), findsNothing);
    });
  });

  group('recorregut tardà', () {
    testWidgets('si la fitxa es tanca abans, el recorregut no es dibuixa', (
      tester,
    ) async {
      await _pump(tester);
      _server.gates['geometry'] = Completer<void>();

      _post(const OpenLineRequest(_l3));
      await _settle(tester);
      // Mentre no arriba, el mapa té les parades unides.
      expect(_routes.single.path, _routes.single.stops);
      await tester.tap(find.byIcon(Icons.arrow_back_ios));
      await _settle(tester);
      _server.gates['geometry']!.complete();
      await _settle(tester);

      expect(_routes, hasLength(1));
    });

    testWidgets('si la fitxa es substitueix, només dibuixa la nova', (
      tester,
    ) async {
      await _pump(tester);
      _server.gates['geometry'] = Completer<void>();

      _post(const OpenLineRequest(_l3));
      await _settle(tester);
      _post(const OpenLineRequest(_l1));
      await _settle(tester);
      _routes.clear();
      _server.gates['geometry']!.complete();
      await _settle(tester);

      expect(_routes.map((route) => route.lineName), ['L1']);
      expect(_routes.single.path, hasLength(3));
    });
  });
}
