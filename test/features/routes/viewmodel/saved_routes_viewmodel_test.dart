import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/services/favourite_routes_api_service.dart';
import 'package:app_mobilicat/features/routes/viewmodel/saved_routes_viewmodel.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../fixtures/favourite_route_fixture.dart';

void main() {
  late SessionService session;
  late FakeFavouriteRoutesService service;
  late SavedRoutesViewModel viewModel;

  Future<void> signIn() =>
      session.signIn(accessToken: 'tok', refreshToken: 'ref');

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    session = SessionService(
      client: MockClient((_) async => http.Response('', 200)),
    );
    service = FakeFavouriteRoutesService(
      routes: [
        sampleFavourite(),
        sampleFavourite(id: 'fav-2', name: 'Gimnàs'),
      ],
    );
    await signIn();
    viewModel = SavedRoutesViewModel(service: service, session: session);
  });

  tearDown(() => viewModel.dispose());

  test('load: carregant i després carregat', () async {
    expect(viewModel.status, SavedRoutesStatus.loading);

    await viewModel.load();

    expect(viewModel.status, SavedRoutesStatus.loaded);
    expect(viewModel.routes.map((r) => r.name), ['Casa a la feina', 'Gimnàs']);
  });

  test('load: buit', () async {
    service.routes = [];

    await viewModel.load();

    expect(viewModel.status, SavedRoutesStatus.empty);
  });

  test('load: sense sessió', () async {
    await session.signOut();

    await viewModel.load();

    expect(viewModel.status, SavedRoutesStatus.signedOut);
    expect(service.fetchCalls, 0);
  });

  test('load: error amb el missatge del servei', () async {
    service.error = const FavouriteRoutesException(
      FavouriteRoutesErrorKind.connection,
    );

    await viewModel.load();

    expect(viewModel.status, SavedRoutesStatus.error);
    expect(viewModel.errorMessage, 'No s’ha pogut connectar amb el servidor.');
  });

  test('refresh manté la llista si falla i retorna el missatge', () async {
    await viewModel.load();
    service.error = const FavouriteRoutesException(
      FavouriteRoutesErrorKind.connection,
    );

    final message = await viewModel.refresh();

    expect(message, 'No s’ha pogut connectar amb el servidor.');
    expect(viewModel.status, SavedRoutesStatus.loaded);
    expect(viewModel.routes, hasLength(2));
  });

  test('refresh recull els canvis del servidor', () async {
    await viewModel.load();
    service.routes = [sampleFavourite(id: 'fav-3', name: 'Nova')];

    expect(await viewModel.refresh(), isNull);

    expect(viewModel.routes.single.name, 'Nova');
  });

  test('rename fa PATCH només amb el nom i actualitza la ruta', () async {
    await viewModel.load();

    final error = await viewModel.rename('fav-2', 'Piscina');

    expect(error, isNull);
    expect(service.renamed, [('fav-2', 'Piscina')]);
    expect(viewModel.routes.map((r) => r.name), ['Casa a la feina', 'Piscina']);
  });

  test('rename retorna l’error i no canvia res', () async {
    await viewModel.load();
    service.error = const FavouriteRoutesException(
      FavouriteRoutesErrorKind.notFound,
    );

    final error = await viewModel.rename('fav-2', 'Piscina');

    expect(error, 'Aquesta ruta desada ja no existeix.');
    expect(viewModel.routes.last.name, 'Gimnàs');
  });

  test('delete treu la ruta i crida el servei', () async {
    await viewModel.load();

    final error = await viewModel.delete('fav-1');

    expect(error, isNull);
    expect(service.deleted, ['fav-1']);
    expect(viewModel.routes.map((r) => r.favouriteRouteId), ['fav-2']);
  });

  test('delete de l’última ruta deixa l’estat buit', () async {
    service.routes = [sampleFavourite()];
    await viewModel.load();

    await viewModel.delete('fav-1');

    expect(viewModel.status, SavedRoutesStatus.empty);
  });

  test('delete és optimista i es desfà si falla', () async {
    await viewModel.load();
    service.error = const FavouriteRoutesException(
      FavouriteRoutesErrorKind.server,
    );

    final future = viewModel.delete('fav-1');
    // Abans de la resposta, la ruta ja no hi és.
    expect(viewModel.routes.map((r) => r.favouriteRouteId), ['fav-2']);
    final error = await future;

    expect(error, isNotNull);
    expect(viewModel.routes.map((r) => r.favouriteRouteId), ['fav-1', 'fav-2']);
    expect(viewModel.status, SavedRoutesStatus.loaded);
  });

  test('en tancar la sessió s’esborren les rutes', () async {
    await viewModel.load();

    await session.signOut();
    await pumpEventQueue();

    expect(viewModel.status, SavedRoutesStatus.signedOut);
    expect(viewModel.routes, isEmpty);
  });

  test('en iniciar sessió es carreguen les rutes', () async {
    await session.signOut();
    await viewModel.load();
    expect(viewModel.status, SavedRoutesStatus.signedOut);

    await signIn();
    await pumpEventQueue();

    expect(viewModel.status, SavedRoutesStatus.loaded);
    expect(viewModel.routes, hasLength(2));
  });

  test('es refresca quan es desa una ruta nova', () async {
    await viewModel.load();
    service.routes = [...service.routes, sampleFavourite(id: 'fav-3')];

    FavouriteRoutesApiService.createdCount.value++;
    await pumpEventQueue();

    expect(viewModel.routes, hasLength(3));
  });
}
