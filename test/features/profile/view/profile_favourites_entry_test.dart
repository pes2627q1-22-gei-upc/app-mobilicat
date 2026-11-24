import 'dart:convert';

import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/profile/view/profile_screen.dart';
import 'package:app_mobilicat/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:app_mobilicat/features/routes/view/favourites_screen.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_lines_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../routes/fixtures/fake_stations_api.dart';
import '../../routes/fixtures/session_fixture.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'access',
      'refresh_token': 'refresh',
    });
  });

  testWidgets('el perfil té una entrada que obre els desats', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final client = MockClient(
      (request) async => request.url.path == '/auth/me'
          ? http.Response(
              jsonEncode({
                'userId': 'u1',
                'nickname': 'anna',
                'email': 'anna@example.com',
                'preferredName': 'Anna Puig',
              }),
              200,
            )
          : http.Response('', 204),
    );
    final profileSession = SessionService(client: client);
    final viewModel = ProfileViewModel(
      authApiService: AuthApiService(client: client, session: profileSession),
      session: profileSession,
    );
    addTearDown(viewModel.dispose);

    // Els desats fan servir les botigues i la sessió de l'app.
    final appSession = (await tester.runAsync(testSession))!;
    final previousSession = SessionService.instance;
    final previousStations = FavouriteStationsStore.instance;
    final previousLines = FavouriteLinesStore.instance;
    addTearDown(() {
      SessionService.instance = previousSession;
      FavouriteStationsStore.instance = previousStations;
      FavouriteLinesStore.instance = previousLines;
    });
    SessionService.instance = appSession;
    FavouriteStationsStore.instance = FavouriteStationsStore(
      service: FakeStationsApi(appSession),
      session: appSession,
    );
    FavouriteLinesStore.instance = FavouriteLinesStore(session: appSession);

    await tester.pumpWidget(
      MaterialApp(home: ProfileScreen(viewModel: viewModel)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Parades i línies desades'), findsOneWidget);

    await tester.tap(find.text('Parades i línies desades'));
    await tester.pumpAndSettle();

    expect(find.byType(FavouritesScreen), findsOneWidget);
    expect(find.text('Desats'), findsOneWidget);
    expect(
      find.text('Encara no tens parades ni línies desades'),
      findsOneWidget,
    );

    // Es pot tornar enrere al perfil.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(FavouritesScreen), findsNothing);
    expect(find.text('Anna Puig'), findsOneWidget);
  });
}
