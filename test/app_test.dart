import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/active_route/fixtures/active_route_fixture.dart';
import 'features/routes/fixtures/session_fixture.dart';

const _l3 = FavouriteLine(
  agencyId: 'tmb',
  routeId: 'r3',
  name: 'L3',
  colorValue: 0xFF32AC44,
  operatorName: 'TMB Metro',
);

int _tabIndex(WidgetTester tester) =>
    tester.widget<IndexedStack>(find.byType(IndexedStack).first).index ?? -1;

Future<void> _pumpShell(WidgetTester tester, MapTargetInbox inbox) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues({});

  await tester.pumpWidget(MaterialApp(home: AppShell(mapTargetInbox: inbox)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('en tocar la notificació, obre el detall de la ruta activa', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeActiveRouteBackend();
    final store = ActiveRouteStore.instance = backend.store(
      await testSession(),
    );
    addTearDown(() {
      store.dispose();
      ActiveRouteStore.instance = ActiveRouteStore();
    });
    // Abans de crear la pantalla, com quan la notificació obre l'app.
    await store.start(l3AndL5());
    await store.requestOpen();
    await _pumpShell(tester, MapTargetInbox());
    expect(find.byType(RouteDetailScreen), findsOneWidget);

    // Amb l'app oberta, torna al detall i no n'obre un a sobre de l'altre.
    await store.requestOpen();
    await tester.pumpAndSettle();
    expect(find.byType(RouteDetailScreen), findsOneWidget);
    await store.finish();
  });

  group('AppShell: peticions per al mapa', () {
    testWidgets('des del perfil: tanca les pantalles i obre la línia', (
      tester,
    ) async {
      final inbox = MapTargetInbox();
      await _pumpShell(tester, inbox);

      // Perfil (pestanya) i una pantalla oberta a sobre.
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      expect(_tabIndex(tester), 2);
      Navigator.of(tester.element(find.byType(AppShell))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Pantalla oberta')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pantalla oberta'), findsOneWidget);

      inbox.post(const OpenLineRequest(_l3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Pantalla oberta'), findsNothing);
      expect(_tabIndex(tester), 0);
      expect(find.byType(LineDetailSheetContent), findsOneWidget);
    });

    testWidgets('des de dues pantalles apilades, també arriba al mapa', (
      tester,
    ) async {
      final inbox = MapTargetInbox();
      await _pumpShell(tester, inbox);
      final navigator = Navigator.of(tester.element(find.byType(AppShell)));
      for (final name in ['Primera', 'Segona']) {
        navigator.push<void>(
          MaterialPageRoute<void>(builder: (_) => Scaffold(body: Text(name))),
        );
        await tester.pumpAndSettle();
      }

      inbox.post(const OpenLineRequest(_l3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Primera'), findsNothing);
      expect(find.text('Segona'), findsNothing);
      expect(_tabIndex(tester), 0);
      expect(find.byType(LineDetailSheetContent), findsOneWidget);
    });

    testWidgets('si ja hi ha una fitxa, la nova la substitueix', (
      tester,
    ) async {
      final inbox = MapTargetInbox();
      await _pumpShell(tester, inbox);

      inbox.post(const OpenLineRequest(_l3));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LineDetailSheetContent), findsOneWidget);

      inbox.post(
        const OpenLineRequest(
          FavouriteLine(
            agencyId: 'tmb',
            routeId: 'r1',
            name: 'L1',
            colorValue: 0xFFE02B28,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(LineDetailSheetContent), findsOneWidget);
    });

    testWidgets('una parada centra el mapa i en mostra la fitxa', (
      tester,
    ) async {
      final inbox = MapTargetInbox();
      await _pumpShell(tester, inbox);
      await tester.tap(find.text('Rutes'));
      await tester.pumpAndSettle();
      expect(_tabIndex(tester), 1);

      inbox.post(
        const OpenStopRequest(
          Stop(
            id: 's1',
            name: 'Palau Reial',
            latitude: 41.5,
            longitude: 2.25,
            agencyId: 'tmb',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(_tabIndex(tester), 0);
      final camera = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!
          .camera;
      expect(camera.center.latitude, closeTo(41.5, 0.001));
      expect(camera.center.longitude, closeTo(2.25, 0.001));
      expect(camera.zoom, greaterThanOrEqualTo(16));
      expect(find.byType(StopModalContent), findsOneWidget);
    });
  });
}
