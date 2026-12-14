import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/services/favourite_routes_api_service.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';
import 'package:app_mobilicat/features/routes/services/saved_itineraries_store.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/routes_screen.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/saved_routes_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/favourite_route_fixture.dart';
import '../fixtures/sample_itinerary.dart';

late SessionService _session;
late FakeFavouriteRoutesService _service;
final _opened = <(PlannerPlace, PlannerPlace)>[];

Future<void> _pump(
  WidgetTester tester, {
  bool signedIn = true,
  List<FavouriteRoute>? routes,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);

  FlutterSecureStorage.setMockInitialValues({});
  _session = SessionService(
    client: MockClient((_) async => http.Response('', 200)),
  );
  if (signedIn) {
    await tester.runAsync(
      () => _session.signIn(accessToken: 'tok', refreshToken: 'ref'),
    );
  }
  _service = FakeFavouriteRoutesService(
    routes:
        routes ??
        [sampleFavourite(), sampleFavourite(id: 'fav-2', name: 'Gimnàs')],
  );
  _opened.clear();
  final viewModel = SavedRoutesViewModel(service: _service, session: _session);
  addTearDown(viewModel.dispose);

  // La pantalla de login també fa servir la sessió global.
  SessionService.instance = _session;

  await tester.pumpWidget(
    MaterialApp(
      home: RoutesScreen(
        viewModel: viewModel,
        onOpenRoute: (origin, destination) =>
            _opened.add((origin, destination)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester, String item) async {
  await tester.tap(find.byTooltip('Opcions de la ruta').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sense sessió demana iniciar-la', (tester) async {
    await _pump(tester, signedIn: false);

    expect(
      find.text('Inicia sessió per veure les teves rutes desades'),
      findsOneWidget,
    );

    // La pantalla de login no cap en 432 px d'amplada.
    tester.view.devicePixelRatio = 2;
    await tester.tap(find.text('Inicia sessió'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('mostra el spinner mentre carrega', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final session = SessionService(
      client: MockClient((_) async => http.Response('', 200)),
    );
    await tester.runAsync(
      () => session.signIn(accessToken: 'tok', refreshToken: 'ref'),
    );
    final viewModel = SavedRoutesViewModel(
      service: FakeFavouriteRoutesService(),
      session: session,
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: RoutesScreen(viewModel: viewModel, onOpenRoute: (_, _) {}),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('estat buit', (tester) async {
    await _pump(tester, routes: []);

    expect(find.text('Encara no tens rutes desades'), findsOneWidget);
    expect(
      find.textContaining('Desa una ruta des del detall d’un itinerari'),
      findsOneWidget,
    );
  });

  testWidgets('error amb «Torna-ho a provar»', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final session = SessionService(
      client: MockClient((_) async => http.Response('', 200)),
    );
    await tester.runAsync(
      () => session.signIn(accessToken: 'tok', refreshToken: 'ref'),
    );
    final service = FakeFavouriteRoutesService(routes: [sampleFavourite()])
      ..error = const FavouriteRoutesException(
        FavouriteRoutesErrorKind.connection,
      );
    final viewModel = SavedRoutesViewModel(service: service, session: session);
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: RoutesScreen(viewModel: viewModel, onOpenRoute: (_, _) {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('No s’ha pogut connectar amb el servidor.'),
      findsOneWidget,
    );

    service.error = null;
    await tester.tap(find.text('Torna-ho a provar'));
    await tester.pumpAndSettle();

    expect(find.text('Casa a la feina'), findsOneWidget);
  });

  testWidgets('si les rutes fallen, les parades desades es mostren', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final session = SessionService(
      client: MockClient((_) async => http.Response('', 200)),
    );
    await tester.runAsync(
      () => session.signIn(accessToken: 'tok', refreshToken: 'ref'),
    );

    // El backend desplegat té /me/favourite-stations però no
    // /me/favourite-routes (404).
    final routes = FakeFavouriteRoutesService(routes: [sampleFavourite()])
      ..error = const FavouriteRoutesException(
        FavouriteRoutesErrorKind.notAvailable,
      );
    final viewModel = SavedRoutesViewModel(service: routes, session: session);
    addTearDown(viewModel.dispose);
    final stations = FavouriteStationsStore(
      service: FavouriteStationsApiService(
        session: session,
        client: MockClient(
          (_) async => http.Response(
            '[{"stationId":"s1","type":"stop","name":"Urquinaona",'
            '"color":0,"stationName":"Urquinaona","agencyId":"tmb"}]',
            200,
          ),
        ),
      ),
      session: session,
    );
    addTearDown(stations.dispose);
    await tester.runAsync(stations.load);

    await tester.pumpWidget(
      MaterialApp(
        home: RoutesScreen(
          viewModel: viewModel,
          stations: stations,
          onOpenRoute: (_, _) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Parades desades'), findsOneWidget);
    expect(find.text('Urquinaona'), findsOneWidget);
    expect(find.text('Desar rutes encara no està disponible.'), findsOneWidget);

    routes.error = null;
    await tester.tap(find.text('Torna-ho a provar'));
    await tester.pumpAndSettle();

    expect(find.text('Casa a la feina'), findsOneWidget);
    expect(find.text('Urquinaona'), findsOneWidget);

    // Tocar la parada n'obre la fitxa al mapa.
    final inbox = MapTargetInbox.instance;
    addTearDown(() => MapTargetInbox.instance = inbox);
    MapTargetInbox.instance = MapTargetInbox();
    await tester.tap(find.text('Urquinaona'));
    final request = MapTargetInbox.instance.requests.value;
    expect(request, isA<OpenStopRequest>());
    final stop = (request! as OpenStopRequest).stop;
    expect(stop.id, 's1');
    expect(stop.agencyId, 'tmb');
  });

  testWidgets('cada ruta mostra nom, extrems, dies, hora i mitjans', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Casa a la feina'), findsOneWidget);
    expect(find.text('Gimnàs'), findsOneWidget);
    expect(find.text('Casa → Feina'), findsNWidgets(2));
    expect(find.text('Feiners · Sortida a les 08:30'), findsNWidgets(2));
    expect(find.byIcon(Icons.directions_walk_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.directions_transit_rounded), findsNWidgets(2));
  });

  testWidgets('etiquetes de dies i d’arribada', (tester) async {
    await _pump(
      tester,
      routes: [
        sampleFavourite(
          weekdays: const ['monday', 'wednesday', 'sunday'],
          timePreference: 'ARRIVE_BY',
        ),
        sampleFavourite(
          id: 'fav-2',
          weekdays: const [
            'monday',
            'tuesday',
            'wednesday',
            'thursday',
            'friday',
            'saturday',
            'sunday',
          ],
        ),
      ],
    );

    expect(find.text('Dl Dc Dg · Arribada a les 08:30'), findsOneWidget);
    expect(find.text('Cada dia · Sortida a les 08:30'), findsOneWidget);
  });

  testWidgets('un nom de lloc nul es mostra com «Punt al mapa»', (
    tester,
  ) async {
    await _pump(
      tester,
      routes: [sampleFavourite(toName: null, toType: 'LOCATION')],
    );

    expect(find.text('Casa → Punt al mapa'), findsOneWidget);
  });

  testWidgets('una estació sense nom es mostra com «Estació de bicicletes»', (
    tester,
  ) async {
    await _pump(
      tester,
      routes: [sampleFavourite(toName: null, toType: 'STATION')],
    );

    expect(find.text('Casa → Estació de bicicletes'), findsOneWidget);
  });

  testWidgets('tocar una ruta l’obre amb origen i destí', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Casa a la feina'));
    await tester.pumpAndSettle();

    expect(_opened, hasLength(1));
    final (origin, destination) = _opened.single;
    expect(origin.label, 'Casa');
    expect(origin.point, const LatLng(41.37, 2.16));
    expect(destination.label, 'Feina');
    expect(destination.point, const LatLng(41.4, 2.18));
  });

  testWidgets('tocar una ruta amb itinerari desat obre aquell itinerari', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const store = SavedItinerariesStore();
    await store.save(sampleFavourite(), sampleItinerary());
    await _pump(tester);

    await tester.tap(find.text('Casa a la feina'));
    await tester.pumpAndSettle();

    expect(_opened, isEmpty);
    expect(find.byType(RouteDetailScreen), findsOneWidget);
    expect(find.text('09:00 – 09:26'), findsOneWidget);
    expect(find.text('L3'), findsWidgets);
    expect(find.byTooltip('Ruta desada'), findsOneWidget);

    // Girar-la la busca al planificador, del destí a l'origen.
    await tester.tap(find.byTooltip('Intercanvia origen i destí'));
    await tester.pumpAndSettle();
    expect(find.byType(RouteDetailScreen), findsNothing);
    expect(_opened.single.$1.label, 'Feina');
    expect(_opened.single.$2.label, 'Casa');

    // I les opcions d'ara es poden buscar des del menú.
    await _openMenu(tester, 'Cerca les opcions d’ara');
    expect(_opened.last.$1.label, 'Casa');
  });

  testWidgets('canviar el nom envia només el nom', (tester) async {
    await _pump(tester);

    await _openMenu(tester, 'Canvia el nom');
    await tester.enterText(find.byType(TextField), 'Feina nova');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Desa'));
    await tester.pumpAndSettle();

    expect(_service.renamed, [('fav-1', 'Feina nova')]);
    expect(find.text('Feina nova'), findsOneWidget);
  });

  testWidgets('el nom buit no es pot desar', (tester) async {
    await _pump(tester);

    await _openMenu(tester, 'Canvia el nom');
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();

    final save = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Desa'),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('esborrar demana confirmació', (tester) async {
    await _pump(tester);

    await _openMenu(tester, 'Esborra');
    expect(find.text('Vols esborrar aquesta ruta?'), findsOneWidget);

    await tester.tap(find.text('Cancel·la'));
    await tester.pumpAndSettle();
    expect(_service.deleted, isEmpty);
    expect(find.text('Casa a la feina'), findsOneWidget);

    await _openMenu(tester, 'Esborra');
    await tester.tap(find.widgetWithText(FilledButton, 'Esborra'));
    await tester.pumpAndSettle();

    expect(_service.deleted, ['fav-1']);
    expect(find.text('Casa a la feina'), findsNothing);
    expect(find.text('Gimnàs'), findsOneWidget);
  });

  testWidgets('si esborrar falla, la ruta torna i hi ha un missatge', (
    tester,
  ) async {
    await _pump(tester);
    _service.error = const FavouriteRoutesException(
      FavouriteRoutesErrorKind.server,
    );

    await _openMenu(tester, 'Esborra');
    await tester.tap(find.widgetWithText(FilledButton, 'Esborra'));
    await tester.pumpAndSettle();

    expect(find.text('Casa a la feina'), findsOneWidget);
    expect(
      find.text('El servidor no respon ara mateix. Torna-ho a provar.'),
      findsOneWidget,
    );
  });
}
