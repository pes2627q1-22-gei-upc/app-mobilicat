import 'dart:convert';

import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/route_planner_panel.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/share/model/shared_link.dart';
import 'package:app_mobilicat/features/share/services/link_sharer.dart';
import 'package:app_mobilicat/features/share/services/shared_link_opener.dart';
import 'package:app_mobilicat/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/sample_itinerary.dart';
import '../../routes/fixtures/session_fixture.dart';

const _incident = <String, Object?>{
  'incidentId': 'i1',
  'type': 'DELAY',
  'source': 'COMMUNITY',
  'status': 'ACTIVE',
  'agencyId': 'tmb',
  'routeId': null,
  'stopId': 's1',
  'description': 'Retard per obres',
};

/// Obrir enllaços compartits (#292).
void main() {
  late Map<String, Object?> responses;
  late SharedLinkOpener opener;

  Future<void> setUpBackend() async {
    responses = {
      '/stops/tmb/s1': {
        'stopId': 's1',
        'stopName': 'Palau Reial',
        'geom': {
          'type': 'Point',
          'coordinates': [2.25, 41.5],
        },
      },
      '/lines/tmb/r3': {
        'routeId': 'r3',
        'routeShortName': 'L3',
        'routeType': 'SUBWAY',
        'routeColor': 0x32AC44FF,
      },
      '/incidents/i1': _incident,
    };
    final client = MockClient((request) async {
      final body = responses[request.url.path];
      if (body == null) {
        return http.Response('{"message":"Incident not found"}', 404);
      }
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    });
    opener = SharedLinkOpener(
      stops: StopsApiService(client: client),
      incidents: IncidentsService(client: client, session: await testSession()),
    );
  }

  group('què s’obre', () {
    setUp(setUpBackend);

    test('la parada, amb el nom i on és', () async {
      final request = await opener.resolve(
        const SharedStopLink(agencyId: 'tmb', stopId: 's1'),
      );
      final stop = (request as OpenStopRequest).stop;
      expect(
        (stop.id, stop.agencyId, stop.name, stop.latitude),
        ('s1', 'tmb', 'Palau Reial', 41.5),
      );
      expect(request.showIncidents, isFalse);
    });

    test('la incidència d’una parada, per les incidències', () async {
      final request = await opener.resolve(const SharedIncidentLink('i1'));
      expect((request as OpenStopRequest).showIncidents, isTrue);
    });

    test('la incidència d’una línia, amb el nom i el color', () async {
      responses['/incidents/i1'] = {
        ..._incident,
        'stopId': null,
        'routeId': 'r3',
      };
      final request = await opener.resolve(const SharedIncidentLink('i1'));
      final line = (request as OpenLineRequest).line;
      expect(
        (line.name, line.colorValue, line.transportType),
        ('L3', 0xFF32AC44, 'subway'),
      );
      expect(request.showIncidents, isTrue);
    });

    test('el que ja no hi és ho diu', () async {
      responses
        ..remove('/stops/tmb/s1')
        ..['/incidents/i1'] = {..._incident, 'status': 'EXPIRED'};
      Matcher says(String text) => throwsA(
        isA<SharedLinkException>().having((e) => e.message, 'message', text),
      );
      await expectLater(
        opener.resolve(const SharedStopLink(agencyId: 'tmb', stopId: 's1')),
        says('No s’ha pogut obrir l’enllaç. Pot ser que ja no existeixi.'),
      );
      await expectLater(
        opener.resolve(const SharedIncidentLink('i1')),
        says('La incidència compartida ja ha acabat.'),
      );
      await expectLater(
        opener.resolve(const SharedIncidentLink('i2')),
        says('Aquesta incidència ja no existeix.'),
      );
    });
  });

  group('a l’app', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> pumpShell(WidgetTester tester, {SharedLink? link}) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({});
      await tester.runAsync(setUpBackend);
      await tester.pumpWidget(
        MaterialApp(
          home: AppShell(
            mapTargetInbox: MapTargetInbox(),
            initialLink: link,
            linkOpener: opener,
          ),
        ),
      );
      await settle(tester);
    }

    MapCamera camera(WidgetTester tester) => tester
        .widget<FlutterMap>(find.byType(FlutterMap).first)
        .mapController!
        .camera;

    testWidgets('s’obre per una parada: mapa centrat i fitxa', (tester) async {
      await pumpShell(
        tester,
        link: const SharedStopLink(agencyId: 'tmb', stopId: 's1'),
      );
      expect(find.byType(StopModalContent), findsOneWidget);
      expect(camera(tester).center.latitude, closeTo(41.5, 0.001));
    });

    testWidgets('s’obre per una ruta: planificador amb els dos extrems', (
      tester,
    ) async {
      final link = SharedLink.tryParse(
        Uri.parse('/ruta?de=41.50,2.20&a=41.52,2.24&nomDe=Casa&nomA=Feina'),
      );
      await pumpShell(tester, link: link);
      final panel = tester.widget<RoutePlannerPanel>(
        find.byType(RoutePlannerPanel),
      );
      expect(
        (panel.origin?.label, panel.destination?.label),
        ('Casa', 'Feina'),
      );
      // El mapa mostra la ruta, no el punt on comença l'app.
      expect(camera(tester).center.latitude, closeTo(41.51, 0.02));
    });

    for (final (name, day, notice) in [
      ('', DateTime(2100, 1, 2), 'Itinerari compartit per al 02/01/2100.'),
      (
        ' que ja ha passat',
        DateTime(2026, 1, 2),
        'Itinerari compartit del 02/01/2026. Ja ha passat: torna enrere per '
            'veure les opcions d’ara.',
      ),
    ]) {
      testWidgets('s’obre per un itinerari$name: el detall, i a sota el '
          'planificador', (tester) async {
        final uri = LinkSharer.linkToItinerary(sampleItinerary(day))
            .toUri('https://mobili.cat');
        await pumpShell(tester, link: SharedLink.tryParse(uri));

        expect(find.byType(RouteDetailScreen), findsOneWidget);
        expect(find.text(notice), findsOneWidget);

        await tester.tap(find.byTooltip('Tornar'));
        await settle(tester);
        expect(find.byType(RouteDetailScreen), findsNothing);
        expect(
          tester
              .widget<RoutePlannerPanel>(find.byType(RoutePlannerPanel))
              .destination
              ?.label,
          'Basílica de la Sagrada Família',
        );
      });
    }

    testWidgets('s’obre per una incidència de línia: la seva pestanya', (
      tester,
    ) async {
      await pumpShell(tester);
      responses['/incidents/i1'] = {
        ..._incident,
        'stopId': null,
        'routeId': 'r3',
      };
      SharedLinkInbox.instance.links.value = const SharedIncidentLink('i1');
      await settle(tester);
      expect(
        tester
            .widget<LineDetailSheetContent>(find.byType(LineDetailSheetContent))
            .showIncidents,
        isTrue,
      );
      expect(find.text('Informar incidència de la línia'), findsOneWidget);
    });

    testWidgets('si no existeix, queda el mapa amb un avís', (tester) async {
      await pumpShell(tester, link: const SharedIncidentLink('i2'));
      expect(find.text('Aquesta incidència ja no existeix.'), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);
    });

    testWidgets('l’adreça amb què s’obre l’app arriba a AppShell', (
      tester,
    ) async {
      tester.platformDispatcher.defaultRouteNameTestValue = '/parada/tmb/s1';
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      await tester.pumpWidget(const MobiliCatApp());
      final shell = tester.widget<AppShell>(find.byType(AppShell));
      expect(shell.initialLink, isA<SharedStopLink>());
      await settle(tester);
    });

    testWidgets('amb l’app oberta, un enllaç no n’obre una altra a sobre', (
      tester,
    ) async {
      final inbox = SharedLinkInbox();
      tester.binding.addObserver(inbox);
      addTearDown(() => tester.binding.removeObserver(inbox));
      await tester.pumpWidget(const MobiliCatApp());
      await settle(tester);
      await tester.binding.handlePushRoute('/incidencia/i1');
      await settle(tester);
      expect(inbox.links.value, isA<SharedIncidentLink>());
      expect(find.byType(AppShell, skipOffstage: false), findsOneWidget);
    });
  });
}
