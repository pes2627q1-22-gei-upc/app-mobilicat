import 'dart:convert';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/stops_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/stops_layer.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/share/model/shared_link.dart';
import 'package:app_mobilicat/features/share/services/link_sharer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/sample_itinerary.dart';
import '../../routes/fixtures/session_fixture.dart';

const _stop = Stop(
  id: 's1',
  name: 'Palau Reial',
  latitude: 41.3866,
  longitude: 2.1170,
  transportType: 'subway',
  agencyId: 'tmb',
);

/// Botons de compartir (#291).
void main() {
  late List<String> shared;

  setUp(() {
    shared = [];
    final previous = LinkSharer.instance;
    LinkSharer.instance = LinkSharer(
      systemShare: (text, _) async => shared.add(text),
    );
    addTearDown(() => LinkSharer.instance = previous);
  });

  Future<void> pumpStop(WidgetTester tester, Stop stop) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final previous = IncidentsService.instance;
    addTearDown(() => IncidentsService.instance = previous);
    IncidentsService.instance = IncidentsService(
      client: MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(
            jsonEncode([
              {
                'incidentId': 'i1',
                'type': 'DELAY',
                'source': 'OFFICIAL',
                'status': 'ACTIVE',
                'description': 'Retard per obres',
              },
            ]),
          ),
          200,
        ),
      ),
      session: await tester.runAsync(testSession),
    );
    final api = StopsApiService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    addTearDown(api.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StopModalContent(
            initialStop: stop,
            stopsApiService: api,
            getLineColor: (_) => Colors.green,
            onSelectLine: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('la parada', (tester) async {
    await pumpStop(tester, _stop);
    await tester.tap(find.byTooltip('Comparteix la parada'));
    await tester.pump();
    expect(shared, ['Parada Palau Reial\nhttps://mobili.cat/parada/tmb/s1']);
  });

  testWidgets('una parada que no és del backend no té botó', (tester) async {
    await pumpStop(
      tester,
      const Stop(id: 's1', name: 'Sants', latitude: 41, longitude: 2),
    );
    expect(find.byTooltip('Comparteix la parada'), findsNothing);
  });

  testWidgets('la incidència, amb el lloc on és', (tester) async {
    await pumpStop(tester, _stop);
    await tester.tap(find.byTooltip('Comparteix la incidència'));
    await tester.pump();
    expect(shared.single.split('\n'), [
      'Retard · Palau Reial',
      'Retard per obres',
      'https://mobili.cat/incidencia/i1',
    ]);
  });

  testWidgets('la ruta, amb les hores i les línies', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RouteDetailScreen(
          itinerary: sampleItinerary(DateTime(2026, 12, 12)),
          showMapTiles: false,
          userIncidents: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Comparteix la ruta'));
    await tester.pump();

    final lines = shared.single.split('\n');
    expect(
      lines.first,
      'Ruta de Carrer de Balmes, 12 a Basílica de la Sagrada Família',
    );
    expect(lines[1], '09:00 – 09:26 · L3 → L5');
    final url = Uri.parse(lines.last);
    expect(url.path, '/ruta');
    expect({...url.queryParameters}..remove('i'), {
      'de': '41.38585,2.16545',
      'a': '41.40365,2.17590',
      'nomDe': 'Carrer de Balmes, 12',
      'nomA': 'Basílica de la Sagrada Família',
    });
    final link = SharedLink.tryParse(url)! as SharedRouteLink;
    expect(
      [for (final leg in link.itinerary!.transitLegs) leg.line?.shortName],
      ['L3', 'L5'],
    );
  });

  test('«La teva ubicació» es canvia pel punt del mapa', () {
    final itinerary = sampleItinerary();
    final first = itinerary.legs.first;
    final link = LinkSharer.linkToItinerary(
      Itinerary(
        legs: [
          first.withPlaces(
            from: first.from.withName(PlannerPlace.currentLocationLabel),
          ),
          ...itinerary.legs.skip(1),
        ],
      ),
    );
    expect(link.origin.label, 'Punt al mapa (41.38585, 2.16545)');
    expect(link.itinerary!.origin.name, link.origin.label);
  });

  testWidgets('sense menú de compartir, copia l’enllaç', (tester) async {
    LinkSharer.instance = LinkSharer(
      systemShare: (_, _) => throw Exception('no disponible'),
    );
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await pumpStop(tester, _stop);
    await tester.tap(find.byTooltip('Comparteix la parada'));
    await tester.pumpAndSettle();
    expect(copied, 'https://mobili.cat/parada/tmb/s1');
    expect(find.text('Enllaç copiat.'), findsOneWidget);
  });
}
