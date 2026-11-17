import 'dart:convert';
import 'dart:typed_data';

import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Client _backend({int meStatus = 200}) {
  return MockClient((request) async {
    switch (request.url.path) {
      case '/auth/me':
        return meStatus == 200
            ? http.Response(
                jsonEncode({
                  'userId': 'u1',
                  'nickname': 'anna',
                  'email': 'anna@example.com',
                  'preferredName': 'Anna Puig',
                }),
                200,
              )
            : http.Response('', meStatus);
      case '/auth/refresh':
        return http.Response('', 401);
      case '/auth/logout':
        return http.Response('', 204);
    }
    return http.Response('', 404);
  });
}

ProfileViewModel _viewModel(http.Client client) {
  // Una sessió nova per test: la global es compartiria entre tests.
  final session = SessionService(client: client);
  return ProfileViewModel(
    authApiService: AuthApiService(client: client, session: session),
    session: session,
  );
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'access_token': 'access',
      'refresh_token': 'refresh',
    });
  });

  test('sense sessió mostra la vista per iniciar sessió', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final viewModel = _viewModel(_backend());
    addTearDown(viewModel.dispose);

    await viewModel.load();

    expect(viewModel.status, ProfileStatus.loggedOut);
    expect(viewModel.profile, isNull);
  });

  test('carrega el perfil de /auth/me', () async {
    final viewModel = _viewModel(_backend());
    addTearDown(viewModel.dispose);

    await viewModel.load();

    expect(viewModel.status, ProfileStatus.loggedIn);
    final profile = viewModel.profile!;
    expect(profile.name, 'Anna Puig');
    expect(profile.nickname, 'anna');
    expect(profile.initials, 'AP');
    expect(profile.bio, isNull);
  });

  test('els canvis es desen i es recuperen en tornar a obrir', () async {
    final viewModel = _viewModel(_backend());
    addTearDown(viewModel.dispose);
    await viewModel.load();

    await viewModel.saveProfile(
      viewModel.profile!.copyWith(
        name: 'Anna P.',
        bio: 'M’agrada el tren.',
        birthday: DateTime(2003, 3, 12),
        picture: Uint8List.fromList([1, 2, 3]),
      ),
    );

    // Una altra sessió de l'app: llegeix el que s'ha desat.
    final reopened = _viewModel(_backend());
    addTearDown(reopened.dispose);
    await reopened.load();

    final profile = reopened.profile!;
    expect(profile.name, 'Anna P.');
    expect(profile.bio, 'M’agrada el tren.');
    expect(profile.birthday, DateTime(2003, 3, 12));
    expect(profile.picture, [1, 2, 3]);
  });

  test('si la sessió ha caducat, la tanca i ho avisa', () async {
    final viewModel = _viewModel(_backend(meStatus: 401));
    addTearDown(viewModel.dispose);

    await viewModel.load();

    expect(viewModel.status, ProfileStatus.loggedOut);
    expect(viewModel.takeNotice(), contains('sessió ha caducat'));
    expect(await AuthLocalStorage.hasSession(), isFalse);
  });

  test('si el servidor falla, mostra l’error sense tancar la sessió', () async {
    final viewModel = _viewModel(_backend(meStatus: 500));
    addTearDown(viewModel.dispose);

    await viewModel.load();

    expect(viewModel.status, ProfileStatus.error);
    expect(await AuthLocalStorage.hasSession(), isTrue);
  });

  test('logout tanca la sessió', () async {
    final viewModel = _viewModel(_backend());
    addTearDown(viewModel.dispose);
    await viewModel.load();

    await viewModel.logout();

    expect(viewModel.status, ProfileStatus.loggedOut);
    expect(viewModel.profile, isNull);
    expect(await AuthLocalStorage.hasSession(), isFalse);
  });
}
