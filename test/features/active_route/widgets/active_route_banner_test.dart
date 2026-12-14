import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/active_route/widgets/active_route_banner.dart';
import 'package:app_mobilicat/features/active_route/widgets/active_route_controls.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/session_fixture.dart';
import '../fixtures/active_route_fixture.dart';

/// Bàner de la ruta activa (#307).
void main() {
  late FakeActiveRouteBackend backend;
  late ActiveRouteStore store;
  final opened = <Itinerary>[];

  Future<void> pump(WidgetTester tester, {Widget? child}) async {
    SharedPreferences.setMockInitialValues({});
    opened.clear();
    backend = FakeActiveRouteBackend();
    store = ActiveRouteStore.instance = backend.store(await testSession());
    addTearDown(() {
      store.dispose();
      ActiveRouteStore.instance = ActiveRouteStore();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: child ?? ActiveRouteBanner(onOpen: opened.add)),
      ),
    );
  }

  testWidgets('sense ruta activa no es veu', (tester) async {
    await pump(tester);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('diu què afecta la ruta i obre el detall', (tester) async {
    await pump(tester);
    final itinerary = l3AndL5();
    await store.start(itinerary);
    await tester.pump();
    expect(find.text('Trajecte en curs cap a Clínic'), findsOneWidget);

    backend.affectations = [affectationJson()];
    await store.refresh();
    await tester.pump();
    expect(find.text('L3: 8 min de retard'), findsOneWidget);
    expect(find.text('A la teva ruta cap a Clínic'), findsOneWidget);

    await tester.tap(find.text('L3: 8 min de retard'));
    expect(opened, [itinerary]);
    await store.finish();
  });

  testWidgets('ofereix l’alternativa només si n’hi ha', (tester) async {
    await pump(tester);
    backend.affectations = [affectationJson()];
    await store.start(l3AndL5());
    await tester.pump();
    expect(find.textContaining('Veure alternativa'), findsNothing);

    final alternative = backend.alternative = l3AndL5(line: 'L1');
    backend.affectations = [affectationJson(id: 'delay:2')];
    await store.refresh();
    await tester.pump();
    await tester.tap(find.textContaining('Veure alternativa'));
    expect(opened, [alternative]);
    await store.finish();
  });

  testWidgets('amagat, torna quan arriba un avís nou', (tester) async {
    await pump(tester);
    backend.affectations = [affectationJson()];
    await store.start(l3AndL5());
    await tester.pump();
    await tester.tap(find.byTooltip('Amaga l’avís'));
    await tester.pump();
    expect(find.text('Trajecte en curs cap a Clínic'), findsOneWidget);

    backend.affectations = [
      affectationJson(),
      affectationJson(id: 'incident:1', type: 'INCIDENT'),
    ];
    await store.refresh();
    await tester.pump();
    expect(find.text('I 1 avís més a la teva ruta'), findsOneWidget);
    await store.finish();
  });

  testWidgets('sense l’itinerari es pot finalitzar des del bàner', (
    tester,
  ) async {
    await pump(tester);
    backend.id = 'altre-mobil';
    await store.refresh();
    await tester.pump();
    await tester.tap(find.byTooltip('Finalitzar trajecte'));
    await tester.pumpAndSettle();
    expect(store.route, isNull);
  });

  testWidgets('el detall mostra tots els avisos', (tester) async {
    final itinerary = l3AndL5();
    await pump(
      tester,
      child: ActiveRouteControls(
        itinerary: itinerary,
        askToSignIn: () async {},
        onOpen: opened.add,
      ),
    );
    backend.affectations = [
      affectationJson(type: 'ALERT', description: 'Obres a Sants'),
      affectationJson(
        id: 'incident:1',
        type: 'INCIDENT',
        incidentType: 'SERVICE_CUT',
        isConfirmed: false,
        description: 'No passa cap tren',
      ),
    ];
    final alternative = backend.alternative = l3AndL5(line: 'L1');
    await store.start(itinerary);
    await tester.pump();
    await tester.tap(find.textContaining('Veure alternativa'));
    expect(opened, [alternative]);
    expect(find.text('Obres a Sants'), findsOneWidget);
    expect(find.text('L3: Tall de servei'), findsOneWidget);
    expect(find.text('No passa cap tren'), findsOneWidget);
    expect(
      find.text('Informat per un usuari, sense confirmar.'),
      findsOneWidget,
    );
    await store.finish();
  });
}
