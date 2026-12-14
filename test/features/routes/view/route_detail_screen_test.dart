import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/routes/services/favourite_routes_api_service.dart';
import 'package:app_mobilicat/features/routes/services/saved_itineraries_store.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/widgets/save_route_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/sample_itinerary.dart';

final DateTime _day = DateTime(2026, 11, 18);

Future<void> _pumpDetail(
  WidgetTester tester, {
  VoidCallback? onSave,
  FavouriteRoutesApiService? service,
  bool withOtp = false,
  List<IncidentReport> userIncidents = const [],
}) async {
  // Pantalla alta perquè tota la llista de trams es construeixi.
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: RouteDetailScreen(
        itinerary: sampleItinerary(_day, withOtp),
        onSave: onSave,
        favouriteRoutesService: service,
        showMapTiles: false,
        userIncidents: userIncidents,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Sessió global iniciada i un servei amb el backend simulat.
Future<FavouriteRoutesApiService> _signedInService(
  WidgetTester tester,
  MockClientHandler handler,
) async {
  FlutterSecureStorage.setMockInitialValues({});
  final client = MockClient(handler);
  final session = SessionService(client: client);
  await tester.runAsync(
    () => session.signIn(accessToken: 'tok', refreshToken: 'ref'),
  );
  SessionService.instance = session;
  return FavouriteRoutesApiService(client: client, session: session);
}

void main() {
  testWidgets('capçalera amb sortida, arribada, durada i transbords', (
    tester,
  ) async {
    await _pumpDetail(tester);

    expect(find.text('09:00 – 09:26'), findsOneWidget);
    expect(find.text('26 min · 1 transbord · 650 m a peu'), findsOneWidget);
    expect(
      find.text('Carrer de Balmes, 12 → Basílica de la Sagrada Família'),
      findsOneWidget,
    );
  });

  testWidgets('mostra els trams en ordre, amb el transbord i les esperes', (
    tester,
  ) async {
    await _pumpDetail(tester);

    // Insígnies de les dues línies (al resum i a la llista).
    expect(find.text('L3'), findsWidgets);
    expect(find.text('L5'), findsWidgets);
    expect(find.text('direcció Trinitat Nova'), findsOneWidget);
    expect(find.text('direcció Vall d’Hebron'), findsOneWidget);

    expect(find.text('Camina 4 min'), findsOneWidget);
    expect(find.text('Espera 4 min'), findsOneWidget);
    expect(find.text('Baixa a Diagonal'), findsOneWidget);
    expect(find.text('Transbord · camina 3 min'), findsOneWidget);
    expect(find.text('Espera 2 min'), findsOneWidget);
    expect(find.text('Baixa a Sagrada Família'), findsOneWidget);
    expect(find.text('Destí'), findsOneWidget);

    // L'ordre de la llista és el de l'itinerari.
    final walkY = tester.getTopLeft(find.text('Camina 4 min')).dy;
    final transferY = tester
        .getTopLeft(find.text('Transbord · camina 3 min'))
        .dy;
    final destinationY = tester.getTopLeft(find.text('Destí')).dy;
    expect(walkY, lessThan(transferY));
    expect(transferY, lessThan(destinationY));
  });

  testWidgets('indica el temps real, el teòric i les incidències', (
    tester,
  ) async {
    await _pumpDetail(tester);

    // L3 en temps real amb retard; L5 amb l'horari teòric.
    expect(find.text('En directe'), findsOneWidget);
    expect(find.text('+2 min'), findsOneWidget);
    expect(find.text('Horari previst'), findsOneWidget);

    expect(find.text('1 incidència en aquesta ruta'), findsOneWidget);
    expect(
      find.text('Ascensor fora de servei a Sagrada Família'),
      findsOneWidget,
    );
  });

  testWidgets('les parades intermèdies es despleguen', (tester) async {
    await _pumpDetail(tester);

    expect(find.text('Passeig de Gràcia'), findsNothing);

    await tester.tap(find.text('2 parades · 5 min').first);
    await tester.pumpAndSettle();

    expect(find.text('Passeig de Gràcia'), findsOneWidget);
    expect(find.text('Verdaguer'), findsNothing);
  });

  testWidgets('tocar un tram el selecciona sense errors', (tester) async {
    await _pumpDetail(tester);

    await tester.tap(find.text('Camina 4 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camina 4 min'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('el botó de desar crida onSave', (tester) async {
    var saved = 0;
    await _pumpDetail(tester, onSave: () => saved++);

    await tester.tap(find.byTooltip('Desar ruta'));
    expect(saved, 1);
  });

  group('desar la ruta (#187)', () {
    // Nom per defecte: «origen → destí», retallat a 50 caràcters.
    const fullName = 'Carrer de Balmes, 12 → Basílica de la Sagrada Família';

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      SessionService.instance = SessionService();
    });

    testWidgets('sense sessió demana iniciar-la', (tester) async {
      await _pumpDetail(tester, withOtp: true);

      await tester.tap(find.byTooltip('Desar ruta'));
      await tester.pumpAndSettle();

      expect(find.text('Inicia sessió per desar rutes'), findsOneWidget);
      expect(find.text('Cancel·la'), findsOneWidget);
      expect(find.text('Desa la ruta'), findsNothing);

      // La pantalla d'inici de sessió no cap en 432 px d'amplada.
      tester.view.devicePixelRatio = 2;
      await tester.tap(find.text('Inicia sessió'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('«Cancel·la» tanca el diàleg', (tester) async {
      await _pumpDetail(tester, withOtp: true);

      await tester.tap(find.byTooltip('Desar ruta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel·la'));
      await tester.pumpAndSettle();

      expect(find.text('Inicia sessió per desar rutes'), findsNothing);
      expect(find.byType(LoginScreen), findsNothing);
    });

    testWidgets('un itinerari sense ids es desa al dispositiu', (tester) async {
      addTearDown(FavouriteRoutesApiService.clearLocal);
      final service = await _signedInService(
        tester,
        (_) async => http.Response('', 500),
      );
      await _pumpDetail(tester, service: service);

      await tester.tap(find.byTooltip('Desar ruta'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desa'));
      await tester.pumpAndSettle();

      expect(find.text('Desa la ruta'), findsNothing);
      expect(
        find.text('Ruta desada en aquest dispositiu. La trobaràs a Rutes.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Ruta desada'), findsOneWidget);

      final local = FavouriteRoutesApiService.localRoutes.single;
      expect(local.isLocal, isTrue);
      expect(local.route.stretches, hasLength(5));
    });

    testWidgets('el full té els valors per defecte', (tester) async {
      final service = await _signedInService(
        tester,
        (_) async => http.Response('', 500),
      );
      await _pumpDetail(tester, service: service, withOtp: true);

      await tester.tap(find.byTooltip('Desar ruta'));
      await tester.pumpAndSettle();

      expect(find.text('Desa la ruta'), findsOneWidget);

      final name = tester.widget<TextField>(find.byType(TextField));
      expect(name.controller!.text, fullName.substring(0, 50));

      final selected = {
        for (final chip in tester.widgetList<FilterChip>(
          find.byType(FilterChip),
        ))
          (chip.label as Text).data!: chip.selected,
      };
      expect(selected, {
        'Dl': true,
        'Dt': true,
        'Dc': true,
        'Dj': true,
        'Dv': true,
        'Ds': false,
        'Dg': false,
      });

      expect(find.text('Sortida a les'), findsOneWidget);
      expect(find.text('Arribada a les'), findsOneWidget);
      final preference = tester.widget<SegmentedButton<dynamic>>(
        find.byWidgetPredicate((widget) => widget is SegmentedButton),
      );
      expect(preference.selected.single.toString(), 'TimePreference.departAt');

      expect(
        find.descendant(
          of: find.byType(SaveRouteSheet),
          matching: find.text('09:00'),
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Desa'), findsOneWidget);
    });

    testWidgets('no es pot desar sense cap dia seleccionat', (tester) async {
      final service = await _signedInService(
        tester,
        (_) async => http.Response('', 500),
      );
      await _pumpDetail(tester, service: service, withOtp: true);

      await tester.tap(find.byTooltip('Desar ruta'));
      await tester.pumpAndSettle();
      for (final day in ['Dl', 'Dt', 'Dc', 'Dj', 'Dv']) {
        await tester.tap(find.text(day));
        await tester.pump();
      }

      final save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Desa'),
      );
      expect(save.onPressed, isNull);
    });

    testWidgets('desar amb èxit tanca el full i marca la ruta', (tester) async {
      SharedPreferences.setMockInitialValues({});
      late http.Request request;
      final service = await _signedInService(tester, (req) async {
        request = req;
        return http.Response(
          jsonEncode({
            'favouriteRouteId': 'fav-1',
            'personalizedRouteId': 'pr-1',
            'name': fullName.substring(0, 50),
            'weekdays': ['monday'],
            'targetTime': '09:00',
            'timePreference': 'DEPART_AT',
            'route': {
              'startTime': '09:00:00',
              'endTime': '09:26:00',
              'medianOffset': 0,
              'stretches': <Object>[],
            },
          }),
          201,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await _pumpDetail(tester, service: service, withOtp: true);

      await tester.tap(find.byTooltip('Desar ruta'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desa'));
      await tester.pumpAndSettle();

      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(request.url.path, '/me/favourite-routes');
      expect(body['timePreference'], 'DEPART_AT');
      expect(body['targetTime'], '09:00');
      expect(body['weekdays'], [
        'monday',
        'tuesday',
        'wednesday',
        'thursday',
        'friday',
      ]);
      expect((body['itinerary'] as Map)['legs'], hasLength(5));

      expect(find.text('Desa la ruta'), findsNothing);
      expect(find.text('Ruta desada. La trobaràs a Rutes.'), findsOneWidget);
      expect(find.byIcon(Icons.bookmark), findsOneWidget);
      // L'itinerari triat queda desat, no només els extrems.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SavedItinerariesStore.keyFor('fav-1')), isNotNull);
      expect(find.byTooltip('Ruta desada'), findsOneWidget);
      expect(find.byTooltip('Desar ruta'), findsNothing);

      await tester.tap(find.byTooltip('Ruta desada'));
      await tester.pumpAndSettle();

      expect(find.text('Aquesta ruta ja està desada.'), findsOneWidget);
      expect(find.text('Desa la ruta'), findsNothing);
    });

    testWidgets('si el backend no la desa, es desa al dispositiu', (
      tester,
    ) async {
      addTearDown(FavouriteRoutesApiService.clearLocal);
      final service = await _signedInService(
        tester,
        (_) async => http.Response('{}', 400),
      );
      await _pumpDetail(tester, service: service, withOtp: true);

      await tester.tap(find.byTooltip('Desar ruta'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desa'));
      await tester.pumpAndSettle();

      expect(find.text('Desa la ruta'), findsNothing);
      expect(
        find.text('Ruta desada en aquest dispositiu. La trobaràs a Rutes.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.bookmark), findsOneWidget);
      expect(FavouriteRoutesApiService.localRoutes, hasLength(1));
    });
  });

  group('avisos d’usuaris (no oficials)', () {
    const crowding = IncidentReport(
      type: IncidentType.delay,
      // Al costat de Passeig de Gràcia, a la L3.
      location: LatLng(41.3917, 2.1651),
      description: 'Andana plena',
    );

    testWidgets('en obrir la ruta es mostra un avís petit', (tester) async {
      await _pumpDetail(tester, userIncidents: [crowding]);

      expect(find.text('1 avís d’usuaris a la ruta (no oficial)'), findsOne);
      expect(find.text('1 avís d’usuaris · no oficial'), findsOneWidget);
      // L'avís oficial continua sent el de l'operador.
      expect(find.text('1 incidència en aquesta ruta'), findsOneWidget);

      await tester.tap(find.text('1 avís d’usuaris · no oficial'));
      await tester.pumpAndSettle();

      expect(find.text('Retard'), findsOneWidget);
      expect(find.textContaining('Andana plena'), findsOneWidget);
      expect(find.textContaining('No són avisos oficials'), findsOneWidget);
    });

    testWidgets('sense avisos a prop no es mostra res', (tester) async {
      await _pumpDetail(
        tester,
        userIncidents: const [
          IncidentReport(
            type: IncidentType.delay,
            location: LatLng(41.45, 2.247),
          ),
        ],
      );

      expect(find.textContaining('avís d’usuaris'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });
  });
}
