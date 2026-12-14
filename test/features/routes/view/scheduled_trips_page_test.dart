import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_api_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/view/routes_screen.dart';
import 'package:app_mobilicat/features/routes/view/scheduled_trips_screen.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/saved_routes_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/favourite_route_fixture.dart';
import '../fixtures/scheduled_trips_fixture.dart';
import '../fixtures/session_fixture.dart';
import '../scheduled_trip_samples.dart';

late ScheduledTripsService _service;
late FakeScheduledTripsApi _api;

Future<void> _pump(
  WidgetTester tester, {
  bool signedIn = true,
  List<FavouriteRoute>? routes,
  List<ScheduledTrip>? trips,
}) async {
  tester.view.physicalSize = const Size(1500, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});

  final session = await tester.runAsync(() => testSession(signedIn: signedIn));
  SessionService.instance = session!;
  _api = FakeScheduledTripsApi(session);
  if (trips != null) _api.data['u1'] = trips;
  _service = ScheduledTripsService(session: session, api: _api);
  await _service.init();
  addTearDown(_service.dispose);

  final viewModel = SavedRoutesViewModel(
    service: FakeFavouriteRoutesService(routes: routes ?? [sampleFavourite()]),
    session: session,
  );
  addTearDown(viewModel.dispose);

  await tester.pumpWidget(
    MaterialApp(
      home: RoutesScreen(
        viewModel: viewModel,
        stations: FavouriteStationsStore(),
        scheduledTrips: _service,
        onOpenRoute: (_, _) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openCalendar(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Trajectes programats'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('la icona del calendari obre els trajectes programats', (
    tester,
  ) async {
    await _pump(tester, trips: sampleScheduledTrips());

    await _openCalendar(tester);

    expect(find.byType(ScheduledTripsScreen), findsOneWidget);
    // La sincronització amb Google encara no existeix: no es mostra.
    expect(find.byType(GoogleSyncTile), findsNothing);
    expect(find.text('Programa un trajecte'), findsOneWidget);
  });

  testWidgets('sense sessió demana iniciar-la abans d’obrir-lo', (
    tester,
  ) async {
    await _pump(tester, signedIn: false);

    await _openCalendar(tester);

    expect(find.text('Inicia sessió per programar trajectes'), findsOneWidget);
    expect(find.byType(ScheduledTripsScreen), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Inicia sessió'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ScheduledTripsScreen), findsNothing);
  });

  testWidgets('tocar un trajecte l’obre per editar-lo i es desa', (
    tester,
  ) async {
    await _pump(tester, trips: [sampleScheduledTrips().last]);
    await _openCalendar(tester);

    await tester.tap(find.text('Metge'));
    await tester.pumpAndSettle();
    expect(find.text('Edita el trajecte'), findsOneWidget);
    expect(find.text('Afegeix a Google Calendar'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Dentista');
    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();

    expect(find.text('Trajecte desat'), findsOneWidget);
    expect(_service.trips.single.name, 'Dentista');
    expect(_service.trips.single.id, 'st_2');
    expect(_api.data['u1']!.single.name, 'Dentista');
    expect(find.text('Dentista'), findsOneWidget);
  });

  testWidgets('si el backend no respon, ho diu i no canvia res', (
    tester,
  ) async {
    await _pump(tester, trips: [sampleScheduledTrips().last]);
    await _openCalendar(tester);
    _api.error = ScheduledTripsErrorKind.connection;

    await tester.tap(find.text('Metge'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Dentista');
    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();

    expect(
      find.text('No s’ha pogut connectar amb el servidor.'),
      findsOneWidget,
    );
    expect(find.text('Trajecte desat'), findsNothing);
    expect(find.text('Metge'), findsOneWidget);
  });

  testWidgets('en obrir el calendari es tornen a demanar els trajectes', (
    tester,
  ) async {
    await _pump(tester);
    // Creat des d'un altre dispositiu.
    _api.data['u1'] = [
      sampleScheduledTrips().last.copyWith(startDate: DateTime.now()),
    ];

    await _openCalendar(tester);

    expect(find.text('Metge'), findsOneWidget);
  });

  testWidgets('esborrar un trajecte el treu del calendari', (tester) async {
    await _pump(tester, trips: [sampleScheduledTrips().last]);
    await _openCalendar(tester);

    await tester.tap(find.text('Metge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Esborra'));
    await tester.pumpAndSettle();
    // Diàleg de confirmació.
    await tester.tap(find.text('Esborra').last);
    await tester.pumpAndSettle();

    expect(find.text('Trajecte esborrat'), findsOneWidget);
    expect(_service.trips, isEmpty);
    expect(find.text('Cap trajecte programat aquest dia'), findsOneWidget);
  });

  testWidgets('sense rutes desades explica com programar un trajecte', (
    tester,
  ) async {
    await _pump(tester, routes: []);
    await _openCalendar(tester);

    await tester.tap(find.text('Programa un trajecte').first);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Desa una ruta o obre un itinerari per programar-ne un trajecte.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('D’acord'));
    await tester.pumpAndSettle();
    expect(_service.trips, isEmpty);
  });

  testWidgets('amb rutes desades en tria una i obre el full prellenat', (
    tester,
  ) async {
    await _pump(
      tester,
      routes: [
        sampleFavourite(),
        sampleFavourite(id: 'fav-2', name: 'Gimnàs'),
      ],
    );
    await _openCalendar(tester);

    // El dia triat al calendari (el 15 de qualsevol mes en curs).
    final day = ScheduledTrip.dateOnly(DateTime.now());
    await tester.tap(find.text('Programa un trajecte').first);
    await tester.pumpAndSettle();
    expect(find.text('Tria una ruta desada'), findsOneWidget);

    await tester.tap(find.text('Gimnàs'));
    await tester.pumpAndSettle();

    expect(find.text('Programa un trajecte'), findsWidgets);
    expect(find.widgetWithText(TextField, 'Gimnàs'), findsOneWidget);
    expect(find.text('Casa'), findsOneWidget);
    expect(find.text('Feina'), findsOneWidget);
    expect(find.text('Afegeix a Google Calendar'), findsNothing);

    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();

    final saved = _service.trips.single;
    expect(saved.name, 'Gimnàs');
    expect(saved.favouriteRouteId, 'fav-2');
    expect(saved.origin.name, 'Casa');
    expect(saved.origin.point, isNotNull);
    expect(saved.destination.name, 'Feina');
    expect(saved.startDate, day);
    expect(saved.id, 'srv_1');
    expect(saved.syncToGoogle, isFalse);
    expect(find.text('Trajecte desat'), findsOneWidget);
    expect(find.text('Gimnàs'), findsOneWidget);
  });

  testWidgets(
    '«Programa un trajecte» d’una ruta desada obre el full prellenat',
    (tester) async {
      await _pump(tester);

      await tester.tap(find.byTooltip('Opcions de la ruta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Programa un trajecte'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Casa a la feina'), findsOneWidget);
      expect(find.text('Casa'), findsOneWidget);
      expect(find.text('Feina'), findsOneWidget);
      expect(find.text('08:30'), findsOneWidget);
      // La ruta té dies de la setmana: el trajecte es repeteix aquests dies.
      final recurrence = tester
          .widget<SegmentedButton<ScheduledTripRecurrence>>(
            find.byType(SegmentedButton<ScheduledTripRecurrence>),
          );
      expect(recurrence.selected, {ScheduledTripRecurrence.weekly});
      final modes = tester.widget<SegmentedButton<ScheduledTripTimeMode>>(
        find.byType(SegmentedButton<ScheduledTripTimeMode>),
      );
      expect(modes.selected, {ScheduledTripTimeMode.departAt});

      await tester.tap(find.text('Desa'));
      await tester.pumpAndSettle();

      final saved = _service.trips.single;
      expect(saved.favouriteRouteId, 'fav-1');
      expect(saved.minuteOfDay, 8 * 60 + 30);
      expect(saved.recurrence, ScheduledTripRecurrence.weekly);
      expect(saved.weekdays, {
        Weekday.monday,
        Weekday.tuesday,
        Weekday.wednesday,
        Weekday.thursday,
        Weekday.friday,
      });
      expect(saved.durationMinutes, 27);
      expect(saved.startDate, ScheduledTrip.dateOnly(DateTime.now()));
      expect(find.text('Trajecte programat'), findsOneWidget);

      await tester.tap(find.text('Veure'));
      await tester.pumpAndSettle();
      expect(find.byType(ScheduledTripsScreen), findsOneWidget);
    },
  );

  testWidgets('programar una ruta desada sense sessió demana iniciar-la', (
    tester,
  ) async {
    await _pump(tester);
    final signedOut = await tester.runAsync(() => testSession(signedIn: false));
    SessionService.instance = signedOut!;

    await tester.tap(find.byTooltip('Opcions de la ruta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Programa un trajecte'));
    await tester.pumpAndSettle();

    expect(find.text('Inicia sessió per programar trajectes'), findsOneWidget);
    expect(_service.trips, isEmpty);
  });

  testWidgets('una ruta desada amb uns dies concrets els hi prellena', (
    tester,
  ) async {
    await _pump(
      tester,
      routes: [
        sampleFavourite(weekdays: ['tuesday', 'saturday']),
      ],
    );
    await tester.tap(find.byTooltip('Opcions de la ruta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Programa un trajecte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();

    expect(_service.trips.single.recurrence, ScheduledTripRecurrence.weekly);
    expect(_service.trips.single.weekdays, {Weekday.tuesday, Weekday.saturday});
  });

  testWidgets('una ruta desada sense dies és d’un sol cop', (tester) async {
    await _pump(tester, routes: [sampleFavourite(weekdays: [])]);
    await tester.tap(find.byTooltip('Opcions de la ruta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Programa un trajecte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();

    expect(_service.trips.single.recurrence, ScheduledTripRecurrence.once);
    expect(_service.trips.single.weekdays, isEmpty);
  });

  testWidgets('el selector del calendari també prellena els dies', (
    tester,
  ) async {
    await _pump(
      tester,
      routes: [
        sampleFavourite(weekdays: ['monday']),
      ],
    );
    await _openCalendar(tester);
    await tester.tap(find.text('Programa un trajecte').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Casa a la feina'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desa'));
    await tester.pumpAndSettle();

    expect(_service.trips.single.recurrence, ScheduledTripRecurrence.weekly);
    expect(_service.trips.single.weekdays, {Weekday.monday});
  });
}
